/* TC-101 ADaM ADVS (Vital Signs Analysis Dataset, BDS), SAS
   Input : sdtm/data/sas/vs.xpt, adam/data/sas/adsl.xpt
   Output: adam/data/sas/advs.xpt

   Parameters: SYSBP, DIABP, PULSE. Baseline is the last non-missing value on
   or before the first dose, per parameter and time point. Change from
   baseline is derived for the scheduled post-baseline visits (Week 2-26). */

%include "&root/common/setup.sas";

%read_xpt(VS, sdtm, out=vs)
%read_xpt(ADSL, adam, out=adsl)

data advs1;
  merge vs(in=invs where=(vstestcd in ('SYSBP', 'DIABP', 'PULSE')))
        adsl(keep=usubjid trtsdt trtedt trt01p trt01pn trt01a trt01an saffl);
  by usubjid;
  if invs;
  length paramcd $8 param $40 trtp trta $40 avisit $20 atpt $40;
  select (vstestcd);
    when ('SYSBP') do; paramcd = 'SYSBP'; param = 'Systolic Blood Pressure (mmHg)';  paramn = 1; end;
    when ('DIABP') do; paramcd = 'DIABP'; param = 'Diastolic Blood Pressure (mmHg)'; paramn = 2; end;
    when ('PULSE') do; paramcd = 'PULSE'; param = 'Pulse Rate (beats/min)';          paramn = 3; end;
  end;
  trtp = trt01p; trtpn = trt01pn;
  trta = trt01a; trtan = trt01an;
  if length(vsdtc) = 10 then adt = input(vsdtc, yymmdd10.);
  if nmiss(adt, trtsdt) = 0 then do;
    if adt >= trtsdt then ady = adt - trtsdt + 1;
    else ady = adt - trtsdt;
  end;
  aval  = vsstresn;
  atpt  = vstpt;
  atptn = vstptnum;
  if visit = 'BASELINE' then do; avisit = 'Baseline'; avisitn = 0; end;
  else if prxmatch('/^WEEK \d+$/', strip(visit)) then do;
    avisit  = tranwrd(visit, 'WEEK', 'Week');
    avisitn = input(scan(visit, 2, ' '), best32.);
  end;
  /* records that can be baseline: on or before the first dose */
  _base_ok = (not missing(aval) and not missing(adt) and not missing(trtsdt) and adt <= trtsdt);
run;

/* ABLFL: the last eligible record per subject, parameter and time point. */
proc sort data=advs1; by usubjid paramcd atpt _base_ok adt vsseq; run;

data advs2;
  set advs1;
  by usubjid paramcd atpt _base_ok adt vsseq;
  length ablfl $1;
  if _base_ok and last._base_ok then ablfl = 'Y';
run;

proc sql;
  create table advs3 as
  select a.*, b.aval as base
  from advs2 a left join advs2(where=(ablfl = 'Y')) b
    on a.usubjid = b.usubjid and a.paramcd = b.paramcd and a.atpt = b.atpt;
quit;

data advs4;
  set advs3;
  if avisitn > 0 then do;
    if nmiss(aval, base) = 0 then chg = aval - base;
    if nmiss(aval, base) = 0 and base ne 0 then pchg = (aval - base) / abs(base) * 100;
  end;
run;

/* ASEQ: order by parameter and the SDTM sequence number. */
proc sort data=advs4; by usubjid paramn vsseq; run;

data advs5;
  set advs4;
  by usubjid;
  if first.usubjid then aseq = 0;
  aseq + 1;
run;

%apply_spec(ADVS, advs5)
%write_xpt(ADVS, adam)
