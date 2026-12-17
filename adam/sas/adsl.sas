/* TC-101 ADaM ADSL (Subject-Level Analysis Dataset), SAS
   Input : sdtm/data/sas/dm.xpt, ex.xpt, ds.xpt
   Output: adam/data/sas/adsl.xpt */

%include "&root/common/setup.sas";

%read_xpt(DM, sdtm, out=dm)
%read_xpt(EX, sdtm, out=ex)
%read_xpt(DS, sdtm, out=ds)

/* A valid dose: any active dose, or a placebo patch. */
data ex_ext;
  set ex;
  if length(exstdtc) = 10 then exstdt = input(exstdtc, yymmdd10.);
  if length(exendtc) = 10 then exendt = input(exendtc, yymmdd10.);
  valid_dose = (exdose > 0 or (exdose = 0 and index(extrt, 'PLACEBO') > 0));
run;

proc sql;
  /* first and last valid dose */
  create table trt_dates as
  select usubjid,
         min(case when valid_dose then exstdt else . end) as trtsdt,
         max(case when valid_dose then exendt else . end) as trtedt,
         max(valid_dose) as any_valid_dose
  from ex_ext group by usubjid order by usubjid;

  /* randomization date */
  create table rand as
  select usubjid, input(dsstdtc, yymmdd10.) as randdt
  from ds where dsdecod = 'RANDOMIZED' order by usubjid;

  /* end of study (one disposition event per subject) */
  create table eos as
  select usubjid, dsdecod, input(dsstdtc, yymmdd10.) as eosdt
  from ds where dscat = 'DISPOSITION EVENT' order by usubjid;
quit;

data adsl_build;
  merge dm(in=indm) trt_dates rand eos(in=ineos);
  by usubjid;
  if indm;
  length trt01p trt01a $40 eosstt $12 dcsreas $40 saffl ittfl $1 agegr1 $5;

  trt01p = arm;
  trt01a = actarm;
  select (arm);
    when ('Placebo')              trt01pn = 0;
    when ('Xanomeline Low Dose')  trt01pn = 54;
    when ('Xanomeline High Dose') trt01pn = 81;
    otherwise                     trt01pn = .;
  end;
  select (actarm);
    when ('Placebo')              trt01an = 0;
    when ('Xanomeline Low Dose')  trt01an = 54;
    when ('Xanomeline High Dose') trt01an = 81;
    otherwise                     trt01an = .;
  end;

  if nmiss(trtsdt, trtedt) = 0 then trtdurd = trtedt - trtsdt + 1;

  if not ineos then eosstt = 'ONGOING';
  else if dsdecod = 'COMPLETED' then eosstt = 'COMPLETED';
  else if dsdecod = 'SCREEN FAILURE' then eosstt = '';
  else eosstt = 'DISCONTINUED';
  if dsdecod not in ('COMPLETED', 'SCREEN FAILURE') then dcsreas = dsdecod;

  if length(dthdtc) = 10 then dthdt = input(dthdtc, yymmdd10.);

  saffl = ifc(any_valid_dose = 1, 'Y', 'N');
  ittfl = ifc(armcd = 'Scrnfail', 'N', 'Y');

  if missing(age) then call missing(agegr1, agegr1n);
  else if age < 65 then do; agegr1 = '<65';   agegr1n = 1; end;
  else if age <= 80 then do; agegr1 = '65-80'; agegr1n = 2; end;
  else do; agegr1 = '>80'; agegr1n = 3; end;
run;

%apply_spec(ADSL, adsl_build)
%write_xpt(ADSL, adam)
