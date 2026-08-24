# OpenAlex truncates the authorships list at 100 when works are returned from the
# list endpoint, so every 100+ team in btmobile25a_papers.Rds sits at a fabricated
# authors.n = 100. The single-work endpoint is never truncated, so this refetches
# those works one at a time and writes btmobile25a_authors_untruncated.Rds:
# one row per work with its true author count. Resumable — rerun to fill gaps.

source("setup.R")
data_dir <- Sys.getenv("data_dir")

out <- file.path(data_dir, "OpenAlex", "btmobile25a_authors_untruncated.Rds")
mailto <- getOption("openalexR.mailto")
if (is.null(mailto) || !nzchar(mailto)) stop("set openalexR.mailto in .Renviron before running")

targets <- load_papers() %>%
  filter(authors.n == 100) %>%
  distinct(id, doi)
cat("truncated works to refetch:", nrow(targets), "\n")

done <- if (file.exists(out)) readRDS(out) else
  tibble(id = character(), authors_n_full = integer(), n_institutions = integer(),
         fetched_ok = logical())
todo <- targets %>% filter(!id %in% done$id[done$fetched_ok])
cat("already cached:", sum(done$fetched_ok), "| remaining:", nrow(todo), "\n")

fetch_one <- function(id) {
  u <- paste0("https://api.openalex.org/works/", sub(".*/", "", id), "?mailto=", mailto)
  for (i in 1:4) {
    j <- tryCatch(jsonlite::fromJSON(u, simplifyVector = FALSE), error = function(e) NULL)
    if (!is.null(j)) {
      return(tibble(id = id,
                    authors_n_full = length(j$authorships),
                    n_institutions = j$institutions_distinct_count %||% NA_integer_,
                    fetched_ok     = TRUE))
    }
    Sys.sleep(2 * i)
  }
  tibble(id = id, authors_n_full = NA_integer_, n_institutions = NA_integer_,
         fetched_ok = FALSE)
}

# Polite pool allows 10 requests/sec; 0.12s keeps a margin. Written every 200
# works so an interrupted run resumes rather than restarts.
res <- done
for (i in seq_len(nrow(todo))) {
  res <- bind_rows(res, fetch_one(todo$id[i]))
  Sys.sleep(0.12)
  if (i %% 200 == 0 || i == nrow(todo)) {
    saveRDS(res, out)
    cat(sprintf("  %5d / %5d fetched\n", i, nrow(todo)))
  }
}

dir.create(dirname(out), showWarnings = FALSE, recursive = TRUE)
saveRDS(res, out)

ok <- res %>% filter(fetched_ok)
cat("\nfetched:", nrow(ok), "of", nrow(targets),
    "| failed:", sum(!res$fetched_ok), "\n")
cat("author counts still == 100:", sum(ok$authors_n_full == 100), "\n")
print(summary(ok$authors_n_full))
cat("\nquantiles:\n"); print(quantile(ok$authors_n_full, c(.5, .9, .99, 1)))
