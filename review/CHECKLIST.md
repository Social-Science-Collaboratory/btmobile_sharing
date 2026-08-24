# Code review checklist

31 files, ~3,900 lines. Grouped in run order. `pipeline.png` shows how the
analysis files connect; `sharing.png` shows the public-release build.

Data files live under `$data_dir` and are not in the repo.

---

## Shared config and helpers [**DONE**]

Sourced by most other scripts. Worth reading first.

- [x] **`setup.R`** · 39 lines
  Loads every package, sets the plotting theme and `set.seed(1967)`, and sources the four helper files below. Every script starts with this.

- [X] **`R/load_data.R`** · 64 lines
  `load_papers()` and `load_paper_authors()`, the loaders every analysis uses. `load_papers()` also applies the standard prep: size bins, within-event percentile ranks, and inverse-frequency weights.

- [X] **`R/model_spec.R`** · 17 lines
  The primary model specification shared by `AnalysisExport.qmd` and the SI: optimizer control, the three functional forms (linear/quadratic/log), the formula builder, and RMSE.

- [X] **`R/altmetric_join.R`** · 37 lines
  `read_altmetric()` and `attach_altmetric()`. Bridges Altmetric DOIs to OpenAlex ids and joins mention counts onto papers, imputing 0 for DOI-bearing papers absent from Altmetric. Shared by Phase B and the release build.

- [X] **`R/event_labels.R`** · 58 lines
  Display metadata for the 25 events: clean labels, chronological order, and the colour palette. Base R only so figures can source it without the tidyverse.

- [x] **`R/varimp_plot.R`** · 76 lines
  Builds the variable-importance panels used by main-text Figure 3 and SI Figure S1. Scales each base model's importances to its own maximum, then averages across models with a 95% CI.

- [x] **`btmobile_keywords.csv`** · 26 lines
  The 25 sampled events: name, approximate date, OpenAlex search string, event year. The sampling frame for the whole project.

- [x] **`data_generation/btmobile25a_crisis_type.csv`** · 26 lines
  Manual crisis-type coding per event, used in the secondary analyses.

## 1 · Data acquisition [**DONE**]

- [X] **`btmobile25a_openalex_api.Rmd`** · 116 lines
  Pulls papers from OpenAlex for each keyword over a ±3-year window, month-splitting the densest events so no single call exceeds the API's paging limits. A walkthrough of the logic rather than the exact overnight script.

- [x] **`btmobile25a_author_metrics.qmd`** · 64 lines
  Fetches corresponding-author bibliometrics (h-index, i10, 2-year mean citedness) from OpenAlex for every author appearing in `paper_authors.parquet`.

- [x] **`data_generation/btmobile25a_wgi_fetch.R`** · 45 lines
  Fetches the six Worldwide Governance Indicator estimates from World Bank API source 3 and writes `WorldBank/btmobile25a_wgi.Rds`, the country-year governance table `ml_export.R` joins onto papers. Verifies the pull against the existing file and stops if the World Bank has revised the series. Reproduces the original April 2026 file exactly.

- [x] **`data_generation/btmobile25a_altmetric_merge.R`** · 22 lines
  Row-binds the manually exported Altmetric batch CSVs into the single raw file Phase B reads. The Altmetric web export caps each pull, so DOIs went out in batches.

## 2 · Processing [**DONE**]

- [x] **`btmobile25a_data_processing.Rmd`** · 290 lines
  The core of the pipeline. Phase A streams the per-keyword pulls one file at a time into `papers.Rds` and `paper_authors.parquet`, applies the content and speed filters, deduplicates, and exports the DOI list for the Altmetric pull. Phase B joins Altmetric mentions and corresponding-author metrics back onto papers.

- [x] **`btmobile25a_geocode.qmd`** · 100 lines
  Attaches OpenAlex's institution coordinates to every author record. Feeds the Figure 1 map.

- [x] **`data_generation/btmobile25a_focusing_events.R`** · 78 lines
  Counts papers per yearly bin relative to each event, reading the raw pulls rather than `papers.Rds` so pre-event papers survive the speed filter. Cached; feeds Figure 2 and the SI.

## 3 · Analysis

- [] **`AnalysisExport.qmd`** · 414 lines
  Runs the primary functional-form analysis and every secondary statistic, then writes all of it to `analysis_exports.Rds`. The manuscript, SI, and figures read from that file and never refit a model, so this is where the reported numbers are actually produced.

- [x] **`data_generation/btmobile25a_ml_export.R`** · 98 lines
  Assembles the 13-predictor modelling table for the size-in-context analysis, including the World Bank governance indicators interpolated per country and joined on the corresponding author's country.

