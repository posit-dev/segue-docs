/* CST_SURVIVAL_SAS VERSION 2026-11-23.3 */

/*
  SAS version of cst_survival_r.R: nonparametric survival curves for right-,
  left-, and interval-censored data.

  Bump the version above (and in %let program_version below) on every edit,
  so the log and the info data set show which revision produced the results.

  The data are simulated in R (PROC R) with the same code and seeds as the R
  script: for decimals in 6 and 1, seed i in 1:100, and type in "right",
  "left", "interval", set.seed(i) is called right before
  sim_survial_types(i, n = 200, type = type, decimals = decimals). The
  decimals = 1 runs use the same seeds, so they are the same random draws
  rounded to one decimal place, with many more ties. The code of
  sim_survial_types() and its helpers is copied from
  code/sim_survial_types.R. (The function sets the seed itself with
  withr::with_seed(), so the set.seed() call does not change the data.)

  The procedures are run with the SAS defaults (no options that change the
  estimates or confidence limits):

    right     PROC LIFETEST (Kaplan-Meier, default CONFTYPE=LOGLOG)
    left,     PROC ICLIFETEST (default METHOD=EMICM). ICLIFETEST needs
    interval  (lower, upper) pairs instead of the Surv() event codes:
                left:     event 0 (left censored)    lower = .,    upper = time
                          event 1 (exact)            lower = upper = time
                interval: event 0 (right censored)   lower = time, upper = .
                          event 1 (exact)            lower = upper = time
                          event 2 (left censored)    lower = .,    upper = time
                          event 3 (interval)         lower = time, upper = time2

  The values are saved as the procedures report them; no columns are
  recomputed. Note for the comparison: the KM std.error from
  broom::tidy(survfit) is the standard error of the cumulative hazard
  (log scale), while SAS StdErr is the Greenwood standard error of the
  survival probability. R's KM rows are one per distinct time; SAS's
  ProductLimitEstimates rows are one per observation.

  Output (written to &resdir)
  ------
  cst_survival_data_sas       the simulated data as received from R
                              (decimals, seed, type, row, time, time2,
                              event), to check that
                              R and SAS used the same data
  cst_survival_right_ple_sas  ODS ProductLimitEstimates from PROC LIFETEST
                              (Time, Survival, Failure, StdErr, Failed,
                              Left, ...)
  cst_survival_right_os_sas   OUTSURV= data from PROC LIFETEST (SURVIVAL,
                              SDF_LCL, SDF_UCL, ...)
  cst_survival_turnbull_sas   OUTSURV= data from PROC ICLIFETEST for the left
                              and interval types, stacked
  cst_survival_info_sas       one row: program, SAS, and R versions and
                              settings

  Every result data set also has seed, type, decimals, and
  language = "sas".
*/

%let program_version = 2026-11-23.3;
%put NOTE: cst_survival_sas.sas version &program_version;

/* Close all ODS destinations so batch runs do not write an HTML results file */
ods _all_ close;

/* Allow R-style variable names such as p.value in the saved results */
options validvarname=any;

%let resdir = /home/topepo/r-to-sas-comparisons/results;

libname res "&resdir";

%let num_sim = 100;
%let sample_size = 200;
%let decimals_values = 6 1;

/* ---------------------------------------------------------------------------
   Simulate the data in R
--------------------------------------------------------------------------- */

proc r;
submit;
sim_survial_types <- function(
  seed,
  n,
  type = c("right", "left", "interval", "interval2"),
  cens_rate = 0.2,
  shape = 1.5,
  scale = 10,
  visit_gap = NULL,
  keep_true = FALSE,
  decimals = 10
) {
  type <- match.arg(type)
  check_scalar_num(seed, "seed")
  check_scalar_num(n, "n")
  if (n < 1 || n != round(n)) {
    stop("`n` must be a positive integer.", call. = FALSE)
  }
  check_scalar_num(cens_rate, "cens_rate")
  if (cens_rate < 0 || cens_rate >= 1) {
    stop("`cens_rate` must be in [0, 1).", call. = FALSE)
  }
  check_scalar_num(shape, "shape", positive = TRUE)
  check_scalar_num(scale, "scale", positive = TRUE)
  if (is.null(visit_gap)) {
    visit_gap <- scale / 5
  }
  check_scalar_num(visit_gap, "visit_gap", positive = TRUE)
  check_scalar_num(decimals, "decimals")
  if (decimals != round(decimals)) {
    stop("`decimals` must be a whole number.", call. = FALSE)
  }

  res <- withr::with_seed(seed, {
    true_time <- stats::rweibull(n, shape = shape, scale = scale)
    obs <- switch(
      type,
      right = sim_right(true_time, cens_rate, shape, scale),
      left = sim_left(true_time, cens_rate, shape, scale),
      interval = sim_interval(true_time, cens_rate, shape, scale, visit_gap),
      interval2 = sim_interval(true_time, cens_rate, shape, scale, visit_gap)
    )
    if (type == "interval2") {
      obs <- to_interval2(obs)
    }
    obs$true_time <- true_time
    obs
  })

  out <- tibble::tibble(
    time = round(res$time, decimals),
    time2 = round(res$time2, decimals),
    event = as.integer(res$event),
    type = type
  )
  if (keep_true) {
    out$true_time <- round(res$true_time, decimals)
  }
  out
}

