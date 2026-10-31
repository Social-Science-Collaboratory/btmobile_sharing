# Non-event comparison ("Secondary analysis: Comparing non-event research"): the
# primary analysis's logarithmic model refit with the comparison papers added
# and a paper-type main effect + interaction with team size.
#
# Matches the primary spec: percentiles within each event, inverse-frequency
# weights by team size (as in load_papers()), and correlated by-event random
# intercept and slopes on every term. Comparison papers are attached to every
# event with papers in their journal x year cell; cells lacking either paper
# type are dropped.
#
# News and policy use the DOI-bearing papers on both sides. Comparison papers'
# mentions come from the manual Altmetric Explorer export of the
# btmobile25a_control_dois.R batches, built as in the main pipeline
# (news = news + blog mentions; a submitted DOI absent from the export is a
# true zero, as in attach_altmetric()).
#
#   caffeinate -ims Rscript data_generation/btmobile25a_benchmark.R   # ~8 h, 16 GB
#
# Output: exports/btmobile25a_benchmark.Rds (read by AnalysisExport.qmd)

source("setup.R")
data_dir <- Sys.getenv("data_dir")
oa_dir   <- file.path(data_dir, "OpenAlex")
alt_dir  <- file.path(data_dir, "Altmetric", "controls")
venue    <- readRDS(file.path(oa_dir, "btmobile25a_paper_venue.Rds")) %>%
  select(id, keyword, source_id)

ci <- function(m, terms) {
  co <- coef(summary(m))
  tibble(term = terms, est = co[terms, "Estimate"], se = co[terms, "Std. Error"],
         lo = est - 1.96 * se, hi = est + 1.96 * se, p = co[terms, "Pr(>|t|)"])
}
# Fixed effects plus the event-paper slope (la + la:is_event) with its CI from
# the fixed-effect vcov.
fit <- function(d, y) {
  # inverse-frequency weights over the rows entering this fit, as in load_papers()
  d <- d %>% filter(!is.na(.data[[y]])) %>%
    add_count(authors.n, name = "n_at_size") %>%
    mutate(w = (1 / n_at_size) / mean(1 / n_at_size))
  m <- lmer(as.formula(sprintf("%s ~ la * is_event + (1 + la * is_event | keyword)", y)),
            weights = w, data = d, control = lmer_ctrl)
  b <- fixef(m); V <- as.matrix(vcov(m))
  k <- setNames(rep(0, length(b)), names(b)); k[c("la", "la:is_event")] <- 1
  est <- sum(k * b); se <- sqrt(drop(t(k) %*% V %*% k))
  list(coefs = bind_rows(ci(m, c("la", "is_event", "la:is_event")),
                         tibble(term = "la (event papers)", est = est, se = se,
                                lo = est - 1.96 * se, hi = est + 1.96 * se, p = NA_real_)),
       singular = isSingular(m))
}

# Event papers with a venue, keyed to their journal x year cell.
event_cells <- function(df) df %>%
  left_join(venue, by = c("id", "keyword")) %>%
  filter(!is.na(source_id)) %>%
  mutate(cell = paste(sub("https://openalex.org/", "", source_id),
                      publication_year, sep = "_"), is_event = 1L)

# Stack event papers with the comparison papers of their cells, keeping only
# event x cell strata that hold both paper types.
stack <- function(ev, ctrl, cols) {
  bind_rows(ev %>% select(keyword, cell, id, all_of(cols), is_event),
            ev %>% distinct(keyword, cell) %>%
              inner_join(ctrl %>% select(id, cell, all_of(cols)),
                         by = "cell", relationship = "many-to-many") %>%
              mutate(is_event = 0L)) %>%
    group_by(keyword, cell) %>% filter(n_distinct(is_event) == 2) %>% ungroup() %>%
    mutate(la = log(authors.n))
}

