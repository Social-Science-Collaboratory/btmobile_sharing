#########
# general script for setting up environment in R
#########

# load libraries
library('tidyverse')
library('glue')
library('arrow')         # parquet read/write (paper_authors, ML tables)
library('openalexR')     # OpenAlex API client
library('countrycode')   # region lookups (data processing)
library('ISOcodes')      # language validation (data processing)
library('lme4')
library('lmerTest')      # adds p-values to lmer summaries
library('cowplot')       # multi-panel figures
library('sf')            # spatial geometry (map)
library('rnaturalearth') # country basemaps (map)
library('rnaturalearthdata')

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