sim_right <- function(true_time, cens_rate, shape, scale) {
  n <- length(true_time)
  cens_time <- draw_dropout(n, cens_rate, shape, scale)
  list(
    time = pmin(true_time, cens_time),
    time2 = rep(NA_real_, n),
    event = true_time <= cens_time
  )
}

sim_left <- function(true_time, cens_rate, shape, scale) {
  n <- length(true_time)
  if (cens_rate == 0) {
    return(list(time = true_time, time2 = rep(NA_real_, n), event = rep(1L, n)))
  }
  rate <- calibrate_rate(cens_rate, shape, scale)
  detect_time <- stats::rexp(n, rate = rate)
  is_cens <- true_time < detect_time
  time <- true_time
  time[is_cens] <- detect_time[is_cens]
  list(time = time, time2 = rep(NA_real_, n), event = !is_cens)
}

sim_interval <- function(true_time, cens_rate, shape, scale, visit_gap) {
  n <- length(true_time)
  drop_time <- draw_dropout(n, cens_rate, shape, scale)

  lower <- visit_gap * (ceiling(true_time / visit_gap) - 1)
  upper <- pmin(lower + visit_gap, drop_time)

  time <- lower
  time2 <- upper
  event <- rep(3L, n)

  is_left <- lower == 0
  time[is_left] <- upper[is_left]
  time2[is_left] <- NA_real_
  event[is_left] <- 2L

  is_right <- true_time > drop_time
  time[is_right] <- drop_time[is_right]
  time2[is_right] <- NA_real_
  event[is_right] <- 0L

  list(time = time, time2 = time2, event = event)
}

to_interval2 <- function(obs) {
  lower <- obs$time
  upper <- obs$time2

  is_exact <- obs$event == 1L
  upper[is_exact] <- obs$time[is_exact]

  is_right <- obs$event == 0L
  upper[is_right] <- NA_real_

  is_left <- obs$event == 2L
  lower[is_left] <- NA_real_
  upper[is_left] <- obs$time[is_left]

  obs$time <- lower
  obs$time2 <- upper
  obs
}

draw_dropout <- function(n, cens_rate, shape, scale) {
  if (cens_rate == 0) {
    return(rep(Inf, n))
  }
  rate <- calibrate_rate(1 - cens_rate, shape, scale)
  stats::rexp(n, rate = rate)
}

weibull_laplace <- function(s, shape, scale) {
  integrand <- function(t) {
    exp(-s * t) * stats::dweibull(t, shape = shape, scale = scale)
  }
  stats::integrate(integrand, lower = 0, upper = Inf)$value
}

calibrate_rate <- function(target, shape, scale) {
  obj <- function(log_s) {
    weibull_laplace(exp(log_s), shape, scale) - target
  }
  root <- stats::uniroot(
    obj,
    interval = log(c(1e-3, 1e3) / scale),
    extendInt = "downX",
    tol = 1e-10
  )
  exp(root$root)
}

check_scalar_num <- function(x, name, positive = FALSE) {
  ok <- is.numeric(x) && length(x) == 1 && is.finite(x)
  if (!ok) {
    stop("`", name, "` must be a single finite number.", call. = FALSE)
  }
  if (positive && x <= 0) {
    stop("`", name, "` must be positive.", call. = FALSE)
  }
  invisible(x)
}

num_sim <- 100
sims <- NULL
for (digits in c(6, 1)) {
  for (i in 1:num_sim) {
    for (cens_type in c("right", "left", "interval")) {
      set.seed(i)
      dat <- sim_survial_types(i, n = 200, type = cens_type, decimals = digits)
      dat <- as.data.frame(dat)
      dat$seed <- i
      dat$decimals <- digits
      dat$row <- seq_len(nrow(dat))
      sims <- rbind(sims, dat)
    }
  }
}

