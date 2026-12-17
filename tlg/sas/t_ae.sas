/* TC-101 Table 14.3.1 Treatment-Emergent Adverse Events by System Organ Class
   and Preferred Term (safety population), SAS
   Input : adam/data/sas/adsl.xpt, adae.xpt
   Output: output/tables/t_ae_sas.rtf, and the displayed cells
           (output/tables/t_ae_cells_sas.xpt) for the SAS-vs-R compare */

%include "&root/common/setup.sas";
%mkdir(&root/output/tables)

%read_xpt(ADSL, adam, out=adsl)
%read_xpt(ADAE, adam, out=adae)

/* Each subject once in their arm and once in Total. */
data pop;
  set adsl(where=(saffl = 'Y'));
  length column $40;
  column = trt01a; output;
  column = 'Total'; output;
  keep usubjid column;
run;

data teae;
  set adae(where=(saffl = 'Y' and trtemfl = 'Y'));
  length column $40;
  column = trta; output;
  column = 'Total'; output;
  keep usubjid column aebodsys aedecod;
run;

/* Subjects counted once per row: any TEAE, per SOC, per SOC and PT. */
proc sql;
  create table bign as select column, count(*) as bign from pop group by column;

  create table counts as
  select 'ANY' as rowtype length=3, '' as aebodsys length=100, '' as aedecod length=100,
         column, count(distinct usubjid) as n
    from teae group by column
  union all
  select 'SOC', aebodsys, '', column, count(distinct usubjid)
    from teae group by aebodsys, column
  union all
  select 'PT', aebodsys, aedecod, column, count(distinct usubjid)
    from teae group by aebodsys, aedecod, column;

  /* every row gets every column, zero when no subject */
  create table cells as
  select r.rowtype, r.aebodsys, r.aedecod, b.column,
         case when coalesce(c.n, 0) = 0 then '0'
              else catx(' ', put(c.n, best12.), cats('(', put(round(c.n / b.bign * 100, 0.1), 12.1), ')'))
         end as value length=40
  from (select distinct rowtype, aebodsys, aedecod from counts) r
       cross join bign b
       left join counts c
         on c.rowtype = r.rowtype and c.aebodsys = r.aebodsys and c.aedecod = r.aedecod
        and c.column = b.column
  order by r.rowtype, r.aebodsys, r.aedecod, b.column;
quit;

libname _cells xport "&root/output/tables/t_ae_cells_sas.xpt";
data _cells.tae; set cells; attrib _all_ label=''; run;
libname _cells clear;

/* Display: any TEAE first, then each SOC with its preferred terms indented. */
proc sql noprint;
  create table display as
  select case when rowtype = 'ANY' then 0 else 1 end as ord, aebodsys, aedecod,
         case rowtype when 'ANY' then 'Subjects with at least one TEAE'
                      when 'SOC' then aebodsys
                      else cat('   ', aedecod) end as label length=110,
         max(case when column = 'Placebo' then value else '' end) as c1 length=20,
         max(case when column = 'Xanomeline Low Dose' then value else '' end) as c2 length=20,
         max(case when column = 'Xanomeline High Dose' then value else '' end) as c3 length=20,
         max(case when column = 'Total' then value else '' end) as c4 length=20
  from cells
  group by rowtype, aebodsys, aedecod
  order by ord, aebodsys, aedecod;
  select bign into :n1-:n4 from bign
    order by case column when 'Placebo' then 1 when 'Xanomeline Low Dose' then 2
                         when 'Xanomeline High Dose' then 3 else 4 end;
quit;

options orientation=landscape;
ods listing close;
ods rtf file="&root/output/tables/t_ae_sas.rtf" style=journal;
title1 "Table 14.3.1 Treatment-Emergent Adverse Events by System Organ Class and Preferred Term";
title2 "Safety Population, Study TC-101";
footnote1 "n (%) = number (percent) of subjects; a subject is counted once per row.";
footnote2 "TEAE: start on or after the first dose and up to 30 days after the last dose.";
/* MISSING keeps the rows whose ORDER keys are blank: the any-TEAE row (no
   SOC, no PT) and every SOC row (no PT). Without it PROC REPORT drops them. */
proc report data=display nowd split='|' missing;
  column ord aebodsys aedecod label c1 c2 c3 c4;
  define ord      / order noprint;
  define aebodsys / order noprint;
  define aedecod  / order noprint;
  define label    / display "System Organ Class|   Preferred Term" style(column)=[cellwidth=3.8in asis=on];
  define c1 / display "Placebo|(N=%left(&n1))" center;
  define c2 / display "Xanomeline Low Dose|(N=%left(&n2))" center;
  define c3 / display "Xanomeline High Dose|(N=%left(&n3))" center;
  define c4 / display "Total|(N=%left(&n4))" center;
run;
ods rtf close;
ods listing;
title;
footnote;
options orientation=portrait;
