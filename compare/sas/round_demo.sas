/* TC-101 rounding demo (Ep 9): SAS ROUND sends halves away from zero, R
   round() sends them to the even number. Shown on a real TC-101 value: the
   median change from baseline in supine systolic blood pressure at Week 4,
   Xanomeline High Dose, is exactly -6.5.
   Input : adam/data/sas/advs.xpt
   Output: output/compare/round_demo_sas.csv, round_demo_sas.xpt */

%include "&root/common/setup.sas";
%mkdir(&root/output/compare)

%read_xpt(ADVS, adam, out=advs)

proc means data=advs noprint nway;
  where saffl = 'Y' and paramcd = 'SYSBP' and atpt = 'AFTER LYING DOWN FOR 5 MINUTES'
        and avisitn > 0 and not missing(chg);
  class trta trtan avisitn avisit;
  var chg;
  output out=medians(drop=_type_ _freq_) n=n median=median;
run;

/* every median that ends in .5: the only values where the two rules differ */
data medians;
  retain trta trtan avisitn avisit n median sasround;
  set medians;
  if mod(median, 1) in (0.5, -0.5);
  sasround = round(median);
  attrib _all_ label='';
run;
proc sort data=medians; by trtan avisitn; run;

proc print data=medians noobs; run;

/* The test: the named value is -6.5 and SAS ROUND gives -7. */
data _null_;
  set medians end=last;
  where trta = 'Xanomeline High Dose' and avisit = 'Week 4';
  found + 1;
  if median ne -6.5 or sasround ne -7 then put 'ERR' 'OR: rounding demo value changed: ' median= sasround=;
  else put 'NOTE: Week 4, Xanomeline High Dose: median ' median 'SAS ROUND ' sasround;
  if last and found ne 1 then put 'ERR' 'OR: rounding demo value not found';
run;

data _null_;
  set medians;
  file "&root/output/compare/round_demo_sas.csv" dsd lrecl=1000;
  if _n_ = 1 then put 'TRTA,TRTAN,AVISITN,AVISIT,N,MEDIAN,SASROUND';
  put trta trtan avisitn avisit n median sasround;
run;
libname _rnd xport "&root/output/compare/round_demo_sas.xpt";
data _rnd.round; set medians; run;
libname _rnd clear;