- [x] **`data_generation/btmobile25a_ml_autogluon.py`** · 250 lines
  Trains AutoGluon models per outcome and computes permutation variable importance over the top base models, plus a full-vs-restricted fit comparison. The only Python in the project.

- [x] **`data_generation/btmobile25a_ml_to_export.R`** · 102 lines
  Folds the AutoGluon results into `analysis_exports.Rds` so the manuscript can cite them inline. Has a separate `role` mode that writes its own export key for the SI sensitivity check.

- [x] **`data_generation/btmobile25a_ml_role_sensitivity.py`** · 53 lines
  Re-runs the ML chain for lead and corresponding author at one matched budget, for the SI robustness check. Roughly 13 hours; resumable per outcome.

## 4 · Figures and manuscript

- [x] **`btmobile25a_Figure1.qmd`** · 316 lines
  World map of author institutions with collaboration arcs, faceted by event, plus team-size bars.

- [x] **`btmobile25a_Figure2.qmd`** · 224 lines
  Panel A, the focusing-events small multiples; Panel B, team size vs. each impact outcome with the fitted curves.

- [x] **`btmobile25a_Figure3.qmd`** · 33 lines
  Permutation variable importance, 13 predictors × 4 outcomes. Thin wrapper around `R/varimp_plot.R`.

- [ ] **`writing/btmobile25a_writing.qmd`** · 288 lines
  The manuscript, rendered to PNAS PDF. Every reported number is inline R read from the export.

- [ ] **`writing/btmobile25a_SI.qmd`** · 266 lines
  Supplementary Information: three tables and two figures. Currently rendered to docx and finished by hand.

## 5 · Public data release

Not part of producing the results. Builds the OSF bundle.

- [x] **`data_generation/btmobile25a_altmetric_simulate.R`** · 191 lines
  Fits per-event hurdle marginals and a Gaussian copula to the licensed Altmetric export and draws a synthetic replacement, so only summary parameters leave the licensed data. Writes the fitted parameters alongside the draw.

- [ ] **`data_generation/btmobile25a_make_share.R`** · 216 lines
  Assembles the public bundle from `$data_dir`, rebuilding `papers.Rds` and `ml_data.parquet` on the simulated counts. Deletes the bundle and stops if it cannot certify that no real Altmetric value reached it.

- [ ] **`data_generation/btmobile25a_verify_share.R`** · 90 lines
  Refits the primary analysis on the finished bundle and checks that speed and citations reproduce the published winner and vertex while news and policy diverge. Takes about 3 minutes.

- [ ] **`data_generation/btmobile25a_share_README.md`** · 170 lines
  The release note copied into the bundle. Explains what is simulated, what reproduces, and why the simulated news and policy results resemble the real ones without being a replication.

## 6 · Repo documentation

- [ ] **`README.md`** · 110 lines
  One row per file plus setup, run order, and the data-availability statement.

- [ ] **`CLAUDE.md`** · 94 lines
  Project context and conventions. Not part of the analysis.

- [ ] **`.gitignore`** · 22 lines
  Notably excludes the seven PNAS style files Quarto copies into `writing/` on every render.

---

## Things worth a second pair of eyes

Flagging where I'd look hardest, not implying these are wrong.

- [ ] **Speed filter boundaries** — `data_processing.Rmd` keeps `speed > 0` and `speed < 365*3`. Both are strict, so same-day and exactly-three-year papers are dropped.
- [ ] **The `100 +` bin** — OpenAlex caps author lists at 100, so these enter the continuous models at a fabricated x = 100 and are up-weighted by the inverse-frequency weights. Kept by default; `AnalysisExport.qmd` has the sensitivity re-run.
- [ ] **Altmetric zero-imputation** — papers with a DOI but no Altmetric record get 0, not NA. DOI-less papers stay NA.
- [ ] **WGI coverage** — 36.6% of papers have all six governance predictors missing, and the gap is structured by event (ChatGPT is at 0.03%).
- [ ] **WGI vintage** — the governance table is a World Bank API pull (source 3, `GOV_WGI_*.EST`, 1996–2022), now reproducible via `btmobile25a_wgi_fetch.R`, which refetches the April 2026 values exactly. The series carries `lastupdated 2026-03-18`, so no revision has landed since. But the WGI revises its full back series at each release, so if the World Bank publishes an update the fetch script will stop rather than silently change the ML inputs. The methods should name the source and the 2026-03-18 vintage.
- [ ] **Deduplication order** — dedup on DOI first with NA-DOI rows set aside, then on OpenAlex id.
- [ ] **Wilcoxon direction** — the model comparison uses a one-sided paired test (`alternative = "less"`) on weighted absolute residuals.
