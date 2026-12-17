/* TC-101 ADaM ADAE (Adverse Events Analysis Dataset, OCCDS), SAS
   Input : sdtm/data/sas/ae.xpt, adam/data/sas/adsl.xpt
   Output: adam/data/sas/adae.xpt

   Start dates given as a year only are imputed to 1 January (ASTDTF = "M").
   Treatment-emergent: starts on or after the first dose and no later than
   30 days after the last dose (or has no start date). */

%include "&root/common/setup.sas";

%read_xpt(AE, sdtm, out=ae)
%read_xpt(ADSL, adam, out=adsl)

data adae1;
  merge ae(in=inae) adsl(keep=usubjid trtsdt trtedt trt01a trt01an saffl);
  by usubjid;
  if inae;
  length trta $40 astdtf trtemfl $1;
  trta  = trt01a;
  trtan = trt01an;

  if length(aestdtc) = 10 then astdt = input(aestdtc, yymmdd10.);
  else if length(aestdtc) = 4 then do;
    astdt  = mdy(1, 1, input(aestdtc, 4.));
    astdtf = 'M';
  end;
  if length(aeendtc) = 10 then aendt = input(aeendtc, yymmdd10.);

  if nmiss(astdt, trtsdt) = 0 then astdy = astdt - trtsdt + (astdt >= trtsdt);
  if nmiss(aendt, trtsdt) = 0 then aendy = aendt - trtsdt + (aendt >= trtsdt);

  if missing(trtsdt) then trtemfl = '';
  else if not missing(aendt) and aendt < trtsdt then trtemfl = '';
  else if missing(astdt) then trtemfl = 'Y';
  else if astdt >= trtsdt and (missing(trtedt) or astdt <= trtedt + 30) then trtemfl = 'Y';

  /* events without a start date sort last, as in R */
  _no_start = missing(astdt);
run;

/* First occurrence flags among treatment-emergent events: earliest start
   first, then AESEQ. */
%macro occ_flag(flag, by);
  proc sort data=adae1; by usubjid &by descending trtemfl _no_start astdt aeseq; run;
  data adae1;
    set adae1;
    by usubjid &by descending trtemfl;
    length &flag $1;
    if trtemfl = 'Y' and first.trtemfl then &flag = 'Y';
  run;
%mend occ_flag;
%occ_flag(aoccfl, )
%occ_flag(aoccsfl, aebodsys)
%occ_flag(aoccpfl, aebodsys aedecod)

proc sort data=adae1; by usubjid aeseq; run;

%apply_spec(ADAE, adae1)
%write_xpt(ADAE, adam)
