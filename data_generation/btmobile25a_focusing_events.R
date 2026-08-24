# Papers vs. time-relative-to-event, read from
# figure/btmobile25a_focusing_events_data.Rds by Figure 2 (Panel A),
# AnalysisExport.qmd, and the SI.
#
# Reads the raw per-keyword pulls rather than papers.Rds: papers.Rds is filtered
# to speed > 0, and the pre-event baseline is what makes the flat-before,
# surge-after pattern visible.
#
#   bin = yearly bin centre in days from the event, negative before and positive
#         after (+/-182.5, +/-547.5, +/-912.5, so none falls on day 0)
#   n   = that event's papers in the bin

source("setup.R")
source("R/event_labels.R")   # facet_labels, event_order

data_dir   <- Sys.getenv("data_dir")
per_kw_dir <- file.path(data_dir, "OpenAlex", "per_keyword")
agg_path   <- file.path("figure", "btmobile25a_focusing_events_data.Rds")

WINDOW  <- 365 * 3           # keep +/- 3 years around the event
BINW    <- 365               # bin width in days (yearly)
rebuild <- "--rebuild" %in% commandArgs(trailingOnly = TRUE)

# The binned output is committed (~1 KB) because the raw pulls behind it are
# 3.8 GB and are not shared, so this no-ops for anyone without them.
if (!rebuild && file.exists(agg_path)) {
  cat("Cache exists; pass --rebuild to regenerate:", agg_path, "\n")
} else {
  # event metadata: keyword (== raw `keyword` col) -> clean label + date
  kw_meta <- read_csv("btmobile_keywords.csv", show_col_types = FALSE) %>%
    transmute(
      keyword     = search_term,
      event_date  = as.Date(approximate_date),
      clean_label = unname(facet_labels[event])
    )

  # Same content filters as make_papers(), minus the speed > 0 cut so pre-event
  # papers survive.
  title_drop <- regex(
    "Transactions of|Transactions on|Conference|Annual meeting|Symposium|Proceedings of|Table of Contents",
    ignore_case = TRUE)

  files <- list.files(per_kw_dir, pattern = "[.]Rds$", full.names = TRUE)
  acc   <- vector("list", length(files))
  for (i in seq_along(files)) {
    df <- readRDS(files[[i]])
    acc[[i]] <- df %>%
      filter(type == "article", lengths(authorships) > 0,
             !str_detect(title, title_drop)) %>%
      transmute(keyword, publication_date = as.Date(publication_date))
    cat(sprintf("[%2d/%d] %-55s %d articles\n", i, length(files),
                basename(files[[i]]), nrow(acc[[i]])))
    rm(df); gc(verbose = FALSE)
  }

  # days relative to event, within +/- 3 years; counted into yearly bins per event
  agg <- bind_rows(acc) %>%
    inner_join(kw_meta, by = "keyword") %>%
    mutate(days = as.numeric(publication_date - event_date)) %>%
    filter(!is.na(days), days >= -WINDOW, days <= WINDOW) %>%
    mutate(
      clean_label = factor(clean_label, levels = event_order),
      # 3 symmetric bins per side.
      bin         = floor(pmin(days, WINDOW - 1) / BINW) * BINW + BINW / 2
    ) %>%
    count(clean_label, bin, name = "n")

  saveRDS(agg, agg_path)
  cat("Saved", nrow(agg), "binned rows ->", agg_path, "\n")
}
