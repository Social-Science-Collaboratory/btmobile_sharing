"""
'Size in context' secondary analysis.

Fits an AutoGluon TabularPredictor per outcome on the 13-predictor modeling table,
computes permutation feature importance on held-out test data for the top base
models of each model class, and aggregates to a per-predictor mean (M_vi) and SD
across models.

With no time limit this fits every configured model family to completion (~11-14 h
per outcome), so the production run is a cluster job rather than a laptop one. All
paths sit under $data_dir/exports/ml. Pinned package versions are in
btmobile25a_ml_requirements.txt.

Usage (set `data_dir` first):

    python btmobile25a_ml_autogluon.py <outcome>            # importance
    python btmobile25a_ml_autogluon.py <outcome> compare    # full vs restricted
    python btmobile25a_ml_autogluon.py combine              # gather checkpoints

Run the four outcomes as separate concurrent jobs. Omitting <outcome> runs all four
back to back in one process. `compare` loads the model tree the importance run
wrote, so run it second.

Env overrides (unset gives the production configuration):

    AG_PRESET         AutoGluon preset                (best_quality)
    AG_TIME_LIMIT     seconds per fit, or "none"      (none)
    AG_DATA           input modeling table            ($data_dir/exports/ml/...)
    AG_OUT_DIR        output root                     ($data_dir/exports/ml)
    AG_IMP_SUBSAMPLE  rows per importance pass        (20000)
    AG_SHUFFLES       shuffle sets per model          (5)
    AG_PER_CLASS      base models kept per class      (3)

Reproducibility: the train/test split is seeded (SEED below) and so is exact. Model
fitting and the permutation shuffles are not -- AutoGluon 1.5.0 exposes no seed
argument on fit(), TabularPredictor(), or feature_importance() -- so a rerun
reproduces the configuration and the split, and importance values to within
resampling noise, not bit for bit.

Resource overrides (all auto-detected from SLURM; see resource notes below):

    AG_NUM_CPUS       cores handed to fit()           (SLURM allocation)
    AG_MEM_GB         memory ceiling handed to fit()  (SLURM allocation)
    AG_FOLD_STRATEGY  sequential_local|parallel_local (sequential under SLURM)
"""

import os, sys, shutil
import numpy as np
import pandas as pd
from scipy.stats import wilcoxon
from autogluon.tabular import TabularPredictor

SEED = 1967                 # train/test split only; see the reproducibility note above
PER_CLASS = int(os.environ.get("AG_PER_CLASS", 3))   # top-N base models per model class
STACK_LEVELS = 0            # no stacking

if "data_dir" not in os.environ:
    raise SystemExit("set the data_dir environment variable first "
                     "(see module docstring)")
DATA_DIR = os.environ["data_dir"]
PRESET = os.environ.get("AG_PRESET", "best_quality")
_time_limit = os.environ.get("AG_TIME_LIMIT", "none").strip().lower()
TIME_LIMIT = None if _time_limit in ("", "none") else int(_time_limit)
IMP_SUBSAMPLE = int(os.environ.get("AG_IMP_SUBSAMPLE", 20000))
SHUFFLES = int(os.environ.get("AG_SHUFFLES", 5))

ML_DIR = os.environ.get("AG_OUT_DIR", os.path.join(DATA_DIR, "exports", "ml"))
ML_DATA = os.environ.get("AG_DATA",
                         os.path.join(DATA_DIR, "exports", "ml",
                                      "btmobile25a_ml_data.parquet"))
CKPT_DIR = os.path.join(ML_DIR, "_checkpoints")
MODELS_DIR = os.path.join(ML_DIR, "ag_models")
RESTRICTED_DIR = os.path.join(ML_DIR, "ag_models_restricted")

AU_H_INDEX = "corr_au_h_index"
AU_INST_TYPE = "corr_au_inst_type"

# Resources. A SLURM job gets a slice of the node, but psutil and Ray both report
# the whole machine, so on "auto" AutoGluon sized 8 parallel CatBoost folds against
# the node's full RAM, overran the job's cgroup, and the kernel SIGKILLed the raylet
# mid-fit. AutoGluon's own fit() docs call for setting these by hand under
# SLURM/cgroups. Unset off the cluster, so local runs keep AutoGluon's defaults.
ON_SLURM = bool(os.environ.get("SLURM_JOB_ID"))


def _slurm_cpus():
    v = os.environ.get("SLURM_CPUS_PER_TASK") or os.environ.get("SLURM_CPUS_ON_NODE")
    return int(v) if v else None


def _slurm_mem_gb():
    if (per_node := os.environ.get("SLURM_MEM_PER_NODE")):       # MB
        return int(per_node) / 1024
    per_cpu, cpus = os.environ.get("SLURM_MEM_PER_CPU"), _slurm_cpus()
    return int(per_cpu) * cpus / 1024 if per_cpu and cpus else None


