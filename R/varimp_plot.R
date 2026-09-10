# Variable-importance figure for the "size in context" analysis: main-text Figure 3.
# Input is a per-model importance table from
# data_generation/btmobile25a_ml_autogluon.py.

varimp_panels <- c(speed.per = "Response Speed", citation.per = "Scholarly Mentions",
                   news.per  = "News Mentions",  policy.per   = "Policy Mentions")

# Predictor display names in y-axis order (top to bottom).
varimp_labels <- function() {
  setNames(
    c("# co-authors", "# institutions", "# countries", "# references", "discipline",
      "h-index", "institution type",
      "government effectiveness", "voice and accountability", "political stability",
      "regulatory quality", "rule of law", "control of corruption"),
    c("authors.n", "unique_institutions", "unique_country_codes", "n_references",
      "domain", "corr_au_h_index", "corr_au_inst_type",
      "wgi_ge", "wgi_va", "wgi_pv", "wgi_rq", "wgi_rl", "wgi_cc"))
}

# Scale each base model's importances to its own maximum, so models fit on different
# error scales are comparable. Permutation importance can come back negative, so
# clamp to 0 first.
#
# A model whose importances are *all* non-positive has nothing to scale against: the
# divisor is 0 and every value becomes 0/0 = NaN, which then propagates through the
# mean in varimp_summary() and wipes out every predictor for that outcome. Drop those
# models -- a model with no positive importance anywhere contributes nothing to a
# [0, 1] relative-importance summary. Weak-signal outcomes (news, policy) fitted with
# neural nets do produce them.
varimp_scaled <- function(pm) {
  pred_labs <- varimp_labels()
  stopifnot(all(pm$predictor %in% names(pred_labs)))
  pm %>%
    group_by(outcome, model) %>%
    filter(max(pmax(importance, 0)) > 0) %>%
    mutate(scaled = pmax(importance, 0) / max(pmax(importance, 0))) %>%
    ungroup() %>%
    mutate(outcome   = factor(outcome, levels = names(varimp_panels)),
           predictor = factor(pred_labs[predictor], levels = rev(unname(pred_labs))))
}

# Mean across base models, with a normal-approximation 95% CI clipped to [0, 1].
varimp_summary <- function(scaled) {
  scaled %>%
    group_by(outcome, predictor) %>%
    summarise(mean_imp = mean(scaled),
              se = sd(scaled) / sqrt(n()),
              lb = pmax(mean_imp - 1.96 * se, 0),
              ub = pmin(mean_imp + 1.96 * se, 1), .groups = "drop")
}

# Okabe-Ito, skipping yellow (illegible on white) and black/grey (reserved for the
# summary diamond and CI bar). That leaves six hues for real classes; anything past
# them collapses into "Other" rather than cycling hues. With the current run that cut
# is a natural one -- the six kept classes are the HPO-searched families (4-8 configs
# each) and "Other" holds the single-config variants (LightGBMXT, LightGBMLarge,
# ExtraTreesMSE, RandomForestMSE).
#
# "Other" needs a seventh hue and Okabe-Ito has none left, so it gets a maroon from
# outside the set. Checked with farver::compare_colour(): its worst CIE2000 distance
# to the six is 20.7 under normal vision and 23.8/24.4 under simulated protanopia/
# deuteranopia, so it never becomes the palette's limiting pair (that stays
# #0072B2 vs #56B4E9 at 12.5 under deuteranopia). Violet and dark purple look better
# in normal vision but collapse to ~7.5 under deuteranopia -- do not substitute them.
varimp_model_pal <- c("#E69F00", "#0072B2", "#009E73",
                      "#CC79A7", "#D55E00", "#56B4E9", "#8B1A1A")
# The last entry is reserved for the "Other" bucket, so only the first n-1 entries
# name a real model class. Without this the "Other" level indexes past the palette,
# gets an NA colour, and its points are silently dropped from the panels.
varimp_other_col <- varimp_model_pal[length(varimp_model_pal)]

# Charcoal, shared by the mean diamond and the 95% CI bar -- they are one summary
# mark, so they take the same colour and alpha and the diamond carries no outline.
varimp_summ_col <- "grey25"

# Model-class levels for the colour scale: the most common classes, with the rest
# collapsed into "Other".
varimp_model_classes <- function(pm, max_classes = length(varimp_model_pal) - 1L) {
  cls <- sub("_.*$", "", varimp_scaled(pm)$model)
  by_freq <- names(sort(table(cls), decreasing = TRUE))
  keep    <- sort(head(by_freq, max_classes))
  c(keep, if (length(setdiff(by_freq, keep))) "Other")
}

