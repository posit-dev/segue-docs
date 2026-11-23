/* ROUNDING_SAS VERSION 2026-11-23.1 */

/*
  Rounding behaviour in SAS, for comparison with R.

  Bump the version above (and in %let program_version below) on every edit,
  so the log and rounding_session_sas show which revision produced the
  results.

  What is tested
  --------------
  1. Functions, evaluated in a DATA step:
       ROUND(x, unit), ROUNDE(x, unit), ROUNDZ(x, unit)
       ROUND(x), ROUNDE(x), ROUNDZ(x)          (one-argument forms)
       INT, INTZ, FLOOR, FLOORZ, CEIL, CEILZ, FUZZ
       TRUNC(x, length)                        (storage-length truncation)
  2. Formats, through PUTN(): w.d, BESTw., BESTDw., Ew., COMMA, DOLLAR,
     PERCENT, Z, NUMX, D, PVALUE, plus narrow widths that overflow.
  3. Decimal-to-binary conversion of the inputs themselves, both as
     compiled numeric literals and as text read with INPUT(, 32.).
  4. Formats and conversions are run under every DECIMALCONV= setting the
     session supports (COMPATIBLE and STDIEEE), because that option changes
     how SAS converts between binary and decimal.

  Test values
  -----------
  Note: SAS will not compile subnormal numeric literals (1e-310 and
  4.9e-324 give "ERROR 77-185: Invalid number conversion"), so those two
  values are made with INPUT() instead.

  special    : hand-picked edge cases (halfway values, binary-inexact
               decimals, signed zero, subnormals, values near 2^52 and 2^53,
               the largest double, IEEE Inf/NaN bit patterns, special
               missing values, ...)
  grid_1dp   : every 1-decimal value in [-100, 100]
  grid_3dp   : every 3-decimal value in [-3, 3]
  grid_4dp   : every 4-decimal value in [0, 1]
  probe_half : halfway points (e.g. 2.675 with unit 0.01) and values that
               are k ulps, or a tiny absolute / relative distance, away
               from them; this locates the fuzz threshold of ROUND & co.
  probe_int  : the same probes around integers, for INT/FLOOR/CEIL/FUZZ

  Output (all written to comparisons-data/results via vsub)
  ------
  rounding_cases_sas    one row per test value (x, plus its exact bits)
  rounding_args_sas     one row per second argument (rounding unit or
                        TRUNC length)
  rounding_funs_sas     one row per (case, function, argument)
  rounding_formats_sas  one row per (case, DECIMALCONV setting, format);
                        skipped = 1 marks IEEE Inf/NaN under STDIEEE,
                        where PUTN() crashes SAS
  rounding_parse_sas    one row per (expression, DECIMALCONV setting,
                        method): how the decimal text became a double
  rounding_session_sas  SAS version, platform, and option settings

  Every numeric value is also stored as text with the HEX16. format, which
  writes the 64-bit IEEE 754 pattern (big-endian, e.g. 1 -> 3FF0000000000000).
  The doubles in a .sas7bdat file are already stored bit-for-bit, so the hex
  columns are an independent check. They show signed zero and +/-Inf bits.
  For missing values HEX16. writes the missing symbol ('.', 'A', '_'), not
  the bits, and the IEEE NaN bit pattern comes out blank; haven reads the
  special missing values as tagged NAs.
*/

%let program_version = 2026-11-23.1;
%put NOTE: rounding_sas.sas version &program_version;

/* Close all ODS destinations so batch runs do not write an HTML results file */
ods _all_ close;

/* Set to NO if the files will not read in R (haven/ReadStat reads YES/CHAR). */
%let compress = yes;

/* res aliases WORK; vsub downloads res.* into comparisons-data/results
   before the session ends */
libname res "%sysfunc(pathname(work))";

/* ---------------------------------------------------------------------------
   DECIMALCONV= settings to run
--------------------------------------------------------------------------- */

%let dc_orig = %sysfunc(getoption(decimalconv));

%global dc_list dc_main;

