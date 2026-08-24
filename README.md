# **Going faster vs. further: The speed and impact of researchers' responses to societal crises**

Repository containing data, materials, and code.

## Setup

Data lives outside this repo. Every script finds it through one environment variable:

``` r
Sys.setenv(data_dir = "/path/to/data")
```

Set it in `.Renviron` or per session.

`source("setup.R")` loads the packages, the plot theme, `set.seed(1967)`, and the shared helpers.

Everything runs in R and Quarto except the ML step, which needs Python and AutoGluon.

## The one rule

`AnalysisExport.qmd` fits every model and writes every reported number to `btmobile25a_analysis_exports.Rds`.

The manuscript, the SI, and the figures only read that file. Nothing downstream refits a model.

## Run order

1.  `btmobile25a_openalex_api.Rmd` — pull papers from OpenAlex
2.  `btmobile25a_data_processing.Rmd` (Phase A) — build the paper and author tables, export the DOI list
3.  `btmobile25a_author_metrics.qmd`, then the manual Altmetric pull, then `data_generation/btmobile25a_altmetric_merge.R`
4.  `btmobile25a_data_processing.Rmd` (Phase B) — join Altmetric mentions and author metrics onto papers
5.  `btmobile25a_geocode.qmd`, `data_generation/btmobile25a_focusing_events.R`, `AnalysisExport.qmd`, then the ML chain
6.  The three figure scripts
7.  The manuscript and the SI

## Shared setup

| File | What it does |
|------------------------------------|------------------------------------|
| `setup.R` | Loads the libraries, plot theme, and seed. Sources everything below. |
| `R/load_data.R` | `load_papers()` and `load_paper_authors()` — the loaders every script uses |
| `R/model_spec.R` | The three functional forms, the formula builder, and RMSE. Shared by `AnalysisExport.qmd` and the SI. |
| `R/altmetric_join.R` | `read_altmetric()` and `attach_altmetric()`. Used by Phase B and by the release build. |
| `R/event_labels.R` | Crisis labels, chronological order, and the figure colours |
| `R/varimp_plot.R` | Draws the variable-importance figure |
| `btmobile_keywords.csv` | The 25 crises: name, date, search terms, year |
| `data_generation/btmobile25a_crisis_type.csv` | Hand-coded crisis type per event |

## Getting the data

| File | What it does |
|------------------------------------|------------------------------------|
| `btmobile25a_openalex_api.Rmd` | Pulls papers from OpenAlex per keyword, over a ±3-year window. Splits the densest events by month. |
| `btmobile25a_author_metrics.qmd` | Fetches corresponding-author h-index, i10, and 2-year citedness from OpenAlex |
| `data_generation/btmobile25a_altmetric_merge.R` | Stacks the manually exported Altmetric CSVs into one file |

## Processing

| File | What it does |
|------------------------------------|------------------------------------|
| `btmobile25a_data_processing.Rmd` | **Phase A** builds `papers.Rds` (one row per paper) and `paper_authors.parquet` (one row per paper × author × affiliation), and exports the DOI list for the Altmetric pull. **Phase B** joins the Altmetric mentions and author metrics back onto papers. |
| `btmobile25a_geocode.qmd` | Attaches OpenAlex coordinates to author institutions. Feeds Figure 1. |
| `data_generation/btmobile25a_focusing_events.R` | Counts papers per year since each event. Feeds Figure 2 and the SI. |

## Analysis

| File | What it does |
|------------------------------------|------------------------------------|
| `AnalysisExport.qmd` | Fits the primary functional-form models and the secondary statistics, and writes every reported number to the export |
| `data_generation/btmobile25a_ml_export.R` | Builds the 13-predictor table for the size-in-context analysis |
| `data_generation/btmobile25a_ml_autogluon.py` | Trains AutoGluon per outcome. Permutation importance, plus a full-vs-team-size-only fit comparison. |
| `data_generation/btmobile25a_ml_to_export.R` | Folds the ML results into the export |

## Figures and writing

| File | What it does |
|------------------------------------|------------------------------------|
| `btmobile25a_Figure1.qmd` | World map of author institutions by crisis, with team-size bars |
| `btmobile25a_Figure2.qmd` | Papers per year around each crisis (A), team size vs. impact (B) |
| `btmobile25a_Figure3.qmd` | Variable importance, 13 predictors × 4 outcomes |

## Altmetric simulated data

Altmetric data is licensed and we can't redistribute it, so the release ships simulated mention counts instead. That affects four columns in `papers.Rds`: `news`, `gen`, `Policy.mentions`, and `in_altmetric`. Everything else comes from OpenAlex (CC0) or the World Bank (CC-BY 4.0) and is untouched.

| Outcome | Source | In the release |
|----|----|----|
| Response speed | OpenAlex publication dates | Reproduces exactly |
| Scholarly citations | OpenAlex citation counts | Reproduces exactly |
| News mentions | Altmetric | Simulated — will not reproduce |
| Policy citations | Altmetric | Simulated — will not reproduce |

Because news and policy can't be re-derived, the real fitted results ship alongside the simulated inputs, so every number in the manuscript stays checkable. `load_papers()` warns when it detects the simulated build.