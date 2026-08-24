# Event display metadata, sourced by the figure scripts:
#   facet_labels  `event` (btmobile_keywords.csv) -> clean label
#   event_order   clean labels in chronological order
#   event_colors  clean label -> hex color

facet_labels <- c(
  "#MeToo Movement Emergence" = "#MeToo Movement",
  "2002-2004 SARS Outbreak" = "SARS Outbreak (2002)",
  "2017 Cryptocurrency bubble" = "Cryptocurrency Bubble (2017)",
  "9/11 Terrorist Attacks" = "September 11 Attacks",
  "Arab Spring" = "Arab Spring",
  "Brexit Referendum" = "Brexit Referendum",
  "ChatGPT Public Release" = "ChatGPT Release",
  "COVID-19 Pandemic Begins" = "COVID-19 Pandemic",
  "CRISPR-Cas9 Discovery Application" = "CRISPR-Cas9 Development",
  "Deepwater Horizon Oil Spill" = "Deepwater Horizon",
  "Ebola West Africa Outbreak" = "Ebola Outbreak (2013)",
  "Election of Donald Trump" = "Trump Election (2016)",
  "Fukushima Nuclear Disaster" = "Fukushima Disaster",
  "George Floyd Murder and Racial Justice Movement" = "Death of George Floyd",
  "Global Financial Crisis" = "Financial Crisis (2008)",
  "H1N1 Swine Flu Pandemic" = "H1N1 Pandemic",
  "Hurricane Katrina" = "Hurricane Katrina",
  "iPhone Launch" = "iPhone Launch",
  "Metaverse" = "Metaverse Proclamation",
  "Mpox Global Outbreak" = "Mpox Outbreak (2022)",
  "Occupy Wall Street" = "Occupy Wall Street",
  "US National Security Agency surveillance leaks" = "Snowden Disclosures",
  "US Supreme Court Dobbs Decision" = "Dobbs Decision",
  "Women's March Following Trump Inauguration" = "Women's March (2017)",
  "Zika Virus Epidemic" = "Zika Epidemic (2015)"
)

# Chronological label order, from the keywords file at the repo root
.kw <- read.csv("btmobile_keywords.csv", check.names = FALSE)
.kw <- .kw[order(as.Date(.kw$approximate_date)), ]
event_order <- unname(facet_labels[.kw$event])

# 25 saturated colors
event_palette25 <- c(
  "#E41A1C", "#377EB8", "#4DAF4A", "#984EA3", "#FF7F00",
  "#A65628", "#F781BF", "#E6550D", "#66C2A5", "#FC8D62",
  "#8DA0CB", "#E78AC3", "#A6D854", "#FFD92F", "#D4B9DA",
  "#1B9E77", "#D95F02", "#7570B3", "#E7298A", "#66A61E",
  "#E6AB02", "#BC5B2C", "#D62728", "#2CA02C", "#17BECF"
)
event_colors <- setNames(event_palette25[seq_along(event_order)], event_order)

# Overrides for the two densest events, which render at very low alpha: COVID's
# palette green washed out, and ChatGPT's slot (#17BECF) was a near-identical cyan.
event_colors["COVID-19 Pandemic"] <- "#00BCD4"
event_colors["ChatGPT Release"]   <- "#2E5BFF"

rm(.kw)