%macro dc_settings;
  %if %length(&dc_orig) = 0 %then %do;
    %let dc_list = UNSUPPORTED;
    %let dc_main = UNSUPPORTED;
  %end;
  %else %do;
    %let dc_list = COMPATIBLE STDIEEE;
    %let dc_main = %upcase(&dc_orig);
  %end;
%mend dc_settings;

%dc_settings;

%macro set_dc(setting);
  %if &setting ne UNSUPPORTED %then %do;
    options decimalconv=&setting;
  %end;
%mend set_dc;

%put NOTE: DECIMALCONV settings to run: &dc_list (session default: &dc_main);

/* ---------------------------------------------------------------------------
   Test values: hand-picked edge cases

   Each EXPR is SAS code; it is compiled as a literal later on, so that the
   value is what a SAS user typing it would get.
--------------------------------------------------------------------------- */

data spec_special;
  length case_set $12 case_label $60 expr $200 probe_unit_expr $40;
  infile datalines dlm='|' truncover;
  /* $CHARw. keeps a lone '.' as text (plain $ reads it as blank) */
  input case_label :$char60. expr :$char200.;
  case_set = 'special';
datalines;
zero|0
negative zero (bits)|input('8000000000000000', hex16.)
negative zero (arithmetic)|-1 * 0
one|1
minus one|-1
0.1|0.1
0.2|0.2
0.3|0.3
0.7|0.7
0.1 + 0.2|0.1 + 0.2
0.30000000000000004|0.30000000000000004
1/3|1/3
2/3|2/3
-1/3|-1/3
1/7|1/7
pi|constant('pi')
e|constant('e')
halfway 2 dp, binary below|2.675
halfway 2 dp, binary above|1.015
halfway 2 dp|8.345
halfway 2 dp|5.015
halfway 2 dp|10.005
halfway 2 dp|100.005
halfway 2 dp|1000.005
halfway 2 dp|12345.675
halfway 2 dp|123456.785
halfway 2 dp|1234567.895
halfway 2 dp|99.995
halfway 2 dp|-99.995
halfway 2 dp|9.995
halfway 3 dp|0.9995
halfway 4 dp|0.99995
halfway 0 dp|99.5
halfway 0 dp|999.5
just below 1.005|1.0049999999999999
just above 1.005|1.00500000000001
just below 2.675|2.67499999999999
just above 2.675|2.6750000000001
four dp|1234.5678
three dp|123.456
three dp negative|-123.456
largest double below 0.5|0.49999999999999994
largest double below 0.5, negative|-0.49999999999999994
smallest double above 0.5|0.5000000000000001
largest double below 1.5|1.4999999999999998
smallest double above 2.5|2.5000000000000004
small halfway|0.0000005
small halfway|0.00000015
small halfway|0.00000000015
small|1.5e-10
small|5e-11
small|1e-12
small|5e-13
small|1e-15
small|5e-16
small|1e-16
1e15|1e15
1e15 + 0.5|1000000000000000.5
1e15 + 1.5|1000000000000001.5
-(1e15 + 0.5)|-1000000000000000.5
2^52 - 0.5|4503599627370495.5
-(2^52 - 0.5)|-4503599627370495.5
2^52|4503599627370496
2^52 + 1|4503599627370497
2^52 + 0.5 (not representable)|2**52 + 0.5
2^53|9007199254740992
2^53 + 1 (not representable)|9007199254740993
2^53 + 3 (not representable)|9007199254740995
1e16|1e16
1.5e16|1.5e16
18 digit integer|123456789012345678
1e20|1e20
1e22|1e22
1e23 (not representable)|1e23
1e100|1e100
1e300|1e300
largest double (decimal)|1.7976931348623157e308
largest double (constant)|constant('big')
largest double (constant), negative|-constant('big')
constant exactint|constant('exactint')
machine epsilon|constant('maceps')
sqrt machine epsilon|constant('sqrtmaceps')
smallest normal (constant)|constant('small')
smallest normal (decimal)|2.2250738585072014e-308
smallest normal (bits)|input('0010000000000000', hex16.)
1e-300|1e-300
subnormal (decimal via INPUT, not a literal)|input('1e-310', 32.)
smallest subnormal (decimal via INPUT, not a literal)|input('4.9e-324', 32.)
smallest subnormal (bits)|input('0000000000000001', hex16.)
smallest subnormal, negative (bits)|input('8000000000000001', hex16.)
largest subnormal (bits)|input('000FFFFFFFFFFFFF', hex16.)
IEEE +Inf (bits)|input('7FF0000000000000', hex16.)
IEEE -Inf (bits)|input('FFF0000000000000', hex16.)
IEEE NaN (bits)|input('7FF8000000000000', hex16.)
missing|.
special missing A|.A
special missing Z|.Z
special missing underscore|._
;
run;

