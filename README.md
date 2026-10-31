# Faster alone vs. further together: The speed and impact of researchers' responses to focusing events

Analysis code and data release for the manuscript. Everything runs in R and
Quarto except the machine-learning step, which needs Python and AutoGluon.

This README covers system requirements, installation, a demo, instructions for
use, and reproduction instructions.

**This is analysis code, not a general-purpose software package.** There is no
library to install and no API. The repository is a pipeline of scripts that turn
public bibliometric records into the figures and numbers reported in the
manuscript.

---

## 1. System requirements

### Software dependencies

| | Version used |
|---|---|
| R | 4.5.3 |
| Quarto | 1.9.36 |
| Python (ML step only) | 3.12.13 |

#### R packages

All from CRAN. `setup.R` loads the first block and installs anything missing.
The versions listed are those the reported results were produced under.

| Package | Version | Used for |
|---|---|---|
| tidyverse | 2.0.0 | data manipulation throughout (bundles dplyr 1.2.0, ggplot2 4.0.3, tidyr 1.3.2, readr 2.2.0, purrr 1.2.1, stringr 1.6.0, tibble 3.3.1) |
| glue | 1.8.0 | string interpolation |
| arrow | 24.0.0 | Parquet I/O for the author and ML tables |
| openalexR | 3.0.1 | OpenAlex API client |
| countrycode | 1.7.0 | country and region lookups |
| ISOcodes | 2026.3.28 | language-code validation |
| lme4 | 2.0.1 | mixed-effects estimation |
| lmerTest | 3.2.1 | Satterthwaite *df* and *p* values for `lmer` fits |
| Matrix | 1.7.4 | sparse matrix backend for lme4 |
| cowplot | 1.2.0 | multi-panel figure assembly |
| sf | 1.1.0 | spatial geometry for the map |
| rnaturalearth | 1.2.0 | country basemaps |
| rnaturalearthdata | 1.0.0 | basemap data |

Used by individual scripts rather than loaded globally:

| Package | Version | Used for |
|---|---|---|
| knitr | 1.51 | Quarto/R Markdown rendering |
| jsonlite | 2.0.0 | parsing API responses |
| farver | 2.1.2 | colour-space conversion in the figures |
| synthpop | 1.9.2 | generating the simulated Altmetric counts for the release |

Statistical tests use `stats::wilcox.test` from base R.

#### Python packages

For the machine-learning step only. Pinned exactly in
`data_generation/btmobile25a_ml_requirements.txt`.

| Package | Version | | Package | Version |
|---|---|---|---|---|
| autogluon.tabular | 1.5.0 | | scikit-learn | 1.7.2 |
| autogluon.core | 1.5.0 | | lightgbm | 4.6.0 |
| autogluon.common | 1.5.0 | | xgboost | 3.1.3 |
| autogluon.features | 1.5.0 | | catboost | 1.2.10 |
| ray | 2.52.1 | | torch | 2.9.1 |
| pandas | 2.3.3 | | fastai | 2.8.7 |
| numpy | 2.3.5 | | scipy | 1.16.3 |
| pyarrow | 20.0.0 | | | |

### Operating systems

The code was developed and tested on **macOS 26.5.2 (build 25F84)**, on an Apple
M5 with 10 cores and 16 GB of RAM (Apple silicon, arm64).

The R code uses plain CRAN packages with no platform-specific calls and is
expected to run on Linux and Windows, but that has not been verified. The
cluster components ran on **Linux (x86_64)**.

### Non-standard hardware

Many components of the pipeline were run on a supercomputer (the University of
Florida HiPerGator cluster) because of the volume of data being processed and
analysed. The analysis in the data release, however, needs no special hardware:
a desktop or laptop with 16 GB of RAM is sufficient.

---

## 2. Installation guide

There is nothing to install beyond R itself. `setup.R` checks for the packages
it needs and installs any that are missing from CRAN on first run.

```bash
git clone https://github.com/Social-Science-Collaboratory/btmobile_sharing.git
cd btmobile_sharing
```

Point the code at your data directory — every script finds the data through this
one environment variable, and no paths are hard-coded. Set it in `.Renviron`
(recommended) or per session:

```r
Sys.setenv(data_dir = "/path/to/data")
```

Then, in R:

```r
source("setup.R")
```

which installs and loads the packages, sets the plot theme and `set.seed(1967)`,
and sources the shared helpers in `R/`.