# One row of four outcome panels: diamond = mean across base models, bar = 95% CI,
# points = individual base models coloured by *model class* -- the AutoGluon model
# name's prefix before the first underscore (`LightGBM_r121_BAG_L1` -> `LightGBM`) --
# so the reader can see whether any one learner family drives a predictor's spread.
# The mean diamond and 95% CI bar pool across all base models, so they are drawn as
# one neutral charcoal mark and carry no legend entry.
#
# Mark sizes are relative to the 12 pt default (k = base_size / 12) so a larger
# base_size keeps the same proportions. `mark_scale` shrinks the marks alone, without
# touching text or margins: the figure is now drawn at its final print width, so the
# points, bars and diamonds need to come down to the size they used to be reduced to.
# The jitter carries an explicit seed: it is
# drawn afresh on every render, so without one the PNG and PDF of the same figure get
# different point positions.
#
# `classes` fixes the colour scale's levels; NULL derives them from `pm` alone. Set
# `legend = FALSE` when several panels are combined under one shared legend.
varimp_plot_by_model <- function(pm, base_size = 12, mark_scale = 1,
                                 classes = NULL, legend = TRUE,
                                 legend_nrow = 1) {
  scaled <- varimp_scaled(pm) %>%
    mutate(model_class = sub("_.*$", "", model))

  if (is.null(classes)) classes <- varimp_model_classes(pm)
  # Any class outside `classes` has to land somewhere. Without an "Other" level it
  # would become NA and its points would be silently dropped from the panels.
  if (length(setdiff(scaled$model_class, classes)) && !"Other" %in% classes)
    classes <- c(classes, "Other")

  scaled <- scaled %>%
    mutate(model_class = factor(ifelse(model_class %in% classes, model_class, "Other"),
                                levels = classes))

  summ <- varimp_summary(scaled)
  pal  <- setNames(varimp_model_pal[seq_along(classes)], classes)
  if ("Other" %in% classes) pal[["Other"]] <- varimp_other_col
  k    <- base_size / 12          # text and margins
  m    <- k * mark_scale          # plotted marks

  ggplot(mapping = aes(y = predictor)) +
    # shape 16 (solid circle, no border) rather than ggplot's default 19: at
    # alpha 0.30 shape 19's same-colour border doubles up over the fill edge and
    # the dots render as rings.
    geom_point(data = scaled, aes(x = scaled, color = model_class), shape = 16,
               position = position_jitter(height = 0.2, width = 0, seed = 1967),
               size = 1.6 * m, alpha = 0.30) +
    # Diamond and CI bar are one summary mark, so they share a colour and alpha, and
    # the diamond has no outline: stroke = 0 with colour matching the fill. (Do not
    # use colour = NA to drop the outline -- ggplot reads NA as a missing value and
    # silently removes every summary row, taking all the diamonds with it.)
    geom_errorbar(data = summ, aes(xmin = lb, xmax = ub),
                  orientation = "y", width = 0, linewidth = 1.1 * m,
                  color = varimp_summ_col, alpha = 1) +
    geom_point(data = summ, aes(x = mean_imp),
               shape = 23, size = 2.9 * m, stroke = 0,
               color = varimp_summ_col, fill = varimp_summ_col, alpha = 1) +
    scale_x_continuous(limits = c(0, 1), breaks = c(0, 0.5, 1)) +
    scale_color_manual(values = pal, name = NULL, drop = FALSE,
                       guide = if (legend)
                         guide_legend(nrow = legend_nrow,
                                      override.aes = list(alpha = 1, size = 3 * m))
                       else "none") +
    # Wrapped strips: at the 7 in print width each panel is ~1 in across, too narrow
    # for "Scholarly Mentions" on one line at a legible size.
    facet_wrap(~outcome, ncol = 4,
               labeller = as_labeller(varimp_panels,
                                      default = label_wrap_gen(width = 10))) +
    labs(x = "Estimated Variable Importance", y = "Predictor") +
    theme_classic(base_size = base_size,
                  base_line_size = base_size / 22 * mark_scale,
                  base_rect_size = base_size / 22 * mark_scale) +
    theme(strip.background = element_blank(),
          strip.text      = element_text(face = "bold", size = base_size + 1,
                                         margin = margin(b = 6 * k, t = 0)),
          panel.spacing   = unit(1.4, "lines"),
          legend.position = "bottom",
          legend.box.margin = margin(t = 2 * k),
          legend.key.spacing.x = unit(0.8, "lines"),
          plot.margin     = margin(8, 14, 8, 10) * k)
}