/* ---------------------------------------------------------------------------
   Test values: decimal grids, written as exact decimal text using integer
   arithmetic only (no SAS formatting of non-integers is involved)
--------------------------------------------------------------------------- */

data spec_grid;
  length case_set $12 case_label $60 expr $200 probe_unit_expr $40 sgn $1;

  /* 1 dp in [-100, 100] */
  case_set = 'grid_1dp';
  dp = 1;
  do k = -1000 to 1000;
    link make;
  end;

  /* 3 dp in [-3, 3] */
  case_set = 'grid_3dp';
  dp = 3;
  do k = -3000 to 3000;
    link make;
  end;

  /* 4 dp in [0, 1] */
  case_set = 'grid_4dp';
  dp = 4;
  do k = 0 to 10000;
    link make;
  end;

  stop;

make:
  scale = 10**dp;
  a = abs(k);
  ip = int(a / scale);
  fp = a - ip * scale;
  sgn = '';
  if k < 0 then sgn = '-';
  expr = cats(sgn, ip, '.', putn(fp, cats('z', dp, '.')));
  case_label = cats(k, '/', scale);
  output;
  return;

  keep case_set case_label expr probe_unit_expr;
run;

/* ---------------------------------------------------------------------------
   Probe bases: a value and the rounding unit it is (or is not) halfway for.
   The unit text must match an entry in the argument list below.
--------------------------------------------------------------------------- */

data spec_probe;
  length case_set $12 case_label $60 expr $200 probe_unit_expr $40;
  infile datalines dlm='|' truncover;
  input case_set :$char12. expr :$char200. probe_unit_expr :$char40.;
  case_label = catx(' ', 'probe base', expr, 'unit', probe_unit_expr);
datalines;
probe_half|0.5|1
probe_half|1.5|1
probe_half|2.5|1
probe_half|-2.5|1
probe_half|1000000.5|1
probe_half|10000000000.5|1
probe_half|0.15|0.1
probe_half|0.25|0.1
probe_half|0.35|0.1
probe_half|-0.15|0.1
probe_half|2.675|0.01
probe_half|1.005|0.01
probe_half|0.125|0.01
probe_half|0.285|0.01
probe_half|12.345|0.01
probe_half|-2.675|0.01
probe_half|1.0005|0.001
probe_half|5|10
probe_half|15|10
probe_half|25|10
probe_half|250|100
probe_half|0.75|0.5
probe_half|0.375|0.25
probe_half|1.5|3
probe_half|4.5|3
probe_half|0.0000005|1e-6
probe_half|0.00000000015|1e-10
probe_int|1|1
probe_int|2|1
probe_int|-1|1
probe_int|-2|1
probe_int|10|1
probe_int|1000|1
probe_int|1000000|1
probe_int|10000000000|1
probe_int|100000000000000|1
;
run;

data case_spec;
  set spec_special spec_grid spec_probe;
  case_id = _n_;
run;

/* ---------------------------------------------------------------------------
   Second arguments: rounding units (ROUND/ROUNDE/ROUNDZ) and storage
   lengths (TRUNC). Invalid values (0, negative, missing, TRUNC lengths
   outside 3-8) are included on purpose; the _ERROR_ flag is recorded.
--------------------------------------------------------------------------- */

data arg_spec;
  length role $8 expr $40;
  infile datalines dlm='|' truncover;
  input role :$char8. expr :$char40.;
  arg_id = _n_;
