/* TC-101 SDTM EX (Exposure), built from the EC raw file, SAS
   Input : raw/ec.csv, metadata/sdtm_ct.csv, sdtm/data/sas/dm.xpt
   Output: sdtm/data/sas/ex.xpt */

%include "&root/common/setup.sas";

%read_raw(ec)
%read_xpt(DM, sdtm, out=dm)

data ex_map;
  set raw_ec;
  %ct_hash
  length studyid $8 domain $2 usubjid $11 extrt $20 exdosu exdosfrm exdosfrq $10 exroute $20
         visit _visitnum $40 exstdtc exendtc $10;
  studyid  = "&studyid";
  domain   = "EX";
  usubjid  = cats("01-", patnum);
  extrt    = drugad;
  exdose   = input(it_ecdstxt, best32.);
  %ct(exdosu,   C71620, it_ecdosu)
  %ct(exdosfrm, C66726, dosfm)
  %ct(exdosfrq, C71113, dosfrq)
  %ct(exroute,  C66729, it_ecroute)
  %ct(visit,    VISIT,  visitname)
  %ct(_visitnum, VISITNUM, visitname)
  visitnum = input(_visitnum, best32.);
  exstdtc  = %iso_dmy(it_ecstdat);
  exendtc  = %iso_dmy(it_ecendat);
  drop _visitnum;
run;

/* EXSEQ: order by subject and start date. */
proc sort data=ex_map; by usubjid exstdtc; run;

data ex_seq;
  merge ex_map(in=inex) dm(keep=usubjid rfxstdtc);
  by usubjid;
  if inex;
  if first.usubjid then exseq = 0;
  exseq + 1;
  %study_day(exstdtc, rfxstdtc, exstdy)
  %study_day(exendtc, rfxstdtc, exendy)
run;

%apply_spec(EX, ex_seq)
%write_xpt(EX, sdtm)
