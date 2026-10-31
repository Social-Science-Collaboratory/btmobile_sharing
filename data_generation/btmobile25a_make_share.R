# Build the public data release from $data_dir.
#
# The bundle mirrors the $data_dir layout, so pointing data_dir at it lets every
# script in the repo run unmodified. papers.Rds and ml_data.parquet are rebuilt on
# simulated Altmetric counts rather than copied; the licensed Altmetric inputs,
# model trees, and working backups are excluded. Stops without writing a bundle if
# it cannot certify that no real Altmetric value reached it.

source("setup.R")

data_dir <- Sys.getenv("data_dir")

share_dir <- file.path(data_dir, "share")
sim_dir   <- file.path(share_dir, "_simulated")
bundle    <- file.path(share_dir, "analysis_ready")
raw_out   <- file.path(share_dir, "raw_openalex")
with_raw  <- "--with-raw" %in% commandArgs(trailingOnly = TRUE)

unlink(bundle, recursive = TRUE)
dir.create(bundle, recursive = TRUE, showWarnings = FALSE)

# staging helpers

manifest <- list()

record <- function(path, provenance, note = "") {
  if (!file.exists(path))
    stop("expected bundle file was never written: ", path)
  manifest[[length(manifest) + 1]] <<- tibble(
    file       = sub(paste0("^", share_dir, "/"), "", path),
    mb         = round(file.size(path) / 1e6, 2),
    md5        = unname(tools::md5sum(path)),
    provenance = provenance,
    note       = note
  )
}

stage <- function(rel, provenance, note = "", from = data_dir, to = bundle) {
  src <- file.path(from, rel)
  dst <- file.path(to, rel)
  dir.create(dirname(dst), recursive = TRUE, showWarnings = FALSE)
  stopifnot(file.copy(src, dst, overwrite = TRUE))
  record(dst, provenance, note)
}

# stage
stage("OpenAlex/btmobile25a_paper_authors.parquet", "real",
      "one row per paper x author x affiliation")
stage("OpenAlex/btmobile25a_corr_author_metrics.Rds", "real")
stage("OpenAlex/btmobile25a_authors_untruncated.Rds", "real",
      "true author counts for the 100+ records, refetched singly from OpenAlex")
stage("WorldBank/btmobile25a_wgi.Rds", "real", "World Bank WGI, CC-BY 4.0")

stage("location/btmobile25a_geocode_authors.Rds", "real",
      "institution coordinates, from OpenAlex")
stage("location/btmobile25a_geocode_oa.Rds", "real")

# simulated Altmetric
dir.create(file.path(bundle, "Altmetric"), recursive = TRUE, showWarnings = FALSE)
for (f in list.files(sim_dir, pattern = "[.]csv$")) {
  stopifnot(file.copy(file.path(sim_dir, f),
                      file.path(bundle, "Altmetric", f), overwrite = TRUE))
  record(file.path(bundle, "Altmetric", f), "simulated",
         "SIMULATED, not real Altmetric data")
}

# The bridge reads only id and doi. Titles are already in papers.Rds and account
# for over half the 239 MB, so they go.
doi_out <- file.path(bundle, "Altmetric", "doi_list")
dir.create(doi_out, recursive = TRUE, showWarnings = FALSE)
for (f in list.files(file.path(data_dir, "Altmetric", "doi_list"),
                     pattern = "btmobile25a_data_doi", full.names = TRUE)) {
  out <- file.path(doi_out, basename(f))
  read.csv(f) %>% select(id, doi) %>% write.csv(out, row.names = FALSE)
  record(out, "real", "OpenAlex id <-> DOI bridge; title column dropped")
}

# rebuild papers.Rds on the simulated counts
real_papers <- readRDS(file.path(data_dir, "OpenAlex", "btmobile25a_papers.Rds"))

sim_altmetric <- read_altmetric(
  raw_file = file.path(bundle, "Altmetric", "btmobile25a_altmetric_raw.csv"),
  doi_dir  = doi_out
)

# select() restores the real column order; attach_altmetric() appends the mention
# columns, which land after the corr_au_* block when the input is already enriched.
share_papers <- attach_altmetric(real_papers, sim_altmetric) %>%
  select(all_of(names(real_papers)))

attr(share_papers, "altmetric_source") <- "SIMULATED"

papers_out <- file.path(bundle, "OpenAlex", "btmobile25a_papers.Rds")
dir.create(dirname(papers_out), recursive = TRUE, showWarnings = FALSE)
saveRDS(share_papers, papers_out)
record(papers_out, "regenerated",
       "OpenAlex columns real; news/gen/Policy.mentions/in_altmetric SIMULATED")

saveRDS(sim_altmetric,
        file.path(bundle, "Altmetric", "btmobile25a_altmetric_processed.Rds"))
record(file.path(bundle, "Altmetric", "btmobile25a_altmetric_processed.Rds"),
       "regenerated", "SIMULATED mention counts joined to OpenAlex ids")

# rebuild ml_data.parquet by running the production script

# Run against the bundle so the released table comes out of the production script,
# just fed simulated outcomes. --no-environ matters: .Renviron is applied at R
# startup and would override data_dir, sending the subprocess back to the real
# directory and overwriting the production table.
system2("Rscript", c("--no-environ", "data_generation/btmobile25a_ml_export.R"),
        env = paste0("data_dir=", shQuote(bundle)))
record(file.path(bundle, "exports", "ml", "btmobile25a_ml_data.parquet"),
       "regenerated", "news.per/policy.per derived from SIMULATED counts")

# non-event comparison papers (btmobile25a_benchmark.R)