datalines;
unit|1
unit|0.1
unit|0.01
unit|0.001
unit|0.0001
unit|1e-5
unit|1e-6
unit|1e-7
unit|1e-8
unit|1e-9
unit|1e-10
unit|1e-11
unit|1e-12
unit|1e-13
unit|1e-14
unit|1e-15
unit|1e-16
unit|1e-20
unit|10**(-1)
unit|10**(-2)
unit|10**(-3)
unit|10**(-4)
unit|10**(-5)
unit|10**(-6)
unit|10**(-7)
unit|10**(-8)
unit|10**(-9)
unit|10**(-10)
unit|1/10
unit|1/100
unit|1/1000
unit|10
unit|100
unit|1000
unit|1e6
unit|1e10
unit|1e15
unit|1e20
unit|0.5
unit|0.25
unit|0.2
unit|0.05
unit|0.025
unit|0.125
unit|0.3
unit|0.7
unit|2
unit|3
unit|7
unit|1/3
unit|1/7
unit|1e-300
unit|1e300
unit|constant('small')
unit|0
unit|input('8000000000000000', hex16.)
unit|-1
unit|-0.01
unit|.
length|2
length|3
length|4
length|5
length|6
length|7
length|8
length|9
;
run;

/* Which units are used for the grids (the special set uses all of them, and
   each probe uses its own unit) */

data grid_units;
  length case_set $12 expr $40;
  infile datalines dlm='|' truncover;
  input case_set :$char12. expr :$char40.;
datalines;
grid_1dp|1
grid_1dp|10
grid_3dp|1
grid_3dp|0.1
grid_3dp|0.01
grid_3dp|10**(-2)
grid_4dp|0.001
grid_4dp|10**(-3)
;
run;

/* ---------------------------------------------------------------------------
   Turn every expression into a double, two ways, under each DECIMALCONV=
   setting:
     literal : the text is compiled as SAS code (value = 2.675;)
     input   : the text is read with INPUT(text, 32.)
--------------------------------------------------------------------------- */

filename litcase temp;
filename litarg temp;

data _null_;
  set case_spec;
  file litcase lrecl=1000;
  length line $1000;
  line = cats('id=', case_id, '; value=', expr, '; output;');
  put line;
run;

data _null_;
  set arg_spec;
  file litarg lrecl=1000;
  length line $1000;
  line = cats('id=', arg_id, '; value=', expr, '; output;');
  put line;
run;

proc datasets library=work nolist;
  delete parse_all fmt_all;
quit;

%macro parse_one(setting, role, code, spec, idvar);
  data _lit;
    length decimalconv $12 role $8 method $8 id value 8;
    retain decimalconv "&setting" role "&role" method 'literal';
    %include &code;
  run;

  data _inp;
    length decimalconv $12 role $8 method $8 id value 8;
    set &spec(keep=&idvar expr);
    decimalconv = "&setting";
    role = "&role";
    method = 'input';
    id = &idvar;
    value = input(strip(expr), ?? 32.);
    keep decimalconv role method id value;
  run;

  proc append base=parse_all data=_lit force;
  run;

  proc append base=parse_all data=_inp force;
  run;
%mend parse_one;

%macro parse_all;
  %local i s;
  %do i = 1 %to %sysfunc(countw(&dc_list));
    %let s = %scan(&dc_list, &i);
    %set_dc(&s);
    %parse_one(&s, case, litcase, case_spec, case_id);
    %parse_one(&s, arg, litarg, arg_spec, arg_id);
  %end;
  %set_dc(&dc_main);
%mend parse_all;

%parse_all;

data parse;
  set parse_all;
  length value_hex $16;
  value_hex = put(value, hex16.);
run;

/* ---------------------------------------------------------------------------
   Arguments and base cases, using literal conversion under the session's
   default DECIMALCONV= setting
--------------------------------------------------------------------------- */

