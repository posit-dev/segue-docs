# Survival estimates at fixed times from a survfit() fit, in a tibble with
# the column names of broom::tidy().
#
# Arguments:
#   x     : a survfit object, such as the `results` element of a
#           segue::censored_survival_table() object.
#   times : numeric vector of time points.
#
# Value: a tibble with one row per time point. The meaning of some columns
# differs from broom::tidy() on the same fit:
#   time      : the requested time point.
#   n.event,
#   n.censor  : counts since the previous time point (summary.survfit()),
#               not counts at the time.
#   std.error : standard error of S(t), the same scale as the SAS
#               SDF_STDERR. broom::tidy() reports a different scale.
#   cumhaz,
#   std.chaz  : cumulative hazard and its standard error (Nelson-Aalen for
#               Kaplan-Meier fits with the survfit() default ctype = 1).
# `extend = TRUE` keeps the time points after the last observed time.

tidy_survfit_times <- function(x, times) {
  res <- summary(x, times = times, extend = TRUE)
  tibble::tibble(
    time = res$time,
    n.risk = res$n.risk,
    n.event = res$n.event,
    n.censor = res$n.censor,
    estimate = res$surv,
    std.error = res$std.err,
    conf.high = res$upper,
    conf.low = res$lower,
    cumhaz = res$cumhaz,
    std.chaz = res$std.chaz
  )
}
