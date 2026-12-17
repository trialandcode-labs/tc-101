/* TC-101 SDTM DS (Disposition), SAS
   Input : raw/ds.csv, metadata/sdtm_ct.csv, sdtm/data/sas/dm.xpt
   Output: sdtm/data/sas/ds.xpt */

%include "&root/common/setup.sas";

%read_raw(ds)
%read_xpt(DM, sdtm, out=dm)

/* One raw row can hold a disposition event or milestone (IT_DSTERM) and,
   in other rows, another event written in the free-text field (OTHERSP). */
data ds_map;
  set raw_ds;
  %ct_hash
  length studyid $8 domain $2 usubjid $11 dsterm dsdecod $100 dscat $20 visit _visitnum $40
         dsdtc $16 dsstdtc $10;
  studyid = "&studyid";
  domain  = "DS";
  usubjid = cats("01-", patnum);
  %ct(visit, VISIT, instance)
  %ct(_visitnum, VISITNUM, instance)
  visitnum = input(_visitnum, best32.);
  dsdtc = %iso_mdy(dsdtcol);
  if dsdtc ne '' and dstmcol ne '' then dsdtc = cats(dsdtc, 'T', dstmcol);
  dsstdtc = %iso_mdy(it_dsstdat);
  if it_dsterm ne '' then do;
    dsterm = it_dsterm;
    if it_dsdecod = 'Randomized' then do;
      %ct(dsdecod, C114118, it_dsdecod)
      dscat = 'PROTOCOL MILESTONE';
    end;
    else do;
      %ct(dsdecod, C66727, it_dsdecod)
      dscat = 'DISPOSITION EVENT';
    end;
    output;
  end;
  if othersp ne '' then do;
    dsterm  = othersp;
    dsdecod = upcase(othersp);
    dscat   = 'OTHER EVENT';
    output;
  end;
  drop _visitnum;
run;

/* DSSEQ: order by subject, start date, category, decode and term. */
proc sort data=ds_map; by usubjid dsstdtc dscat dsdecod dsterm; run;

data ds_seq;
  merge ds_map(in=inds) dm(keep=usubjid rfxstdtc);
  by usubjid;
  if inds;
  if first.usubjid then dsseq = 0;
  dsseq + 1;
  %study_day(dsstdtc, rfxstdtc, dsstdy)
run;

%apply_spec(DS, ds_seq)
%write_xpt(DS, sdtm)
