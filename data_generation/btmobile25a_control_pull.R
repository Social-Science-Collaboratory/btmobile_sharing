# Non-event comparison papers: random draws from the same journal x publication
# year as every venue-bearing event paper.
#
# For each distinct (source, year) cell among the 1.48M event papers (~236k
# cells), draw a seeded random sample of 2 controls per event paper in the cell
# (min 5, max 100) from all OpenAlex articles in that journal-year. Event papers
# that land in the draw are removed in btmobile25a_benchmark.R, by id against
# the full event set.
#
# One metered list call per cell (~$24 at $0.10 / 1,000). Requests run in
# parallel under OpenAlex's 30 req/s key limit. Resumable: finished cells are
# saved in parts and skipped on rerun.
#
# Run from the repo root under btmobile25a_control_pull_watchdog.sh, which
# restarts the pull if it stalls.
#
# Output: OpenAlex/btmobile25a_control_cells.Rds,
#         OpenAlex/btmobile25a_controls/part_*.Rds

source("setup.R")
library(httr2)
oa_dir  <- file.path(Sys.getenv("data_dir"), "OpenAlex")
api_key <- Sys.getenv("openalexR.apikey")
stopifnot("openalexR.apikey missing from .Renviron" = nzchar(api_key))

parts_dir <- file.path(oa_dir, "btmobile25a_controls")
dir.create(parts_dir, showWarnings = FALSE)

# ---- cells and draw sizes ----------------------------------------------------
cells_path <- file.path(oa_dir, "btmobile25a_control_cells.Rds")
if (!file.exists(cells_path)) {
  venue <- readRDS(file.path(oa_dir, "btmobile25a_paper_venue.Rds")) %>%
    select(id, keyword, source_id)
  load_papers() %>%
    select(id, keyword, publication_year) %>%
    left_join(venue, by = c("id", "keyword")) %>%
    filter(!is.na(source_id)) %>%
    count(source_id, publication_year, name = "n_event") %>%
    mutate(n_draw = pmin(100L, pmax(5L, 2L * n_event)),
           cell   = paste(sub("https://openalex.org/", "", source_id),
                          publication_year, sep = "_")) %>%
    saveRDS(cells_path)
}
cells <- readRDS(cells_path)

# Failed cells are not "done", so a rerun retries them.
done <- list.files(parts_dir, full.names = TRUE) %>%
  map(~ readRDS(.x) %>% filter(!failed) %>% pull(cell) %>% unique()) %>% unlist()
todo <- cells %>% filter(!cell %in% done)
# CONTROL_LIMIT=n fetches only the first n remaining cells (trial runs).
lim  <- as.integer(Sys.getenv("CONTROL_LIMIT", "0"))
if (lim > 0) todo <- head(todo, lim)
cat(nrow(cells), "cells;", nrow(todo), "to fetch\n")

# ---- requests ----------------------------------------------------------------
make_req <- function(src, yr, n) {
  request("https://api.openalex.org/works") %>%
    req_url_query(
      filter   = paste0("primary_location.source.id:", sub("https://openalex.org/", "", src),
                        ",publication_year:", yr,
                        ",type:article,is_paratext:false,authors_count:>0"),
      per_page = n,
      select   = "id,title,publication_date,cited_by_count,authorships,is_authors_truncated",
      api_key  = api_key,
      sample   = n,
      seed     = 1967
    ) %>%
    req_timeout(10) %>%
    # HTTP/1.1 (CURL_HTTP_VERSION_1_1), IPv4 (CURL_IPRESOLVE_V4).
    req_options(http_version = 2, ipresolve = 1) %>%  # IPv4: steadier than IPv6 here
    req_error(is_error = ~ FALSE)
}