_cpus = os.environ.get("AG_NUM_CPUS") or _slurm_cpus()
NUM_CPUS = int(_cpus) if _cpus else "auto"
# memory_limit is a soft limit AutoGluon uses to skip or stop oversized fits, so
# hold back 10% for the driver and the OS -- the cgroup ceiling is not soft.
_mem = os.environ.get("AG_MEM_GB") or _slurm_mem_gb()
MEM_LIMIT = round(float(_mem) * 0.9, 1) if _mem else "auto"
# Parallel folds run under Ray, whose memory monitor cannot read the cgroup here
# ("Got negative used memory for cgroup -1") and so cannot pre-empt an OOM. On the
# cluster, fit folds one at a time and let each use the full core allocation.
FOLD_STRATEGY = os.environ.get("AG_FOLD_STRATEGY",
                               "sequential_local" if ON_SLURM else "parallel_local")

OUTCOMES = ["speed.per", "citation.per", "news.per", "policy.per"]
WGI = ["wgi_ge", "wgi_va", "wgi_pv", "wgi_rq", "wgi_rl", "wgi_cc"]
PREDICTORS = ["authors.n", "unique_institutions", "unique_country_codes",
              "n_references", AU_H_INDEX, AU_INST_TYPE,
              "domain"] + WGI


# Budget, attached to every output table so a sensitivity run cannot be mistaken for
# the production run.
def provenance():
    return {"preset": PRESET,
            "time_limit": "none" if TIME_LIMIT is None else str(TIME_LIMIT)}


# 80/20 train/test split within each crisis, then pooled (per Methods).
def crisis_split(df, seed=SEED, frac=0.8):
    rng = np.random.default_rng(seed)
    is_train = np.zeros(len(df), dtype=bool)
    for _, idx in df.groupby("keyword").indices.items():
        pick = rng.permutation(idx)
        is_train[pick[: int(round(frac * len(pick)))]] = True
    return df[is_train], df[~is_train]


# Shared by the importance run and the comparison, so both see identical test rows.
def prep_split(full, outcome):
    cols = PREDICTORS + [outcome, "keyword"]
    d = full[cols].dropna(subset=[outcome]).copy()
    train, test = crisis_split(d)
    return train.drop(columns=["keyword"]), test.drop(columns=["keyword"])


# AutoGluon writes predictor.pkl at the start of fit(), so an existing path may hold
# a partially trained predictor from an interrupted run. Wipe and refit instead;
# resume granularity is per-outcome (see run_stage), not mid-fit.
def fit_predictor(path, train, outcome):
    if os.path.exists(path):
        shutil.rmtree(path)
    p = TabularPredictor(label=outcome, problem_type="regression",
                         eval_metric="root_mean_squared_error", path=path)
    p.fit(train, presets=PRESET, time_limit=TIME_LIMIT, verbosity=2,
          dynamic_stacking=False, num_stack_levels=STACK_LEVELS,
          num_cpus=NUM_CPUS, memory_limit=MEM_LIMIT,
          ag_args_ensemble={"fold_fitting_strategy": FOLD_STRATEGY})
    return p


# Fit one outcome, then permute its top-N L1 base models (the L2/L3 stackers are
# infeasible to permute at this scale) and aggregate to a mean and SD per predictor.
def run_outcome(outcome, full):
    print(f"[{outcome}] fitting...", flush=True)
    train, test = prep_split(full, outcome)
    predictor = fit_predictor(os.path.join(MODELS_DIR, outcome), train, outcome)

    # best_quality runs a hyperparameter search, so a plain top-N by score is
    # filled entirely by variants of the strongest family (all gradient-boosted
    # trees). Take the best PER_CLASS from each model class instead, so the
    # importance estimates span different inductive biases.
    lb = predictor.leaderboard()
    l1 = lb[lb["model"].str.endswith("_L1")].sort_values("score_val", ascending=False)
    l1 = l1.assign(model_class=l1["model"].str.replace(r"_.*$", "", regex=True))
    models = l1.groupby("model_class", sort=False).head(PER_CLASS)["model"].tolist()
    # The _L1 suffix only exists for bagged presets; under medium_quality this
    # selects nothing and the aggregation below dies with a KeyError.
    if not models:
        raise SystemExit(f"[{outcome}] no _L1 base models (preset={PRESET!r}); "
                         f"leaderboard: {list(lb['model'])[:6]}")
    print(f"[{outcome}] fit complete, {len(models)} base models -- computing importance...", flush=True)

    rows = []
    for m in models:
        fi = predictor.feature_importance(
            test, model=m, features=PREDICTORS,
            subsample_size=IMP_SUBSAMPLE, num_shuffle_sets=SHUFFLES, silent=True)
        for feat, r in fi.iterrows():
            rows.append({"outcome": outcome, "model": m,
                         "predictor": feat, "importance": r["importance"]})
    per_model = pd.DataFrame(rows)

    summary = (per_model.groupby("predictor")["importance"]
               .agg(M_vi="mean", SD="std", n_models="count").reset_index())
    summary["outcome"] = outcome
    mu, sd = summary["M_vi"].mean(), summary["M_vi"].std(ddof=0)
    summary["M_vi_std"] = (summary["M_vi"] - mu) / sd
    summary["rank"] = summary["M_vi"].rank(ascending=False, method="min").astype(int)
    for k, v in {**provenance(), "imp_subsample": IMP_SUBSAMPLE,
                 "shuffles": SHUFFLES}.items():
        summary[k] = v
    print(f"[{outcome}] done.", flush=True)
    return per_model, summary


