# Merge the batched Altmetric exports into a single raw file.
#
# The Altmetric web export caps each pull, so DOIs went out in batches and came
# back as Altmetric_pulls/batch_NNN_results.csv. Phase B of
# btmobile25a_data_processing.Rmd reads the combined file this writes.

source("setup.R")   # all packages (readr via tidyverse); run from repo root

data_dir  <- Sys.getenv("data_dir")

pull_dir <- file.path(data_dir, "Altmetric", "Altmetric_pulls")
out_file <- file.path(data_dir, "Altmetric", "btmobile25a_altmetric_raw.csv")

files <- list.files(pull_dir, pattern = "_results\\.csv$", full.names = TRUE)
stopifnot(length(files) > 0)

combined <- read_csv(files, col_types = cols(.default = "c"))

write_csv(combined, out_file)