proc sql noprint;
  create table args as
  select s.arg_id,
         s.role,
         s.expr,
         p.value as arg,
         p.value_hex as arg_hex
  from arg_spec as s
  inner join parse as p
    on p.id = s.arg_id
   and p.role = 'arg'
   and p.method = 'literal'
   and p.decimalconv = "&dc_main"
  order by s.arg_id;

  create table cases0 as
  select s.case_id,
         s.case_set,
         s.case_label,
         s.expr,
         p.value as x,
         a.arg_id as probe_unit_id
  from case_spec as s
  inner join parse as p
    on p.id = s.case_id
   and p.role = 'case'
   and p.method = 'literal'
   and p.decimalconv = "&dc_main"
  left join arg_spec as a
    on s.probe_unit_expr = a.expr
   and a.role = 'unit'
  order by s.case_id;

  select max(case_id) into :max_case_id trimmed from cases0;
quit;

/* ---------------------------------------------------------------------------
   Probes around each base value h with unit u:
     ulp : h + k * ulp(h),        k = -16, ..., -1, 1, ..., 16
     abs : h + s * d * u,         s = -1, 1
     rel : h * (1 + s * d),       s = -1, 1
   for d from 1e-16 to 1e-6 (straddling the documented 1e-12 fuzz).
   The exact bits of every probe are kept, so R does not need to repeat
   this arithmetic.
--------------------------------------------------------------------------- */

proc sql;
  create table probe_bases as
  select c.case_id as base_case_id,
         c.case_set,
         c.x as h,
         c.probe_unit_id,
         a.arg as u
  from cases0 as c
  inner join args as a
    on c.probe_unit_id = a.arg_id
  where c.case_set in ('probe_half', 'probe_int')
  order by c.case_id;
quit;

data probes;
  set probe_bases;
  length case_label $60 expr $200 probe_kind $8;
  retain next_id &max_case_id;
  expr = '';

  if h ne 0 then do;
    a = abs(h);
    e = floor(log2(a));
    if 2**e > a then e = e - 1;
    else if 2**(e + 1) <= a then e = e + 1;
    ulp = 2**(e - 52);
    probe_kind = 'ulp';
    do k = -16 to -1, 1 to 16;
      x = h + k * ulp;
      probe_offset = k;
      next_id + 1;
      case_id = next_id;
      case_label = catx(' ', 'base', base_case_id, 'plus', k, 'ulp');
      output;
    end;
  end;

  do d = 1e-16, 2e-16, 5e-16, 1e-15, 2e-15, 5e-15, 1e-14, 2e-14, 5e-14,
         1e-13, 2e-13, 5e-13, 8e-13, 9e-13, 1e-12, 1.1e-12, 1.5e-12,
         2e-12, 5e-12, 1e-11, 1e-10, 1e-9, 1e-8, 1e-6;
    do s = -1, 1;
      probe_offset = s * d;

      probe_kind = 'abs';
      x = h + s * d * u;
      next_id + 1;
      case_id = next_id;
      case_label = catx(' ', 'base', base_case_id, 'plus unit times', put(s * d, e10.));
      output;

      if h ne 0 then do;
        probe_kind = 'rel';
        x = h * (1 + s * d);
        next_id + 1;
        case_id = next_id;
        case_label = catx(' ', 'base', base_case_id, 'times 1 +', put(s * d, e10.));
        output;
      end;
    end;
  end;

  keep case_id case_set case_label expr base_case_id probe_kind probe_offset
       probe_unit_id x;
run;

data cases;
  length probe_kind $8 x_hex $16;
  set cases0(in=in_base) probes;
  if in_base then do;
    base_case_id = .;
    probe_kind = '';
    probe_offset = .;
  end;
  if in_base and case_set in ('probe_half', 'probe_int') then do;
    base_case_id = case_id;
    probe_kind = 'base';
    probe_offset = 0;
  end;
  x_hex = put(x, hex16.);
run;

proc sort data=cases;
  by case_id;
run;

/* ---------------------------------------------------------------------------
   Function evaluation plan
--------------------------------------------------------------------------- */

data unit_funs;
  length fun $12;
  fun = 'ROUND';  output;
  fun = 'ROUNDE'; output;
  fun = 'ROUNDZ'; output;
run;

