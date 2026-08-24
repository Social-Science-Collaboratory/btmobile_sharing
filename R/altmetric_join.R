# Shared by Phase B of btmobile25a_data_processing.Rmd and the public-release
# build, which swaps in simulated counts. Keeping one copy means the released
# papers.Rds is built the same way as the real one.

# Read the raw export and bridge its DOIs to OpenAlex ids.
read_altmetric <- function(raw_file, doi_dir) {
  altmetric_data <- read.csv(raw_file) %>%
    mutate(news = News.mentions + Blog.mentions,
           gen  = X.mentions + Facebook.mentions)

  ident <- list.files(doi_dir, pattern = "btmobile25a_data_doi",
                      full.names = TRUE) %>%
    lapply(read.csv) %>%
    bind_rows() %>%
    mutate(DOI = str_remove(doi, "https://doi.org/")) %>%
    distinct(DOI, .keep_all = TRUE) %>%
    select(id, DOI)

  altmetric_data %>%
    inner_join(ident, by = "DOI") %>%
    distinct(id, .keep_all = TRUE) %>%
    select(id, news, gen, Policy.mentions)
}

# Every paper with a DOI was queried, so a missing record means zero mentions
# rather than missing data: impute 0 for those, leave DOI-less papers as NA.
# in_altmetric flags whether a paper matched a record at all. Existing mention
# columns are dropped first so re-running replaces them instead of adding a
# suffixed second copy.
attach_altmetric <- function(papers, altmetric_data) {
  papers %>%
    select(-any_of(c("in_altmetric", "news", "gen", "Policy.mentions"))) %>%
    mutate(in_altmetric = id %in% altmetric_data$id) %>%
    left_join(altmetric_data, by = "id") %>%
    mutate(across(c(news, gen, Policy.mentions),
                  ~ if_else(is.na(.x) & !is.na(doi) & doi != "", 0, .x)))
}