# Full (13-predictor) vs restricted (team-size-only) predictor on identical test
# rows: R2, RMSE, and a paired Wilcoxon signed-rank on per-paper absolute errors.
def run_comparison(outcome, full):
    print(f"[{outcome}] comparison fit...", flush=True)
    train, test = prep_split(full, outcome)
    full_pred = TabularPredictor.load(os.path.join(MODELS_DIR, outcome))
    restr_pred = fit_predictor(os.path.join(RESTRICTED_DIR, outcome),
                               train[["authors.n", outcome]], outcome)

    y = test[outcome].to_numpy()
    yhat_full = full_pred.predict(test.drop(columns=[outcome])).to_numpy()
    yhat_restr = restr_pred.predict(test[["authors.n"]]).to_numpy()

    def r2(yh): return float(1 - np.sum((y - yh) ** 2) / np.sum((y - y.mean()) ** 2))
    def rmse(yh): return float(np.sqrt(np.mean((y - yh) ** 2)))

    err_full, err_restr = np.abs(y - yhat_full), np.abs(y - yhat_restr)
    w = wilcoxon(err_full, err_restr, alternative="less")

    row = {"outcome": outcome, "n_train": len(train), "n_test": len(test),
           "r2_full": r2(yhat_full), "r2_restricted": r2(yhat_restr),
           "rmse_full": rmse(yhat_full), "rmse_restricted": rmse(yhat_restr),
           "wilcox_stat": float(w.statistic), "wilcox_p": float(w.pvalue)}
    row["dR2"] = row["r2_full"] - row["r2_restricted"]
    row.update(provenance())
    print(f"[{outcome}] comparison done.", flush=True)
    return row


def load_ml_data():
    full = pd.read_parquet(ML_DATA)
    for c in [AU_INST_TYPE, "domain"]:
        full[c] = full[c].astype("category")
    return full


# Run one stage per outcome, checkpointing as each finishes so a rerun skips
# completed work:
#   "varimp"  fit + permutation importance  -> varimp_<outcome>, summary_<outcome>
#   "compare" full vs team-size-only fit    -> compare_<outcome>
def run_stage(outcomes, stage):
    os.makedirs(CKPT_DIR, exist_ok=True)
    full = load_ml_data()

    for outcome in outcomes:
        ckpt = os.path.join(CKPT_DIR, f"{stage}_{outcome}.parquet")
        if os.path.exists(ckpt):
            print(f"[{outcome}] {stage} already checkpointed, skipping", flush=True)
            continue
        if stage == "varimp":
            per_model, summary = run_outcome(outcome, full)
            # ckpt is the skip sentinel, so write it last: a crash in between leaves
            # the outcome incomplete and it refits rather than silently losing summary.
            summary.to_parquet(os.path.join(CKPT_DIR, f"summary_{outcome}.parquet"))
            per_model.to_parquet(ckpt)
        else:
            pd.DataFrame([run_comparison(outcome, full)]).to_parquet(ckpt)


COMBINED = {"varimp":  "btmobile25a_varimp_per_model.parquet",
            "summary": "btmobile25a_varimp_summary.parquet",
            "compare": "btmobile25a_fit_comparison.parquet"}


# Gather every outcome's checkpoints into the three final tables. Run once, after
# all four outcomes' importance and comparison checkpoints exist.
def combine_outputs():
    ckpt = lambda stage, o: os.path.join(CKPT_DIR, f"{stage}_{o}.parquet")
    missing = [f"{s}_{o}" for s in COMBINED for o in OUTCOMES
               if not os.path.exists(ckpt(s, o))]
    if missing:
        raise SystemExit(f"combine: missing checkpoints, not ready yet: {missing}")

    for stage, out in COMBINED.items():
        (pd.concat([pd.read_parquet(ckpt(stage, o)) for o in OUTCOMES],
                   ignore_index=True)
           .to_parquet(os.path.join(ML_DIR, out)))
    print("combine complete.", flush=True)


if __name__ == "__main__":
    args = sys.argv[1:]
    unknown = [a for a in args if a not in OUTCOMES + ["compare", "combine"]]
    if unknown:
        raise SystemExit(f"unknown argument(s) {unknown}; expected an outcome "
                         f"{OUTCOMES}, 'compare', or 'combine'")

    # First line of every job log: what fit() was actually told it had to work with.
    print(f"[resources] cpus={NUM_CPUS} memory_limit={MEM_LIMIT} "
          f"folds={FOLD_STRATEGY} slurm={ON_SLURM}", flush=True)

    if "combine" in args:
        combine_outputs()
    else:
        outcomes = [a for a in args if a in OUTCOMES] or OUTCOMES
        run_stage(outcomes, "compare" if "compare" in args else "varimp")
