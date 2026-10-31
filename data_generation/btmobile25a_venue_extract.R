# Journal (source) of every event paper, which make_papers() in
# btmobile25a_data_processing.Rmd drops. Defines the journal x year cells that
# btmobile25a_control_pull.R draws the non-event comparison papers from. Streams
# the per-keyword pulls one file at a time (the full nested pull does not fit in
# RAM) and keeps only papers already in btmobile25a_papers.Rds.
#
# Output: OpenAlex/btmobile25a_paper_venue.Rds, one row per (id, keyword).

source("setup.R")
oa_dir <- file.path(Sys.getenv("data_dir"), "OpenAlex")

keep <- readRDS(file.path(oa_dir, "btmobile25a_papers.Rds")) %>%
  select(id, keyword)

files <- list.files(file.path(oa_dir, "per_keyword"), pattern = "[.]Rds$",
                    full.names = TRUE)
acc <- vector("list", length(files))

for (i in seq_along(files)) {
  df <- readRDS(files[[i]]) %>%
    semi_join(keep, by = c("id", "keyword"))
  if (nrow(df) > 0) {
    acc[[i]] <- df %>%
      select(id, keyword, source_id, source_display_name, issn_l,
             host_organization_name)
  }
  cat(sprintf("[%3d/%d] %-60s %d\n", i, length(files),
              substr(basename(files[[i]]), 1, 60), nrow(df)))
  rm(df); gc(verbose = FALSE)
}

venue <- bind_rows(acc) %>% distinct(id, keyword, .keep_all = TRUE)
cat("rows:", nrow(venue), " of ", nrow(keep), "papers\n")
saveRDS(venue, file.path(oa_dir, "btmobile25a_paper_venue.Rds"))
