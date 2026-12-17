/* TC-101 SDTM DM (Demographics), SAS
   Input : raw/dm.csv, raw/ec.csv, raw/ds.csv, metadata/sdtm_ct.csv
   Output: sdtm/data/sas/dm.xpt */

%include "&root/common/setup.sas";

%read_raw(dm)
%read_raw(ec)
%read_raw(ds)

/* Reference dates, one row per patient (TC-101 spec):
   RFSTDTC/RFXSTDTC first EC start, RFENDTC/RFXENDTC last EC end,
   RFICDTC informed consent, RFPENDTC last DS collection date/time,
   DTHDTC death date. ISO 8601 text sorts in date order. */
data ec_dates;
  set raw_ec;
  length exst exen $10;
  exst = %iso_dmy(it_ecstdat);
  exen = %iso_dmy(it_ecendat);
run;

data ds_dates;
  set raw_ds;
  length dsdtc $16 dthdtc $10;
  dsdtc = %iso_mdy(dsdtcol);
  if dsdtc ne '' and dstmcol ne '' then dsdtc = cats(dsdtc, 'T', dstmcol);
  dthdtc = %iso_mdy(deathdt);
run;

proc sql;
  create table ref_dates as
  select d.patnum,
         (select min(exst) from ec_dates e where e.patnum = d.patnum and e.exst ne '') as rfstdtc length=10,
         (select max(exen) from ec_dates e where e.patnum = d.patnum and e.exen ne '') as rfendtc length=10,
         (select max(dsdtc) from ds_dates s where s.patnum = d.patnum and s.dsdtc ne '') as rfpendtc length=16,
         (select min(dthdtc) from ds_dates s where s.patnum = d.patnum and s.dthdtc ne '') as dthdtc length=10
  from raw_dm d;
quit;

proc sort data=raw_dm; by patnum; run;
proc sort data=ref_dates; by patnum; run;

data dm_build;
  merge raw_dm ref_dates;
  by patnum;
  %ct_hash
  length studyid $8 domain $2 usubjid $11 subjid $4 siteid $3 ageu $5 sex $1 ethnic $25 race $40
         arm actarm $40 armcd actarmcd $8 dmdtc rficdtc rfxstdtc rfxendtc $10 dthfl $1;
  studyid  = "&studyid";
  domain   = "DM";
  usubjid  = cats("01-", patnum);
  subjid   = substr(patnum, 5, 4);
  siteid   = substr(patnum, 1, 3);
  age      = input(it_age, best32.);
  %ct_fixed(ageu, C66781, Year, it_age)
  %ct(sex, C66731, it_sex)
  %ct(ethnic, C66790, it_ethnic)
  %ct(race, C74457, it_race)
  %ct(arm, ARM, planned_arm)
  armcd    = planned_armcd;
  %ct(actarm, ARM, actual_arm)
  actarmcd = actual_armcd;
  dmdtc    = %iso_mdy(col_dt);
  rficdtc  = %iso_mdy(ic_dt);
  rfxstdtc = rfstdtc;
  rfxendtc = rfendtc;
  if dthdtc ne '' then dthfl = "Y";
  %study_day(dmdtc, rfxstdtc, dmdy)
run;

proc sort data=dm_build; by usubjid; run;

%apply_spec(DM, dm_build)
%write_xpt(DM, sdtm)
