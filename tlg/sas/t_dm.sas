/* TC-101 Table 14.1.1 Demographics (safety population), SAS
   Input : adam/data/sas/adsl.xpt
   Output: output/tables/t_dm_sas.rtf, and the displayed cells
           (output/tables/t_dm_cells_sas.xpt) for the SAS-vs-R compare */

%include "&root/common/setup.sas";
%mkdir(&root/output/tables)

%read_xpt(ADSL, adam, out=adsl)

/* Each subject once in their arm and once in Total. */
data pop;
  set adsl(where=(saffl = 'Y'));
  length column $40 sexl $6;
  sexl = ifc(sex = 'F', 'Female', ifc(sex = 'M', 'Male', ''));
  column = trt01a; output;
  column = 'Total'; output;
run;

proc sql;
  create table bign as select column, count(*) as bign from pop group by column;
quit;

/* Age: n, mean (SD), median, min and max. */
proc means data=pop noprint nway;
  class column;
  var age;
  output out=age_stats n=n mean=mean std=sd median=median min=min max=max;
run;

data age_cells;
  set age_stats;
  length variable $8 rowlabel $40 value $40;
  variable = 'AGE';
  rowlabel = 'n';         value = strip(put(n, best12.)); output;
  rowlabel = 'Mean (SD)'; value = catx(' ', put(round(mean, 0.1), 12.1), cats('(', put(round(sd, 0.01), 12.2), ')')); output;
  rowlabel = 'Median';    value = strip(put(round(median, 0.1), 12.1)); output;
  rowlabel = 'Min, Max';  value = catx(', ', put(min, best12.), put(max, best12.)); output;
  keep variable rowlabel column value;
run;

/* Categorical rows: every level is shown, also when its count is zero. */
data levels;
  length variable $8 level $40;
  variable = 'AGEGR1'; do level = '<65', '65-80', '>80'; output; end;
  variable = 'SEX';    do level = 'Female', 'Male'; output; end;
  variable = 'RACE';   do level = 'AMERICAN INDIAN OR ALASKA NATIVE', 'ASIAN',
                                  'BLACK OR AFRICAN AMERICAN', 'WHITE'; output; end;
  variable = 'ETHNIC'; do level = 'HISPANIC OR LATINO', 'NOT HISPANIC OR LATINO'; output; end;
run;

data pop_long;
  set pop;
  length variable $8 level $40;
  variable = 'AGEGR1'; level = agegr1; output;
  variable = 'SEX';    level = sexl;   output;
  variable = 'RACE';   level = race;   output;
  variable = 'ETHNIC'; level = ethnic; output;
  keep usubjid column variable level;
run;

proc sql;
  create table cat_cells as
  select l.variable, l.level as rowlabel length=40, b.column,
         catx(' ', put(count(p.usubjid), best12.),
              cats('(', put(round(count(p.usubjid) / b.bign * 100, 0.1), 12.1), '%)')) as value length=40
  from levels l cross join bign b
       left join pop_long p
         on p.variable = l.variable and p.level = l.level and p.column = b.column
  group by l.variable, l.level, b.column, b.bign;
quit;

data cells;
  length variable $8 rowlabel $40 column $40 value $40;
  set bign(in=inn) age_cells cat_cells;
  if inn then do;
    variable = 'N'; rowlabel = 'N'; value = strip(put(bign, best12.));
  end;
  keep variable rowlabel column value;
run;
proc sort data=cells; by variable rowlabel column; run;

libname _cells xport "&root/output/tables/t_dm_cells_sas.xpt";
data _cells.tdm; set cells; attrib _all_ label=''; run;
libname _cells clear;

/* Display: one row per statistic or level, one column per arm. */
data age_rows;
  length variable $8 rowlabel $40;
  variable = 'AGE';
  do rowlabel = 'n', 'Mean (SD)', 'Median', 'Min, Max'; output; end;
run;

data rows;
  length variable $8 rowlabel $40 vlabel $40;
  set age_rows levels(rename=(level=rowlabel));
  select (variable);
    when ('AGE')    do; vord = 1; vlabel = 'Age (years)'; end;
    when ('AGEGR1') do; vord = 2; vlabel = 'Age group (years)'; end;
    when ('SEX')    do; vord = 3; vlabel = 'Sex'; end;
    when ('RACE')   do; vord = 4; vlabel = 'Race'; end;
    when ('ETHNIC') do; vord = 5; vlabel = 'Ethnicity'; end;
  end;
  rord = _n_;
run;

proc sql noprint;
  create table display as
  select r.vord, r.vlabel, r.rord, r.rowlabel,
         max(case when c.column = 'Placebo' then c.value else '' end) as c1 length=40,
         max(case when c.column = 'Xanomeline Low Dose' then c.value else '' end) as c2 length=40,
         max(case when c.column = 'Xanomeline High Dose' then c.value else '' end) as c3 length=40,
         max(case when c.column = 'Total' then c.value else '' end) as c4 length=40
  from rows r left join cells c on r.variable = c.variable and r.rowlabel = c.rowlabel
  group by r.vord, r.vlabel, r.rord, r.rowlabel
  order by r.rord;
  select bign into :n1-:n4 from bign
    order by case column when 'Placebo' then 1 when 'Xanomeline Low Dose' then 2
                         when 'Xanomeline High Dose' then 3 else 4 end;
quit;

ods listing close;
ods rtf file="&root/output/tables/t_dm_sas.rtf" style=journal;
title1 "Table 14.1.1 Demographics (Safety Population), Study TC-101";
proc report data=display nowd split='|';
  column vord vlabel rord rowlabel c1 c2 c3 c4;
  define vord     / order noprint;
  define vlabel   / order noprint;
  define rord     / order noprint;
  define rowlabel / display ' ' style(column)=[cellwidth=2.5in];
  define c1 / display "Placebo|N = %left(&n1)" center;
  define c2 / display "Xanomeline Low Dose|N = %left(&n2)" center;
  define c3 / display "Xanomeline High Dose|N = %left(&n3)" center;
  define c4 / display "Total|N = %left(&n4)" center;
  compute before vlabel;
    line @1 vlabel $40.;
  endcomp;
run;
ods rtf close;
ods listing;
title;
