/* TC-101 double programming check, SAS side: every SAS dataset, table and
   figure number against the R one, with PROC COMPARE. Both sides are read
   from their transport files, so both went through the same XPT conversion.
   Input : sdtm|adam/data/{sas,r}/*.xpt, output/tables|figures|compare/*_{sas,r}.xpt
   Output: output/compare/proc_compare.lst, output/compare/sas_vs_r_proc_compare.csv
   Writes an ERROR to the log if any pair differs. */

%include "&root/common/setup.sas";
%mkdir(&root/output/compare)

/* SYSINFO bits that only describe attributes, not data: data set label (1),
   informat (4), format (8), length (16), label (32). The table and figure
   cells are compared on values only; SDTM and ADaM must match on everything. */
%let attr_bits = %eval(1 + 4 + 8 + 16 + 32);

proc sql;
  create table results (comparison char(20), member char(8), sysinfo num, identical char(1));
quit;

%macro cmp(comparison, sas, r, member, keys, values_only=N);
  %local rc;
  %if not %sysfunc(fileexist(&root/&r)) %then %do;
    %put ERR%str(OR): R side not built yet (run run_all.R first): &r;
    %return;
  %end;
  libname _s xport "&root/&sas" access=readonly;
  libname _r xport "&root/&r" access=readonly;
  title1 "&comparison: SAS (&sas) vs R (&r)";
  proc compare base=_s.&member compare=_r.&member listall maxprint=(50, 500);
    id &keys;
  run;
  %let rc = &sysinfo;
  libname _s clear;
  libname _r clear;
  %if &values_only = Y %then %let rc = %sysfunc(band(&rc, %sysfunc(bnot(&attr_bits))));
  data _row;
    length comparison $20 member $8 identical $1;
    comparison = "&comparison"; member = "&member"; sysinfo = &rc;
    identical = ifc(&rc = 0, 'Y', 'N');
  run;
  proc append base=results data=_row; run;
  %if &rc ne 0 %then %put ERR%str(OR): &comparison differs between SAS and R (sysinfo=&rc).;
%mend cmp;

proc printto print="&root/output/compare/proc_compare.lst" new; run;
%cmp(SDTM DM,   sdtm/data/sas/dm.xpt,   sdtm/data/r/dm.xpt,   DM,   usubjid)
%cmp(SDTM AE,   sdtm/data/sas/ae.xpt,   sdtm/data/r/ae.xpt,   AE,   usubjid aeseq)
%cmp(SDTM DS,   sdtm/data/sas/ds.xpt,   sdtm/data/r/ds.xpt,   DS,   usubjid dsseq)
%cmp(SDTM EX,   sdtm/data/sas/ex.xpt,   sdtm/data/r/ex.xpt,   EX,   usubjid exseq)
%cmp(SDTM VS,   sdtm/data/sas/vs.xpt,   sdtm/data/r/vs.xpt,   VS,   usubjid vsseq)
%cmp(ADaM ADSL, adam/data/sas/adsl.xpt, adam/data/r/adsl.xpt, ADSL, usubjid)
%cmp(ADaM ADVS, adam/data/sas/advs.xpt, adam/data/r/advs.xpt, ADVS, usubjid aseq)
%cmp(ADaM ADAE, adam/data/sas/adae.xpt, adam/data/r/adae.xpt, ADAE, usubjid aeseq)
%cmp(Table DM,  output/tables/t_dm_cells_sas.xpt, output/tables/t_dm_cells_r.xpt, TDM,
     variable rowlabel column, values_only=Y)
%cmp(Table AE,  output/tables/t_ae_cells_sas.xpt, output/tables/t_ae_cells_r.xpt, TAE,
     rowtype aebodsys aedecod column, values_only=Y)
%cmp(Figure SBP, output/figures/f_sbp_data_sas.xpt, output/figures/f_sbp_data_r.xpt, FSBP,
     trtan avisitn, values_only=Y)
%cmp(Rounding demo, output/compare/round_demo_sas.xpt, output/compare/round_demo_r.xpt, ROUND,
     trtan avisitn, values_only=Y)
title;
proc printto print="&current_lst"; run;

data _null_;
  set results end=last;
  file "&root/output/compare/sas_vs_r_proc_compare.csv" dsd lrecl=200;
  if _n_ = 1 then put 'comparison,member,sysinfo,identical';
  put comparison member sysinfo identical;
  n_same + (identical = 'Y');
  if last then putlog 'NOTE: PROC COMPARE: ' n_same 'of ' _n_ 'comparisons identical.';
run;