Two further environment variables are needed only if you re-run the OpenAlex
acquisition: `openalexR.mailto` (an email address, for the API's polite pool)
and, optionally, `openalexR.apikey`.

The machine-learning step additionally needs Python:

```bash
python3 -m venv venv && source venv/bin/activate
pip install -r data_generation/btmobile25a_ml_requirements.txt
```

### Typical install time

First `source("setup.R")` on a machine with none of the packages takes roughly
**10–20 minutes** on a broadband connection, most of it `arrow` and `sf`. On
Linux, where CRAN serves source packages that must be compiled and `sf` needs
system GDAL/GEOS/PROJ, expect considerably longer. Subsequent runs are instant,
since nothing is reinstalled.

The optional Python environment is a large download (torch and the AutoGluon
stack) and takes roughly **10–30 minutes** on top of that.

---

## 3. Demo

The demo is the published data release. It contains the analysis-ready tables,
so it skips the multi-day acquisition steps entirely and lets you run the
analysis end to end.

### Instructions to run on the data

1. Download the release (805 MB) and unpack it:

   ```bash
   curl -L -o btmobile25a_data_release.tar.gz \
     https://github.com/Social-Science-Collaboratory/btmobile_sharing/releases/download/data_v2/btmobile25a_data_release.tar.gz
   tar -xzf btmobile25a_data_release.tar.gz
   ```

   `MANIFEST.csv` lists every file with its size, MD5, and provenance; check the
   download against it if you like.

2. Point `data_dir` at the unpacked `analysis_ready/` directory:

   ```r
   Sys.setenv(data_dir = "/path/to/analysis_ready")
   ```

3. Render the analysis, then the figures:

   ```bash
   quarto render AnalysisExport.qmd
   quarto render btmobile25a_Figure1.qmd
   quarto render btmobile25a_Figure2.qmd
   quarto render btmobile25a_Figure3.qmd
   ```

### Expected output

- `AnalysisExport.qmd` writes `$data_dir/exports/btmobile25a_analysis_exports.Rds`,
  a single list holding every number the manuscript reports: sample
  descriptives, the collaboration-category comparisons, the fixed-effect
  functional-form comparison (linear vs. logarithmic vs. quadratic, with BIC and
  Wilcoxon residual tests), the random-slope comparison, the non-event
  comparison, and the ML summaries. The non-event comparison and the ML
  summaries are collected from results shipped in the release
  (`exports/btmobile25a_benchmark.Rds`, `exports/ml/`), not refit.
- The three figure scripts write `figure/btmobile25a_Figure1.png`,
  `Figure2.png`, and `Figure3.png`. Reference copies of all three are committed
  in `figure/`, so you can compare directly.
- `load_papers()` emits a warning that the Altmetric columns are simulated. This
  is expected for the release; see *Data provenance* below.

Speed and scholarly-citation results reproduce the published values exactly.
News and policy results will **not**, because their inputs are simulated. The
real fitted results ship inside the release at
`analysis_ready/exports/btmobile25a_analysis_exports.Rds`, so every published
number stays checkable against a run of your own.

### Expected run time

**Approximately 1-2 hours** on a normal desktop for the whole demo, dominated by
the mixed-effects fits in `AnalysisExport.qmd`, which fit three functional forms
plus random slopes across roughly 1.5 million papers. Loading the tables takes a
few minutes; the figure scripts take a few minutes each. The demo does **not**
retrain the ML models — it reads their stored results from the release.

---

## 4. Instructions for use

### Running the analysis on your own data

Point `data_dir` at a directory laid out like the release, and every script runs
unmodified. The two tables the analysis reads are:

| File | Contents |
|---|---|
| `OpenAlex/btmobile25a_papers.Rds` | one row per paper |
| `OpenAlex/btmobile25a_paper_authors.parquet` | one row per paper x author x affiliation, linked by `paper_authors$paper_id` -> `papers$id` |

`R/load_data.R` provides `load_papers()` and `load_paper_authors()`, the loaders
every script uses. `load_papers()` also applies the standard preparation: team-
size bins, within-event percentile ranks, and inverse-frequency weights.

To study a different set of events, edit `btmobile_keywords.csv` — the 25 focusing events
with their names, approximate dates, OpenAlex search strings, and years — and
re-run the acquisition chain below.

### Full pipeline, in run order

Steps 1-4 are the acquisition and processing that the data release lets you
skip. **They are slow: the OpenAlex pulls run for days, not hours.** Approximate
wall-clock times are given as a rough guide, not a benchmark.

| # | Step | Approx. time |
|---|---|---|
| 1 | `btmobile25a_openalex_api.Rmd` — pull papers from OpenAlex per keyword over a +/-3-year window, month-splitting the densest events | days |
| 2 | `btmobile25a_data_processing.Rmd` (Phase A) — stream the pulls into `papers.Rds` and `paper_authors.parquet`, apply filters, deduplicate, export the DOI list | hours |
| 3 | `btmobile25a_author_metrics.qmd`, then the manual Altmetric export, then `data_generation/btmobile25a_altmetric_merge.R` | days (API) + manual |
| 4 | `btmobile25a_data_processing.Rmd` (Phase B) — join Altmetric mentions and author metrics onto papers | hours |
| 5 | `btmobile25a_geocode.qmd`, `data_generation/btmobile25a_focusing_events.R` | hours |
| 6 | Non-event comparison: `btmobile25a_venue_extract.R`, `btmobile25a_control_pull.R` (under its watchdog), `btmobile25a_control_dois.R`, the manual Altmetric export (`btmobile25a_control_altmetric_step.sh`), then `btmobile25a_benchmark.R` | days (API) + manual + ~8 hours |
| 7 | The ML chain: `btmobile25a_ml_export.R`, `btmobile25a_ml_autogluon.py`, `btmobile25a_ml_to_export.R` | days (cluster) |
| 8 | `AnalysisExport.qmd` — fit the primary models, collect the step 6-7 results, write every reported number | ~1 hour |
| 9 | The three figure scripts | minutes |

Steps 3 and 6 require an Altmetric Explorer licence. The DOI list exported by Phase A
is submitted to Altmetric's web export in batches, and the returned CSVs are
stacked by `btmobile25a_altmetric_merge.R`. Without a licence, use the simulated
counts shipped in the release.

### The one rule

`AnalysisExport.qmd` fits the primary models, collects the saved results of the
two long-running analyses (the non-event comparison and the ML chain), and
writes every reported number to `btmobile25a_analysis_exports.Rds`. The manuscript, the SI, and the figures only
read that file. **Nothing downstream refits a model.** If you change a model,
change it there and re-export.

---

## 5. Reproduction instructions

To reproduce the quantitative results in the manuscript:

1. Follow *Installation* above.
2. Download and unpack the data release, and point `data_dir` at
   `analysis_ready/` (see *Demo*).
3. Run `quarto render AnalysisExport.qmd`. This regenerates the exports file
   from the shipped tables.
4. Run the three figure scripts to regenerate Figures 1-3.
5. Optionally, refit the non-event comparison with
   `caffeinate -ims Rscript data_generation/btmobile25a_benchmark.R` (~8 hours,
   16 GB RAM), then re-run step 3.

The manuscript itself is not in this repository. Every number it reports is in
the exports file written by step 3.

What reproduces exactly, and what does not:

| Outcome | Source | In the release |
|---|---|---|
| Response speed | OpenAlex publication dates | Reproduces exactly |
| Scholarly citations | OpenAlex citation counts | Reproduces exactly |
| News mentions | Altmetric | Simulated — will not reproduce |
| Policy citations | Altmetric | Simulated — will not reproduce |

The same holds for the non-event comparison: its scholarly-citation fit
reproduces exactly from the shipped comparison papers, while its news and policy
fits run on simulated mention counts.

The ML results (Figure 3 and the size-in-context analysis) are read from the
stored cluster run rather than retrained. Retraining with `best_quality` and no
time limit needs cluster-scale compute; a reduced budget trains fewer models and
gives different importance values.

---

## Repository map

### Shared setup

| File | What it does |
|---|---|
| `setup.R` | Loads the libraries, plot theme, and seed. Sources everything below. |
| `R/load_data.R` | `load_papers()` and `load_paper_authors()` — the loaders every script uses |
| `R/model_spec.R` | The three functional forms, the formula builder, and RMSE. Shared by `AnalysisExport.qmd` and the SI. |
| `R/altmetric_join.R` | `read_altmetric()` and `attach_altmetric()`. Used by Phase B and by the release build. |
| `R/event_labels.R` | Event labels, chronological order, and the figure colours |
| `R/varimp_plot.R` | Draws the variable-importance figure |
| `btmobile_keywords.csv` | The 25 focusing events: name, date, search terms, year |
| `data_generation/btmobile25a_crisis_type.csv` | Hand-coded event type per event |

### Getting the data

| File | What it does |
|---|---|
| `btmobile25a_openalex_api.Rmd` | Pulls papers from OpenAlex per keyword, over a +/-3-year window. Splits the densest events by month. |
| `btmobile25a_author_metrics.qmd` | Fetches corresponding-author h-index, i10, and 2-year citedness from OpenAlex |
| `data_generation/btmobile25a_wgi_fetch.R` | Fetches the six World Bank Worldwide Governance Indicators |
| `data_generation/btmobile25a_altmetric_merge.R` | Stacks the manually exported Altmetric CSVs into one file |
| `data_generation/btmobile25a_venue_extract.R` | Journal (source) per event paper, streamed from the raw pulls. Defines the journal x year cells for the comparison papers. |
| `data_generation/btmobile25a_control_pull.R` | Draws the non-event comparison papers: 2 per event paper (min 5, max 100) from each journal x year cell. Run under `btmobile25a_control_pull_watchdog.sh`, which restarts stalled pulls. |
| `data_generation/btmobile25a_control_dois.R` | Fetches the comparison papers' DOIs and writes the Altmetric submission batches |
| `data_generation/btmobile25a_control_altmetric_step.sh` | Files one manually exported Altmetric batch and queues the next |

### Processing

| File | What it does |
|---|---|
| `btmobile25a_data_processing.Rmd` | **Phase A** builds `papers.Rds` (one row per paper) and `paper_authors.parquet` (one row per paper x author x affiliation), and exports the DOI list for the Altmetric pull. **Phase B** joins the Altmetric mentions and author metrics back onto papers. |
| `btmobile25a_geocode.qmd` | Attaches OpenAlex coordinates to author institutions. Feeds Figure 1. |
| `data_generation/btmobile25a_focusing_events.R` | Counts papers per year since each event. Feeds Figure 2 and the SI. |
| `data_generation/btmobile25a_untruncate_authors.R` | Refetches the 100+ author works singly, since OpenAlex truncates authorships at 100 on the list endpoint |

### Analysis

| File | What it does |
|---|---|
| `AnalysisExport.qmd` | Fits the primary functional-form models and the secondary statistics, and writes every reported number to the export |
| `data_generation/btmobile25a_benchmark.R` | Non-event comparison: refits the primary model with the comparison papers and a paper-type interaction |
| `data_generation/btmobile25a_ml_export.R` | Builds the 13-predictor table for the size-in-context analysis |
| `data_generation/btmobile25a_ml_autogluon.py` | Trains AutoGluon per outcome. Permutation importance, plus a full-vs-team-size-only fit comparison. |
| `data_generation/btmobile25a_ml_to_export.R` | Folds the ML results into the export |

### Figures

| File | What it does |
|---|---|
| `btmobile25a_Figure1.qmd` | World map of author institutions by event, with team-size bars |
| `btmobile25a_Figure2.qmd` | Papers per year around each event (A), team size vs. impact (B) |
| `btmobile25a_Figure3.qmd` | Variable importance, 13 predictors x 4 outcomes |

### Release build

| File | What it does |
|---|---|
| `data_generation/btmobile25a_make_share.R` | Builds the public release from `$data_dir`: stages the redistributable files, rebuilds `papers.Rds` and `ml_data.parquet` on simulated Altmetric counts, and writes `MANIFEST.csv`. Refuses to write a bundle it cannot certify is free of real Altmetric values. |
| `data_generation/btmobile25a_altmetric_simulate.R` | Generates the simulated mention counts |

---

## Data provenance

| Source | Licence | Redistributed here |
|---|---|---|
| OpenAlex | CC0 | Yes |
| World Bank Worldwide Governance Indicators | CC-BY 4.0 | Yes |
| Altmetric Explorer | Proprietary, licensed | **No** — simulated substitutes ship instead |

Altmetric data is licensed and cannot be redistributed, so the release ships
simulated mention counts. That affects four columns in `papers.Rds`: `news`,
`gen`, `Policy.mentions`, and `in_altmetric`. Everything else is untouched.
`papers.Rds` carries an `altmetric_source = "SIMULATED"` attribute and
`load_papers()` warns when it detects the simulated build.

Because news and policy cannot be re-derived without a licence, the real fitted
results ship alongside the simulated inputs, so every number in the manuscript
stays checkable.

---

## Licence

Code in this repository is released under the **MIT License**, an
[OSI-approved](https://opensource.org/licenses) licence. See `LICENSE`.

The data release is licensed CC-BY 4.0, subject to the upstream terms in *Data
provenance* above.
