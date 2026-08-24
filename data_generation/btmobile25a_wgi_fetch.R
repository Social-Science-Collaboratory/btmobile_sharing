# Fetch the six Worldwide Governance Indicator estimates from World Bank API
# source 3 and write btmobile25a_wgi.Rds. Stops if the series no longer matches
# the existing file, i.e. if the World Bank has revised the WGI.

source("setup.R")
data_dir <- Sys.getenv("data_dir")
options(timeout = 600)

codes <- c(wgi_ge = "GOV_WGI_GE.EST", wgi_va = "GOV_WGI_VA.EST",
           wgi_pv = "GOV_WGI_PV.EST", wgi_rq = "GOV_WGI_RQ.EST",
           wgi_rl = "GOV_WGI_RL.EST", wgi_cc = "GOV_WGI_CC.EST")

fetch <- function(code) {
  u <- sprintf(paste0("https://api.worldbank.org/v2/country/all/indicator/%s",
                      "?format=json&source=3&date=1996:2022&per_page=20000"), code)
  for (i in 1:4) {
    j <- tryCatch(jsonlite::fromJSON(u, simplifyVector = FALSE), error = function(e) NULL)
    if (!is.null(j)) break
    Sys.sleep(5 * i)
  }
  if (is.null(j)) stop("could not fetch ", code)
  stopifnot(j[[1]]$pages == 1)
  cat(sprintf("  %-15s %5d rows, lastupdated %s\n", code, j[[1]]$total, j[[1]]$lastupdated))

  tibble(iso3c   = map_chr(j[[2]], "countryiso3code"),
         iso2c   = map_chr(j[[2]], list("country", "id")),
         country = map_chr(j[[2]], list("country", "value")),
         year    = as.integer(map_chr(j[[2]], "date")),
         value   = map_dbl(j[[2]], ~ .x$value %||% NA_real_))
}

wgi <- reduce(imap(codes, ~ rename(fetch(.x), !!.y := value)),
              full_join, by = c("iso3c", "iso2c", "country", "year"))

out <- file.path(data_dir, "WorldBank", "btmobile25a_wgi.Rds")
if (file.exists(out) && !isTRUE(all.equal(readRDS(out), wgi)))
  stop("fetched series differs from ", out,
       " -- the World Bank has revised the WGI; downstream results assume the old values")

dir.create(dirname(out), showWarnings = FALSE, recursive = TRUE)
saveRDS(wgi, out)