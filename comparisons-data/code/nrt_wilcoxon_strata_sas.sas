/* NRT_WILCOXON_STRATA_SAS VERSION 2026-11-23.1 */

/*
  SAS version of nrt_wilcoxon_strata.R: stratified Wilcoxon
  rank-sum (van Elteren) test of y_1 between the two levels of x, with
  strata z.

  Bump the version above (and in %let program_version below) on every edit,
  so the log and the info data set show which revision produced the results.

  The data are simulated in R (PROC R) with the same code and seeds as the R
  script: for digits in 10 and 1, and seed i in 1:100, set.seed(i) is called
  right before sim_skewed_data(200, decimals = digits). The code of
  sim_skewed_data() is copied from code/sim_skewed_data.R.

  The van Elteren test is the "Row Mean Scores Differ" CMH statistic from
  PROC FREQ with modified ridit scores (TABLES z*x*y_1 / CMH2
  SCORES=MODRIDIT). The values are saved exactly as PROC FREQ reports them
  (OUTPUT CMH); they are only relabeled:

    statistic = CMHRMS     (chi-square; R reports the signed Z, so this is
                            Z^2)
    parameter = DF_CMHRMS
    p.value   = P_CMHRMS   (alternative = "two_sided")

  PROC FREQ does not report one-sided p-values for this test, so there is one
  row per simulation (R has three: two_sided, lesser, greater).

  Output (written to comparisons-data/results via vsub)
  ------
  nrt_wilcoxon_strata_sas       wilcoxon_strata_r columns
                                (plus language = "sas"),
                                plus parameter
  nrt_wilcoxon_strata_info_sas  one row: program, SAS, and R
                                versions and settings
*/

%let program_version = 2026-11-23.1;
%put NOTE: nrt_wilcoxon_strata_sas.sas version &program_version;

/* Close all ODS destinations so batch runs do not write an HTML results file */
ods _all_ close;

/* Allow R-style variable names such as p.value in the saved results */
options validvarname=any;

/* res aliases WORK; vsub downloads res.* into comparisons-data/results
   before the session ends */
libname res "%sysfunc(pathname(work))";

%let num_sim = 100;
%let sample_size = 200;

/* ---------------------------------------------------------------------------
   Simulate the data in R
--------------------------------------------------------------------------- */

proc r;
submit;
sim_skewed_data <-
  function(size = 100,
           x_shift = 3,
           z_shift = c(1, -1),
           seed = sample.int(10^5, 1),
           decimals = 10) {
    require(dplyr)
    res <- data.frame(x = rep_len(LETTERS[1:2], size), z = rep_len(letters[1:3], size))
    res$x <- factor(res$x)
    res$z <- factor(res$z)

    rate_x <- if_else(res$x == "A", 3, 3 + x_shift)
    rate_z <- case_when(res$z == "a" ~ 3 + z_shift[1],
                        res$z == "b" ~ 3 + z_shift[2],
                        TRUE ~ 3)
    res$y_1 <- round(rexp(size, rate_x), digits = decimals)
    res$y_2 <- round(rexp(size, rate_z), digits = decimals)
    res$y_3 <- round(rexp(size, rate_x + rate_z - 3), digits = decimals)

    res
  }

num_sim <- 100
sims <- NULL
for (digits in c(10, 1)) {
  for (i in 1:num_sim) {
    set.seed(i)
    dat <- sim_skewed_data(200, decimals = digits)
    dat$x <- as.character(dat$x)
    dat$z <- as.character(dat$z)
    dat$seed <- i
    dat$digits <- digits
    dat$row <- seq_len(nrow(dat))
    sims <- rbind(sims, dat)
  }
}

r_info <- data.frame(
  r_version = R.version.string,
  r_platform = R.version$platform,
  r_rng_kind = paste(RNGkind(), collapse = " "),
  dplyr_version = as.character(packageVersion("dplyr")),
  sim_skewed_data_code = paste(deparse(sim_skewed_data), collapse = "\n")
)

df2sd(sims, "work.sims")
df2sd(r_info, "work.r_info")
endsubmit;
run;

/* R's loops run digits = 10 first, then digits = 1 */
proc sort data=sims;
  by descending digits seed row;
run;

proc sql noprint;
  select count(*) into :n_rows_sims trimmed from sims;
quit;

%put NOTE: &n_rows_sims rows received from R (expected 40000);

/* ---------------------------------------------------------------------------
   Group means of y_1 (mean_x_A, mean_x_B)
--------------------------------------------------------------------------- */

proc means data=sims noprint nway;
  by descending digits seed;
  class x;
  var y_1;
  output out=means_long mean=mean_y;
run;

proc transpose data=means_long out=means(drop=_name_) prefix=mean_x_;
  by descending digits seed;
  id x;
  var mean_y;
run;

/* ---------------------------------------------------------------------------
   Van Elteren test
--------------------------------------------------------------------------- */

proc freq data=sims noprint;
  by descending digits seed;
  tables z*x*y_1 / cmh2 scores=modridit;
  output out=ve cmhrms;
run;

data results;
  length method $50 alternative $9;
  merge ve means;
  by descending digits seed;
  method = "stratified Wilcoxon rank-sum (van Elteren)";
  alternative = "two_sided";
  statistic = cmhrms;
  parameter = df_cmhrms;
  p_value = p_cmhrms;
  keep statistic parameter p_value method alternative seed mean_x_A mean_x_B
       digits;
run;

/* Column order of the R results (parameter placed as in the R Kruskal-Wallis
   results) */
proc sql;
  create table res.nrt_wilcoxon_strata_sas as
  select statistic, parameter, p_value as 'p.value'n, method, alternative,
         seed, mean_x_A, mean_x_B, digits, "sas" as language
  from results;
quit;

/* ---------------------------------------------------------------------------
   Program, SAS, and R information
--------------------------------------------------------------------------- */

data sas_info;
  length program $64 program_version $32 sysvlong $64 sysver $16
         sysscp $32 sysscpl $64 syshostinfolong $256 encoding $32
         decimalconv $32 procedures $256 digits_values $16;
  program         = "nrt_wilcoxon_strata_sas.sas";
  program_version = "&program_version";
  sysvlong        = symget('sysvlong');
  sysver          = symget('sysver');
  sysscp          = symget('sysscp');
  sysscpl         = symget('sysscpl');
  syshostinfolong = symget('syshostinfolong');
  encoding        = symget('sysencoding');
  decimalconv     = getoption('decimalconv');
  procedures      = "PROC FREQ TABLES z*x*y_1 / CMH2 SCORES=MODRIDIT, " ||
                    "OUTPUT CMH (Row Mean Scores Differ); " ||
                    "PROC MEANS for group means";
  num_sim         = &num_sim;
  sample_size     = &sample_size;
  digits_values   = "10 1";
  n_rows_sims     = &n_rows_sims;
  run_datetime    = datetime();
  format run_datetime datetime20.;
run;

data res.nrt_wilcoxon_strata_info_sas;
  merge sas_info r_info;
run;
