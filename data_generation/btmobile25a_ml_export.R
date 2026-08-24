# Build the modeling table for the "size in context" secondary analysis.
#
#   Rscript data_generation/btmobile25a_ml_export.R

source("setup.R")
data_dir <- Sys.getenv("data_dir")

# corr_au_* columns already come from papers.Rds (joined in data_processing.Rmd).
DF <- load_papers()

au_country   <- "corr_au_country"
au_h_index   <- "corr_au_h_index"
au_inst_type <- "corr_au_inst_type"

# World Bank WGI (6 dims), interpolated per country
wgi_cols <- c("wgi_ge", "wgi_va", "wgi_pv", "wgi_rq", "wgi_rl", "wgi_cc")
wgi <- readRDS(file.path(data_dir, "WorldBank", "btmobile25a_wgi.Rds")) %>%
  filter(!is.na(iso2c), iso2c != "") %>%
  tidyr::complete(iso2c, year = 1996:2022) %>%
  arrange(iso2c, year) %>%
  group_by(iso2c) %>%
  mutate(across(all_of(wgi_cols), ~ if (sum(!is.na(.x)) < 2) .x
                                    else approx(year, .x, xout = year, rule = 2)$y)) %>%
  ungroup() %>%
  select(iso2c, year, all_of(wgi_cols))

DF <- DF %>%
  left_join(wgi, by = setNames(c("iso2c", "year"), c(au_country, "publication_year")))

# assemble modeling table
outcomes   <- c("speed.per", "citation.per", "news.per", "policy.per")
predictors <- c("authors.n", "unique_institutions", "unique_country_codes",
                "n_references", au_h_index, au_inst_type,
                "domain", wgi_cols)

ml <- DF %>%
  mutate(across(all_of(c(au_inst_type, "domain")), as.character)) %>%
  select(keyword, w, all_of(outcomes), all_of(predictors))

out_dir  <- file.path(data_dir, "exports", "ml")
out_file <- "btmobile25a_ml_data.parquet"

dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
arrow::write_parquet(ml, file.path(out_dir, out_file))