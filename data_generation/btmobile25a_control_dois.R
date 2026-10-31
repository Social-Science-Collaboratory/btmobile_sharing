# DOI lists for the Altmetric Explorer export of the non-event comparison papers.
#
# 1. Rebuild the comparison papers from btmobile25a_control_pull.R with the same
#    filters as btmobile25a_benchmark.R, in one seeded shuffle.
# 2. Fetch their DOIs from OpenAlex (100 ids per call) with the socket-worker +
#    system-curl approach from btmobile25a_control_pull.R (httr2's parallel
#    requests stalled). Run under `caffeinate -ims`: this Mac idle-sleeps after
#    1 minute, which freezes network requests mid-transfer.
# 3. Write every distinct DOI, in shuffled order, as 25k-row submission batches
#    in the Phase A format (id, doi, title), mirroring Altmetric/doi_list/. The
#    manual export of each batch is filed by btmobile25a_control_altmetric_step.sh
#    as Altmetric/controls/Altmetric_pulls/batch_NNN_results.csv.
#
# The released lists were written in two stages: a random first 500,000 DOIs
# (batches 001-020), then all the rest (021+). A fresh run writes the same DOIs,
# but not in the same batches. Existing batch files are never overwritten.
#
# Output: Altmetric/controls/control_dois_fetched.Rds,
#         Altmetric/controls/doi_list/control_doi_batch_NNN.csv

source("setup.R")
data_dir <- Sys.getenv("data_dir")
oa_dir   <- file.path(data_dir, "OpenAlex")
alt_dir  <- file.path(data_dir, "Altmetric", "controls")
api_key  <- Sys.getenv("openalexR.apikey")
batch_rows <- 25000      # matches the ~24.5k DOIs per batch of the main export

# ---- 1. comparison papers, same filters as btmobile25a_benchmark.R -----------
event_ids <- readRDS(file.path(oa_dir, "btmobile25a_papers.Rds"))$id
ctrl <- list.files(file.path(oa_dir, "btmobile25a_controls"), full.names = TRUE) %>%
  map_dfr(readRDS) %>%
  filter(!is.na(id), !failed, !id %in% event_ids, authors.n > 0, !truncated) %>%
  filter(!str_detect(coalesce(title, ""), regex(
    "Transactions of|Transactions on|Conference|Annual meeting|Symposium|Proceedings of|Table of Contents",
    ignore_case = TRUE))) %>%
  distinct(id, .keep_all = TRUE) %>%
  select(id, title, cell)
set.seed(1967)
ctrl <- ctrl[sample(nrow(ctrl)), ]
cat(nrow(ctrl), "comparison papers\n")

# ---- 2. DOIs from OpenAlex ----------------------------------------------------
curl_get <- function(url) {
  out <- suppressWarnings(system2(
    "curl", c("-s", "-4", "--http1.1", "--compressed", "--max-time", "30",
              "-w", "'\\n%{http_code}'", "-K", "-"),
    input = sprintf('url = "%s"', url), stdout = TRUE, stderr = FALSE))
  if (length(out) < 2) return(list(status = 0L, body = NULL))
  list(status = as.integer(out[length(out)]),
       body = paste(out[-length(out)], collapse = "\n"))
}

fetch_dois <- function(ids) {
  url <- paste0("https://api.openalex.org/works?filter=openalex:",
                paste(sub("https://openalex.org/", "", ids), collapse = "|"),
                "&per_page=100&select=id,doi&api_key=", api_key)
  for (attempt in 1:5) {
    r <- curl_get(url)
    if (r$status == 200L) {
      res <- tryCatch(jsonlite::fromJSON(r$body)$results, error = function(e) NULL)
      if (!is.null(res)) {
        if (length(res) == 0) return(tibble(id = character(), doi = character()))
        return(tibble(id = res$id, doi = res$doi))
      }
    }
    Sys.sleep(attempt)
  }
  tibble(id = ids, doi = NA_character_, failed = TRUE)
}

doi_path <- file.path(alt_dir, "control_dois_fetched.Rds")
if (!file.exists(doi_path)) {
  stopifnot("openalexR.apikey missing from .Renviron" = nzchar(api_key))
  dir.create(alt_dir, recursive = TRUE, showWarnings = FALSE)
  groups <- split(ctrl$id, ceiling(seq_len(nrow(ctrl)) / 100))
  cl <- parallel::makeCluster(6)
  invisible(parallel::clusterEvalQ(cl, suppressMessages(library(tidyverse))))
  parallel::clusterExport(cl, c("api_key", "curl_get", "fetch_dois"))
  saveRDS(bind_rows(parallel::parLapply(cl, groups, fetch_dois)), doi_path)
  parallel::stopCluster(cl)
}
dois <- readRDS(doi_path)
cat("DOI lookups:", nrow(dois), "returned;", sum(dois$failed %in% TRUE), "failed;",
    sum(!is.na(dois$doi)), "with DOI\n")
stopifnot(sum(dois$failed %in% TRUE) == 0)

# ---- 3. submission batches in the Phase A format ------------------------------
# A bare "https://doi.org/" is no DOI at all, so it is never submitted.
doi_list <- ctrl %>%
  inner_join(dois %>% filter(!is.na(doi), doi != "", doi != "https://doi.org/") %>%
               select(id, doi), by = "id") %>%
  distinct(doi, .keep_all = TRUE) %>%
  select(id, doi, title)

list_dir <- file.path(alt_dir, "doi_list")
if (length(list.files(list_dir)) > 0) {
  cat("DOI lists already in", list_dir, "-- not overwritten\n")
} else {
  dir.create(list_dir, recursive = TRUE, showWarnings = FALSE)
  for (i in seq_len(ceiling(nrow(doi_list) / batch_rows))) {
    write.csv(doi_list[(batch_rows * (i - 1) + 1):min(nrow(doi_list), batch_rows * i), ],
              file.path(list_dir, sprintf("control_doi_batch_%03d.csv", i)),
              row.names = FALSE)
  }
  dir.create(file.path(alt_dir, "Altmetric_pulls"), showWarnings = FALSE)
  cat(nrow(doi_list), "DOIs written to", ceiling(nrow(doi_list) / batch_rows),
      "batch files in", list_dir, "\n")
}
