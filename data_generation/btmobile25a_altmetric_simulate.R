# Simulate Altmetric mention counts for the public data release.
#
# Altmetric data is licensed and cannot be redistributed.
# To facilitate computational reproducibility,
# we provide synthetic data made with the synthpop package

source("setup.R")
library(synthpop)
data_dir <- Sys.getenv("data_dir")

# set up directory
out_dir <- file.path(data_dir, "share", "_simulated")
unlink(out_dir, recursive = TRUE)
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

# mention columns
mention_cols <- c("News mentions", "Blog mentions", "Policy mentions",
                  "X mentions", "Facebook mentions")

# altmetric data
alt <- read_csv(file.path(data_dir, "Altmetric", "btmobile25a_altmetric_raw.csv"),
                col_select = all_of(c("DOI", mention_cols)),
                col_types = cols(.default = "c"), progress = FALSE) %>%
  mutate(across(all_of(mention_cols), ~ replace_na(as.numeric(.x), 0))) %>%
  distinct(DOI, .keep_all = TRUE)

# paper data, queryable, and altmetric matched
papers <- readRDS(file.path(data_dir, "OpenAlex", "btmobile25a_papers.Rds"))

queryable <- papers %>%
  filter(!is.na(doi), doi != "") %>%
  transmute(id, keyword, cited_by_count,
            DOI = str_remove(doi, "https://doi.org/")) %>%
  distinct(DOI, .keep_all = TRUE)

matched <- queryable %>% inner_join(alt, by = "DOI")

# match rate 
match_rate <- queryable %>%
  mutate(hit = DOI %in% alt$DOI) %>%
  group_by(keyword) %>%
  summarise(n_doi = n(), rate = mean(hit), .groups = "drop")

# set up synth 
syn_cols <- c("news", "blog", "policy", "x", "facebook")

syn_input <- matched %>%
  select(keyword, cited_by_count, all_of(setNames(mention_cols, syn_cols))) %>%
  mutate(keyword = factor(keyword))

synth <- syn(syn_input,
             method    = c("", "", rep("cart", length(syn_cols))),
             smoothing = "density",
             seed      = 1967, print.flag = FALSE)

synth_rows <- synth$syn %>%
  mutate(across(all_of(syn_cols), ~ pmax(0, round(.x))))

set.seed(1967)

# Redraw which papers appear in Altmetric at all.
sim <- queryable %>%
  left_join(match_rate %>% select(keyword, rate), by = "keyword") %>%
  filter(runif(n()) < rate)

# Attach synthetic rows to the redrawn papers by citation rank within event, so
# the citation-mention association carries over without copying per-DOI linkage.
draws <- sim %>%
  group_by(keyword) %>%
  group_modify(function(d, key) {
    s <- synth_rows %>%
      filter(keyword == key$keyword) %>%
      arrange(cited_by_count)
    i <- ceiling(rank(d$cited_by_count, ties.method = "random") / nrow(d) * nrow(s))
    bind_cols(d, s[i, syn_cols])
  }) %>%
  ungroup()

sim_out <- draws %>%
  select(DOI, all_of(setNames(syn_cols, mention_cols)))

write_csv(sim_out, file.path(out_dir, "btmobile25a_altmetric_raw.csv"))
