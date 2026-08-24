# Model specification shared by AnalysisExport.qmd and writing/btmobile25a_SI.qmd.

# lme4's default optimizer converges to a bad solution for the policy random-slope
# model (logLik ~30 worse than bobyqa, random-intercept SD off by 6x). bobyqa fixes
# it and reproduces the default elsewhere, so every fit uses it.
lmer_ctrl <- lmerControl(optimizer = "bobyqa", optCtrl = list(maxfun = 5e5))

form_rhs <- c(linear    = "authors.n",
              quadratic = "authors.n + I(authors.n^2)",
              log       = "log(authors.n)")

.btm_form_tag <- c(linear = "linear", quadratic = "quad", log = "log")

# Team size at which a fitted form turns over, on the raw author scale.
form_extremum <- function(form, b) switch(form,
  quadratic = unname(-b[["authors.n"]] / (2 * b[["I(authors.n^2)"]])),
  NA_real_)

# TRUE when the form opens downward, i.e. the extremum is a maximum.
form_concave <- function(form, b) switch(form,
  quadratic = b[["I(authors.n^2)"]] < 0,
  NA)

# `env` defaults to the caller's frame: lmer() evaluates `weights` in the formula's
# environment, so a formula built here would look for `data$w` in this file's scope.
event_fml <- function(per, rhs, env = parent.frame())
  as.formula(paste(per, "~", rhs, "+ (1 | keyword)"), env = env)

rmse <- function(m) sqrt(mean(residuals(m)^2))