stage("OpenAlex/btmobile25a_paper_venue.Rds", "real", "journal of each event paper")
stage("OpenAlex/btmobile25a_control_cells.Rds", "real", "journal x year cells drawn from")
for (f in list.files(file.path(data_dir, "OpenAlex", "btmobile25a_controls")))
  stage(file.path("OpenAlex", "btmobile25a_controls", f), "real",
        "comparison papers drawn from OpenAlex")
stage("Altmetric/controls/control_dois_fetched.Rds", "real",
      "OpenAlex id <-> DOI for the comparison papers")

ctrl_doi_out <- file.path(bundle, "Altmetric", "controls", "doi_list")
dir.create(ctrl_doi_out, recursive = TRUE, showWarnings = FALSE)
for (f in list.files(file.path(data_dir, "Altmetric", "controls", "doi_list"),
                     full.names = TRUE)) {
  out <- file.path(ctrl_doi_out, basename(f))
  read.csv(f) %>% select(id, doi) %>% write.csv(out, row.names = FALSE)
  record(out, "real", "comparison-paper DOIs submitted to Altmetric; title column dropped")
}

# Named like a batch export so benchmark.R reads it unmodified; certify() below
# admits only this file under Altmetric_pulls.
stage("simulated_results.csv", "simulated",
      "SIMULATED comparison-paper mentions, not real Altmetric data",
      from = file.path(sim_dir, "controls"),
      to = file.path(bundle, "Altmetric", "controls", "Altmetric_pulls"))

# real analysis outputs

# Real results, shipped so the manuscript's numbers stay checkable even though the
# simulated inputs above will not reproduce them.
stage("exports/btmobile25a_analysis_exports.Rds", "real result",
      "the numbers the manuscript reports; not reproducible from simulated inputs")
stage("exports/btmobile25a_benchmark.Rds", "real result",
      "non-event comparison fits; news/policy not reproducible from simulated inputs")
for (f in c("btmobile25a_varimp_summary.parquet", "btmobile25a_varimp_summary.csv",
            "btmobile25a_varimp_per_model.parquet",
            "btmobile25a_fit_comparison.parquet", "btmobile25a_fit_comparison.csv"))
  stage(file.path("exports/ml", f), "real result",
        "fitted on real Altmetric outcomes")

# raw per-keyword pulls (optional tier)

if (with_raw) {
  unlink(raw_out, recursive = TRUE)
  src <- file.path(data_dir, "OpenAlex", "per_keyword")
  for (f in list.files(src, pattern = "[.]Rds$")) {
    stage(file.path("OpenAlex", "per_keyword", f), "real",
          "raw OpenAlex pull", to = raw_out)
  }
} else {
  cat("skipping raw per-keyword pulls (pass --with-raw to include them)\n")
}

# certify

mf <- bind_rows(manifest)
fail <- character()

# no real Altmetric value survived into the released papers table
for (v in c("news", "gen", "Policy.mentions", "in_altmetric")) {
  if (identical(real_papers[[v]], share_papers[[v]]))
    fail <- c(fail, paste("released papers.Rds column is identical to real:", v))
}

# nothing in the bundle is a byte-for-byte copy of a licensed Altmetric file
# DOI lists and the id <-> DOI lookup are OpenAlex data, shipped on purpose.
real_alt <- list.files(file.path(data_dir, "Altmetric"), recursive = TRUE,
                       full.names = TRUE, pattern = "[.](csv|Rds)$")
real_alt <- real_alt[!grepl("doi_list|control_dois_fetched", real_alt)]
if (length(real_alt)) {
  clash <- intersect(mf$md5, unname(tools::md5sum(real_alt)))
  if (length(clash))
    fail <- c(fail, paste("bundle file matches a real Altmetric file:",
                          paste(mf$file[mf$md5 %in% clash], collapse = ", ")))
}

# excluded material really is absent
staged <- list.files(share_dir, recursive = TRUE)
# The only file admitted under an Altmetric_pulls folder is the simulated one.
for (pat in c("altmetric_raw_real", "Altmetric_pulls/(?!simulated_results[.]csv$)",
              "autogluon_models", "ag_models", "_checkpoints", "PREROLL",
              "_truncated_backup", "OpenAlex_data_raw", "^old/")) {
  if (any(grepl(pat, staged, perl = TRUE)))
    fail <- c(fail, paste("excluded material present in bundle:", pat))
}

# GitHub caps a single release asset at 2 GB, and the bundle ships as one tarball,
# so the per-file and whole-bundle limits are the same number.
if (any(mf$mb > 2000))
  fail <- c(fail, "a file exceeds the GitHub 2 GB release-asset limit")
if (sum(mf$mb) > 2000)
  fail <- c(fail, "the bundle exceeds 2 GB; it ships as a single release asset")
comp <- mf %>% mutate(component = sub("/.*", "", file)) %>%
  group_by(component) %>% summarise(gb = sum(mb) / 1000, n = n(), .groups = "drop")

if (length(fail)) {
  unlink(bundle, recursive = TRUE)
  stop("certification failed, bundle removed:\n  ", paste(fail, collapse = "\n  "))
}

# manifest

write_csv(mf, file.path(share_dir, "MANIFEST.csv"))
stopifnot(file.copy("data_generation/btmobile25a_share_README.md",
                    file.path(share_dir, "README.md"), overwrite = TRUE))

cat("\ncertified clean\n\n")
print(as.data.frame(comp), row.names = FALSE, digits = 3)
cat(sprintf("\n%d files, %.2f GB total\n", nrow(mf), sum(mf$mb) / 1000))
cat("manifest:", file.path(share_dir, "MANIFEST.csv"), "\n")
