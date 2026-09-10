#########
# general script for setting up environment in R
#########

# Packages every script needs. Anything missing is installed from CRAN on first
# run, so a fresh machine needs only R itself.
.btm_pkgs <- c(
  'tidyverse',
  'glue',
  'arrow',            # parquet read/write (paper_authors, ML tables)
  'openalexR',        # OpenAlex API client
  'countrycode',      # region lookups (data processing)
  'ISOcodes',         # language validation (data processing)
  'lme4',
  'lmerTest',         # adds p-values to lmer summaries
  'cowplot',          # multi-panel figures
  'sf',               # spatial geometry (map)
  'rnaturalearth',    # country basemaps (map)
  'rnaturalearthdata'
)

.btm_missing <- .btm_pkgs[!vapply(.btm_pkgs, requireNamespace, logical(1),
                                  quietly = TRUE)]
if (length(.btm_missing)) {
  message("Installing missing packages: ", paste(.btm_missing, collapse = ", "))
  install.packages(.btm_missing, repos = "https://cloud.r-project.org")
}

invisible(lapply(.btm_pkgs, library, character.only = TRUE))
rm(.btm_pkgs, .btm_missing)

# OpenAlex polite-pool API mailing key
options(openalexR.mailto = Sys.getenv("openalexR.mailto"))

# set plotting theme
theme_set(theme_classic())

# turn off scientific notation
options(scipen = 999)

# set seed for reproducibility
set.seed(1967)

# shared data loaders (load_papers, load_paper_authors)
source("R/load_data.R")

# shared primary-model spec (lmer_ctrl, form_rhs, event_fml, rmse)
source("R/model_spec.R")

# shared Altmetric join (read_altmetric, attach_altmetric)
source("R/altmetric_join.R")