data onearg_funs;
  length fun $12;
  fun = 'ROUND_1ARG';  output;
  fun = 'ROUNDE_1ARG'; output;
  fun = 'ROUNDZ_1ARG'; output;
  fun = 'INT';         output;
  fun = 'INTZ';        output;
  fun = 'FLOOR';       output;
  fun = 'FLOORZ';      output;
  fun = 'CEIL';        output;
  fun = 'CEILZ';       output;
  fun = 'FUZZ';        output;
run;

proc sql;
  create table fun_plan as
  /* special values: every rounding unit */
  select c.case_id, c.x, f.fun, a.arg_id, a.arg
  from cases as c, unit_funs as f, args as a
  where c.case_set = 'special' and a.role = 'unit'

  union all

  /* probes: their own unit */
  select c.case_id, c.x, f.fun, a.arg_id, a.arg
  from cases as c, unit_funs as f, args as a
  where c.case_set in ('probe_half', 'probe_int')
    and c.probe_unit_id = a.arg_id

  union all

  /* grids: a few units each */
  select c.case_id, c.x, f.fun, a.arg_id, a.arg
  from cases as c, unit_funs as f, args as a, grid_units as g
  where c.case_set = g.case_set
    and a.expr = g.expr
    and a.role = 'unit'

  union all

  /* one-argument functions (not on the 4 dp grid) */
  select c.case_id, c.x, f.fun, 0 as arg_id, . as arg
  from cases as c, onearg_funs as f
  where c.case_set ne 'grid_4dp'

  union all

  /* TRUNC storage lengths */
  select c.case_id, c.x, 'TRUNC' as fun length=12, a.arg_id, a.arg
  from cases as c, args as a
  where c.case_set in ('special', 'grid_3dp')
    and a.role = 'length';
quit;

/* ---------------------------------------------------------------------------
   Evaluate. _ERROR_ is reset around every call so that invalid arguments
   are recorded (err = 1) instead of dumping rows to the log.
--------------------------------------------------------------------------- */

data funs;
  set fun_plan;
  length result_hex $16;

  _error_ = 0;
  select (fun);
    when ('ROUND')       result = round(x, arg);
    when ('ROUNDE')      result = rounde(x, arg);
    when ('ROUNDZ')      result = roundz(x, arg);
    when ('ROUND_1ARG')  result = round(x);
    when ('ROUNDE_1ARG') result = rounde(x);
    when ('ROUNDZ_1ARG') result = roundz(x);
    when ('INT')         result = int(x);
    when ('INTZ')        result = intz(x);
    when ('FLOOR')       result = floor(x);
    when ('FLOORZ')      result = floorz(x);
    when ('CEIL')        result = ceil(x);
    when ('CEILZ')       result = ceilz(x);
    when ('FUZZ')        result = fuzz(x);
    when ('TRUNC')       result = trunc(x, arg);
    otherwise            result = .;
  end;
  err = _error_;
  _error_ = 0;

  result_hex = put(result, hex16.);
  keep case_id fun arg_id result result_hex err;
run;

proc sort data=funs;
  by case_id fun arg_id;
run;

/* ---------------------------------------------------------------------------
   Formats
--------------------------------------------------------------------------- */

data fmts;
  length case_set $12 fmt $16;

  /* special: everything */
  case_set = 'special';
  do d = 0 to 15;
    fmt = cats('32.', d);
    output;
  end;
  do fmt = '1.', '2.', '3.', '4.', '4.1', '5.1', '5.2', '6.2', '6.3', '8.2',
           '8.4', '10.5', '12.10',
           'BEST1.', 'BEST2.', 'BEST3.', 'BEST4.', 'BEST5.', 'BEST6.',
           'BEST8.', 'BEST10.', 'BEST12.', 'BEST16.', 'BEST20.', 'BEST32.',
           'BESTD12.', 'BESTD32.',
           'E7.', 'E8.', 'E10.', 'E12.', 'E20.', 'E32.',
           'COMMA32.2', 'COMMAX32.2', 'DOLLAR32.2', 'PERCENT32.2',
           'Z32.2', 'Z10.4', 'NUMX32.2', 'D12.4', 'D32.3',
           'PVALUE6.4', 'PVALUE8.4', 'PVALUE32.4';
    output;
  end;

  /* probes: fixed decimals and BEST */
  do case_set = 'probe_half', 'probe_int';
    do d = 0 to 10;
      fmt = cats('32.', d);
      output;
    end;
    do fmt = 'BEST12.', 'BEST32.';
      output;
    end;
  end;

  case_set = 'grid_1dp';
  do fmt = '32.0', '32.1', 'BEST12.';
    output;
  end;

  case_set = 'grid_3dp';
  do fmt = '32.0', '32.1', '32.2', '32.3', 'BEST12.', '8.2';
    output;
  end;

  case_set = 'grid_4dp';
  do fmt = '32.3', '32.4', 'BEST12.';
    output;
  end;

  keep case_set fmt;
