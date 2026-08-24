# Shared loaders for the two tables written by btmobile25a_data_processing.Rmd:
#   btmobile25a_papers.Rds             one row per paper
#   btmobile25a_paper_authors.parquet  one row per paper x author
# linked by paper_authors$paper_id -> papers$id.

# Ordered team-size bins, matching the cut() in data_processing.Rmd.
.btm_bin_labels <- c("1 - 4", "5 - 9", "10 - 19", "20 - 29", "30 - 39",
                     "40 - 49", "50 - 59", "60 - 69", "70 - 79", "80 - 89",
                     "90 - 99", "100 +")

# Papers table with the standard prep: size bins, within-event percentile ranks,
# and inverse-frequency weights. drop_truncated = TRUE removes the "100 +" bin
# entirely; no caller in the pipeline uses it.
load_papers <- function(drop_truncated = FALSE) {
  data_dir <- Sys.getenv("data_dir")
  df <- readRDS(file.path(data_dir, "OpenAlex", "btmobile25a_papers.Rds"))

  # the public release ships simulated mention counts in place of the licensed
  # Altmetric data, so news and policy results from it are not the real ones
  if (identical(attr(df, "altmetric_source"), "SIMULATED"))
    warning("Altmetric columns (news, gen, Policy.mentions) are SIMULATED. ",
            "Speed and citation results are real; news and policy results ",
            "from these data will not reproduce the published values. ",
            "See README.md in the data release.", call. = FALSE)

  # OpenAlex truncates authorships at 100 on the list endpoint, so every 100+
  # team arrives pinned at exactly 100. btmobile25a_untruncate_authors.R refetches
  # those works singly (never truncated) and stores their real counts; substitute
  # them here so authors.n, the size bins and the weights below all follow the
  # true team size. Ships in the public release too (it is OpenAlex CC0 data),
  # so released speed/citation fits reproduce the published ones.
  untrunc <- file.path(data_dir, "OpenAlex", "btmobile25a_authors_untruncated.Rds")
  if (file.exists(untrunc)) {
    df <- df %>%
      left_join(readRDS(untrunc) %>%
                  filter(fetched_ok, authors_n_full > 0) %>%
                  select(id, authors_n_full),
                by = "id") %>%
      mutate(authors.n = coalesce(authors_n_full, authors.n)) %>%
      select(-authors_n_full)
  }

  if (drop_truncated) {
    df <- df %>% filter(size.bin != "100 +")
  }
  df <- df %>%
    mutate(size.bin = factor(size.bin, levels = .btm_bin_labels,
                             ordered = TRUE))

  # Percentile ranks within each event; higher = better/faster. The Altmetric
  # outcomes (news, Policy.mentions) only exist after Phase B of
  # data_processing, so rank them only when present.
  df <- df %>%
    group_by(keyword) %>%
    mutate(
      speed.per    = percent_rank(-speed),
      citation.per = percent_rank(cited_by_count)
    )
  if ("news" %in% names(df)) {
    df <- df %>% mutate(news.per = percent_rank(news))
  }
  if ("Policy.mentions" %in% names(df)) {
    df <- df %>% mutate(policy.per = percent_rank(Policy.mentions))
  }

  df %>%
    ungroup() %>%
    add_count(authors.n, name = "n_at_size") %>%
    mutate(w = (1 / n_at_size) / mean(1 / n_at_size, na.rm = TRUE))
}

# Open the long paper x author table. `columns` reads a subset off disk;
# collect = FALSE returns an arrow query to extend with dplyr verbs first.
load_paper_authors <- function(columns = NULL, collect = TRUE) {
  data_dir <- Sys.getenv("data_dir")
  ds <- arrow::open_dataset(
    file.path(data_dir, "OpenAlex", "btmobile25a_paper_authors.parquet")
  )
  if (!is.null(columns)) ds <- dplyr::select(ds, dplyr::all_of(columns))
  if (collect) dplyr::collect(ds) else ds
}