# httr2's req_perform_parallel() (curl multi) intermittently stalled forever
# with no timeout firing, whatever the throttle, retry, pool size or HTTP version.
# Instead, 6 socket workers (forks crash on macOS once curl/Foundation is
# loaded) each send requests one at a time (single curl handle,
# where the 10 s timeout is reliable): ~4 req/s each (~24 total), under OpenAlex's 30 req/s.
# 429s, timeouts and 5xx are retried up to five times with a growing pause, same
# seeded draw each time; cells still failing are saved as failed and retried on
# the next run.
# R's curl handle did not always honour req_timeout(): single requests hung for
# 30-600 s, stalling a worker. Each request therefore runs through the system
# curl binary, whose --max-time is enforced by the process itself. The URL
# (with the API key) goes in on stdin via -K, so the key never appears in ps.
# CONTROL_TRACE=<file> logs every request's start, duration and outcome.
trace_file <- Sys.getenv("CONTROL_TRACE")
curl_get <- function(url) {
  out <- suppressWarnings(system2(
    "curl", c("-s", "-4", "--http1.1", "--compressed", "--max-time", "20",
              "-w", "'\\n%{http_code}'", "-K", "-"),
    input = sprintf('url = "%s"', url), stdout = TRUE, stderr = FALSE))
  if (length(out) < 2) return(list(status = 0L, body = NULL))
  list(status = as.integer(out[length(out)]),
       body = paste(out[-length(out)], collapse = "\n"))
}

parse_body <- function(body) {
  r <- jsonlite::fromJSON(body, simplifyVector = FALSE)$results
  if (length(r) == 0) return(tibble(id = character()))
  tibble(
    id               = map_chr(r, "id"),
    title            = map_chr(r, ~ .x$title %||% NA_character_),
    publication_date = as.Date(map_chr(r, ~ .x$publication_date %||% NA_character_)),
    cited_by_count   = map_int(r, ~ as.integer(.x$cited_by_count %||% NA)),
    authors.n        = map_int(r, ~ length(.x$authorships)),
    truncated        = map_lgl(r, ~ isTRUE(.x$is_authors_truncated))
  )
}

fetch_one <- function(src, yr, n) {
  url <- make_req(src, yr, n)$url
  for (attempt in 1:5) {
    t0 <- Sys.time()
    r  <- curl_get(url)
    if (nzchar(trace_file))
      cat(sprintf("%s pid=%d %s_%s n=%d %.2fs status=%d\n", format(t0, "%H:%M:%OS2"),
                  Sys.getpid(), sub("https://openalex.org/", "", src), yr, n,
                  as.numeric(difftime(Sys.time(), t0, units = "secs")), r$status),
          file = trace_file, append = TRUE)
    if (r$status == 200L) {
      out <- tryCatch(parse_body(r$body), error = function(e) NULL)
      if (!is.null(out)) return(out)
    }
    Sys.sleep(attempt)
  }
  NULL
}

fetch_batch <- function(b) {
  idx <- split(seq_len(nrow(b)), seq_len(nrow(b)) %% 6)
  res <- parallel::parLapply(cl, idx, function(ii, b)
    lapply(ii, function(i) fetch_one(b$source_id[i], b$publication_year[i], b$n_draw[i])),
    b = b)
  parsed <- vector("list", nrow(b))
  for (k in seq_along(idx))
    if (is.list(res[[k]]) && !inherits(res[[k]], "try-error")) parsed[idx[[k]]] <- res[[k]]
  parsed
}

cl <- parallel::makeCluster(6)
parallel::clusterEvalQ(cl, suppressMessages({library(tidyverse); library(httr2)}))
parallel::clusterExport(cl, c("api_key", "make_req", "curl_get", "parse_body", "fetch_one", "trace_file"))

chunk <- 500
for (start in seq(1, nrow(todo), by = chunk)) {
  b <- todo[start:min(start + chunk - 1, nrow(todo)), ]
  # Anything still failing after fetch_batch()'s retries is saved as failed and
  # retried on the next run.
  parsed <- fetch_batch(b)

  part <- map2_dfr(parsed, b$cell, function(p, cl) {
    if (is.null(p)) return(tibble(id = NA_character_, cell = cl, failed = TRUE))
    if (nrow(p) == 0) return(tibble(id = NA_character_, cell = cl, failed = FALSE))
    mutate(p, cell = cl, failed = FALSE)
  })
  saveRDS(part, file.path(parts_dir, sprintf("part_%s_%06d.Rds",
                                             format(Sys.time(), "%Y%m%d%H%M%S"), start)))
  cat(sprintf("%s  %6d / %d cells  (%d failed)\n", format(Sys.time(), "%H:%M:%S"),
              start + nrow(b) - 1, nrow(todo), sum(map_lgl(parsed, is.null))))
}
parallel::stopCluster(cl)
