# Fold the AutoGluon variable-importance results (from btmobile25a_ml_autogluon.py)
# into the shared manuscript export, so the "size in context" section can cite them
# inline like every other number. Run after the Python pipeline.

source("setup.R")
data_dir <- Sys.getenv("data_dir")
ep <- file.path(data_dir, "exports", "btmobile25a_analysis_exports.Rds")
exports <- readRDS(ep)

ml_dir <- file.path(data_dir, "exports", "ml")
tidy_outcome <- function(d) mutate(d, outcome = sub("\\.per$", "", outcome))

# Read one run's output tables from the directory that run wrote them to.
read_block <- function(dir) {
  vi <- tidy_outcome(arrow::read_parquet(
    file.path(dir, "btmobile25a_varimp_summary.parquet")))

  # Scaled [0,1] importance matching Figure 3: scale each base model's importances
  # to its own max. Models with no positive importance anywhere are dropped rather
  # than divided by zero -- see the varimp_scaled() note in R/varimp_plot.R; the two
  # must stay in step or the figure and the inline numbers diverge.
  scaled <- arrow::read_parquet(file.path(dir, "btmobile25a_varimp_per_model.parquet")) %>%
    group_by(outcome, model) %>%
    filter(max(pmax(importance, 0)) > 0) %>%
    mutate(scaled = pmax(importance, 0) / max(pmax(importance, 0))) %>%
    ungroup() %>%
    group_by(outcome, predictor) %>%
    summarise(M_vi = mean(scaled), SD = sd(scaled), .groups = "drop") %>%
    tidy_outcome()

  list(summary  = vi,       # raw importance: outcome, predictor, M_vi, SD, M_vi_std, rank, n_models
       scaled   = scaled,   # scaled [0,1] importance (matches Figure 3)
       n_models = tapply(vi$n_models, vi$outcome, max),
       # full vs team-size-only hold-out fit: R2, RMSE, paired Wilcoxon on
       # per-paper absolute errors (Python 'compare' run)
       fit      = tidy_outcome(arrow::read_parquet(
         file.path(dir, "btmobile25a_fit_comparison.parquet"))))
}

exports$size_in_context <- c(read_block(ml_dir), list(
  generated = "btmobile25a_ml_autogluon.py (full data, best_quality, no stacking)"))

saveRDS(exports, ep)