sim_code <- c(
  "sim_survial_types", "sim_right", "sim_left", "sim_interval",
  "to_interval2", "draw_dropout", "weibull_laplace", "calibrate_rate",
  "check_scalar_num"
)
sim_code <- vapply(
  sim_code,
  function(fn) paste(fn, "<-", paste(deparse(get(fn)), collapse = "\n")),
  character(1)
)

r_info <- data.frame(
  r_version = R.version.string,
  r_platform = R.version$platform,
  r_rng_kind = paste(RNGkind(), collapse = " "),
  withr_version = as.character(packageVersion("withr")),
  tibble_version = as.character(packageVersion("tibble")),
  sim_survial_types_code = paste(sim_code, collapse = "\n\n")
)

df2sd(sims, "work.sims")
df2sd(r_info, "work.r_info")
endsubmit;
run;

proc sql noprint;
  select count(*) into :n_rows_sims trimmed from sims;
quit;

%put NOTE: &n_rows_sims rows received from R (expected 120000);

/* Keep the simulated data so the comparison can check that R and SAS used
   the same values */
proc sort data=sims out=res.cst_survival_data_sas;
  by descending decimals type seed row;
run;

/* ---------------------------------------------------------------------------
   Right censoring: Kaplan-Meier with PROC LIFETEST
--------------------------------------------------------------------------- */

data right;
  set sims;
  where type = "right";
run;

/* R's loops run decimals = 6 first, then decimals = 1 */
proc sort data=right;
  by descending decimals seed row;
run;

ods output ProductLimitEstimates=right_ple;

proc lifetest data=right plots=none outsurv=right_os;
  by descending decimals seed;
  time time*event(0);
run;

data res.cst_survival_right_ple_sas;
  length type $8 language $3;
  set right_ple;
  type = "right";
  language = "sas";
run;

data res.cst_survival_right_os_sas;
  length type $8 language $3;
  set right_os;
  type = "right";
  language = "sas";
run;

/* ---------------------------------------------------------------------------
   Left and interval censoring: PROC ICLIFETEST
--------------------------------------------------------------------------- */

data ic;
  set sims;
  where type in ("left", "interval");
  /* For type = "left", Surv() codes 0 = left censored, 1 = event */
  if type = "left" and event = 0 then do;
    lower = .;
    upper = time;
  end;
  else if event = 1 then do;
    lower = time;
    upper = time;
  end;
  else if event = 0 then do;
    lower = time;
    upper = .;
  end;
  else if event = 2 then do;
    lower = .;
    upper = time;
  end;
  else if event = 3 then do;
    lower = time;
    upper = time2;
  end;
run;

/* R runs right, then left, then interval; BY groups are sorted, so
   "interval" comes before "left" here. The comparison joins on decimals,
   type, and seed. */
proc sort data=ic;
  by descending decimals type seed row;
run;

proc iclifetest data=ic plots=none outsurv=ic_os;
  by descending decimals type seed;
  time (lower, upper);
run;

data res.cst_survival_turnbull_sas;
  length language $3;
  set ic_os;
  language = "sas";
run;

/* ---------------------------------------------------------------------------
   Program, SAS, and R information
--------------------------------------------------------------------------- */

data sas_info;
  length program $64 program_version $32 sysvlong $64 sysver $16
         sysscp $32 sysscpl $64 syshostinfolong $256 encoding $32
         decimalconv $32 procedures $256 types $32
         decimals_values $16;
  program         = "cst_survival_sas.sas";
  program_version = "&program_version";
  sysvlong        = symget('sysvlong');
  sysver          = symget('sysver');
  sysscp          = symget('sysscp');
  sysscpl         = symget('sysscpl');
  syshostinfolong = symget('syshostinfolong');
  encoding        = symget('sysencoding');
  decimalconv     = getoption('decimalconv');
  procedures      = "PROC LIFETEST, SAS defaults (right); " ||
                    "PROC ICLIFETEST, SAS defaults (left, interval)";
  num_sim         = &num_sim;
  sample_size     = &sample_size;
  decimals_values = "&decimals_values";
  types           = "right left interval";
  n_rows_sims     = &n_rows_sims;
  run_datetime    = datetime();
  format run_datetime datetime20.;
run;

data res.cst_survival_info_sas;
  merge sas_info r_info;
run;