# ---- comparison papers ---------------------------------------------------------
# Draws that are themselves event papers, have truncated author lists, or carry
# conference-style titles are dropped, as in make_papers().
all_event_ids <- readRDS(file.path(oa_dir, "btmobile25a_papers.Rds"))$id
ctrl <- list.files(file.path(oa_dir, "btmobile25a_controls"), full.names = TRUE) %>%
  map_dfr(readRDS) %>%
  filter(!is.na(id), !failed, !id %in% all_event_ids, authors.n > 0, !truncated) %>%
  filter(!str_detect(coalesce(title, ""), regex(
    "Transactions of|Transactions on|Conference|Annual meeting|Symposium|Proceedings of|Table of Contents",
    ignore_case = TRUE))) %>%
  distinct(id, cell, .keep_all = TRUE) %>%
  select(id, cell, authors.n, cited_by_count)

# ---- citations -----------------------------------------------------------------
d <- load_papers() %>%
  select(id, keyword, publication_year, authors.n, cited_by_count) %>%
  event_cells() %>%
  stack(ctrl, c("authors.n", "cited_by_count")) %>%
  group_by(keyword) %>% mutate(cit_pct = percent_rank(cited_by_count)) %>% ungroup()

cit   <- fit(d, "cit_pct")
n_cit <- c(event = sum(d$is_event), control = sum(1 - d$is_event))
saveRDS(list(n_cit = n_cit, cit_log = cit),
        file.path(data_dir, "exports", "btmobile25a_benchmark_cit.Rds"))  # checkpoint
rm(d); gc()
print(cit)

# ---- news / policy ---------------------------------------------------------------
submitted <- list.files(file.path(alt_dir, "doi_list"), full.names = TRUE) %>%
  map_dfr(read.csv) %>%
  mutate(DOI = str_remove(doi, "https://doi.org/")) %>%
  filter(DOI != "")
alt <- read_csv(list.files(file.path(alt_dir, "Altmetric_pulls"), pattern = "_results\\.csv$",
                           full.names = TRUE), col_types = cols(.default = "c")) %>%
  transmute(DOI,
            news   = as.numeric(`News mentions`) + as.numeric(`Blog mentions`),
            Policy.mentions = as.numeric(`Policy mentions`)) %>%
  distinct(DOI, .keep_all = TRUE)
ctrl_alt <- submitted %>%
  left_join(alt, by = "DOI") %>%
  mutate(across(c(news, Policy.mentions), ~ coalesce(.x, 0))) %>%
  select(id, news, Policy.mentions)

d <- load_papers() %>%
  filter(!is.na(news)) %>%                      # DOI-bearing, as in the main models
  select(id, keyword, publication_year, authors.n, news, Policy.mentions) %>%
  event_cells() %>%
  stack(inner_join(ctrl, ctrl_alt, by = "id"), c("authors.n", "news", "Policy.mentions")) %>%
  group_by(keyword) %>%
  mutate(news_pct   = percent_rank(news),
         policy_pct = percent_rank(Policy.mentions)) %>%
  ungroup()

news   <- fit(d, "news_pct")
policy <- fit(d, "policy_pct")
n_np   <- c(event = sum(d$is_event), control = sum(1 - d$is_event))

out <- list(
  n_cells       = nrow(readRDS(file.path(oa_dir, "btmobile25a_control_cells.Rds"))),
  n_ctrl_unique = n_distinct(ctrl$id),
  n_cit = n_cit, n_np = n_np,
  cit_log = cit, news_log = news, policy_log = policy
)
saveRDS(out, file.path(data_dir, "exports", "btmobile25a_benchmark.Rds"))
file.remove(file.path(data_dir, "exports", "btmobile25a_benchmark_cit.Rds"))

options(width = 200)
print(out[c("n_cells", "n_ctrl_unique", "n_cit", "n_np")])
for (k in c("cit_log", "news_log", "policy_log")) { cat("\n", k, "\n"); print(out[[k]]) }