run;

proc sql;
  create table fmt_plan as
  select c.case_id, c.x, c.x_hex, f.fmt
  from cases as c
  inner join fmts as f
    on c.case_set = f.case_set
  order by c.case_id, f.fmt;
quit;

%macro fmt_all;
  %local i s;
  %do i = 1 %to %sysfunc(countw(&dc_list));
    %let s = %scan(&dc_list, &i);
    %set_dc(&s);

    /* PUTN() on the IEEE +Inf bit pattern under STDIEEE kills the step with
       "ERROR: An unknown, abnormal error has occurred" (SAS Viya 2026.06),
       so non-finite bit patterns are skipped (skipped = 1) in that mode. */
    data _fmt;
      set fmt_plan;
      length decimalconv $12 out $64;
      decimalconv = "&s";
      skipped = 0;
      if "&s" = "STDIEEE" and
         x_hex in ('7FF0000000000000', 'FFF0000000000000', '7FF8000000000000')
        then skipped = 1;
      else out = putn(x, fmt);
      drop x x_hex;
    run;

    proc append base=fmt_all data=_fmt force;
    run;
  %end;
  %set_dc(&dc_main);
%mend fmt_all;

%fmt_all;

/* ---------------------------------------------------------------------------
   Session information
--------------------------------------------------------------------------- */

data session;
  length program_version $32 sysvlong $64 sysscp $32 sysscpl $64 encoding $32
         decimalconv_default $16 decimalconv_run $32 missing_char $4;
  program_version     = "&program_version";
  sysvlong            = "&sysvlong";
  sysscp              = "&sysscp";
  sysscpl             = "&sysscpl";
  encoding            = "&sysencoding";
  decimalconv_default = "&dc_main";
  decimalconv_run     = "&dc_list";
  missing_char        = getoption('missing');
  run_datetime        = datetime();
  format run_datetime datetime20.;
run;

/* ---------------------------------------------------------------------------
   Save as SAS data sets. Numeric variables are 8-byte doubles, so values are
   kept bit-for-bit; haven::read_sas() reads them without any decimal text.
--------------------------------------------------------------------------- */

data res.rounding_cases_sas(compress=&compress);
  retain case_id case_set case_label expr x x_hex
         base_case_id probe_kind probe_offset probe_unit_id;
  set cases;
  keep case_id case_set case_label expr x x_hex
       base_case_id probe_kind probe_offset probe_unit_id;
run;

data res.rounding_args_sas(compress=&compress);
  set args;
run;

data res.rounding_funs_sas(compress=&compress);
  retain case_id fun arg_id result result_hex err;
  set funs;
run;

proc sort data=fmt_all out=res.rounding_formats_sas(compress=&compress);
  by case_id decimalconv fmt;
run;

proc sort data=parse out=res.rounding_parse_sas(compress=&compress);
  by role id decimalconv method;
run;

data res.rounding_session_sas;
  set session;
run;

filename litcase clear;
filename litarg clear;

/* Row counts, for the log. PUT them, since all ODS destinations are closed
   and a printed SELECT would only raise "No output destinations active". */
data _null_;
  length table $ 32;
  do table = 'rounding_cases_sas', 'rounding_args_sas', 'rounding_funs_sas',
             'rounding_formats_sas', 'rounding_parse_sas';
    dsid = open(cats('res.', table));
    n = attrn(dsid, 'nlobs');
    rc = close(dsid);
    put table= n=;
  end;
run;
