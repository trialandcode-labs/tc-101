/* TC-101 SDTM AE (Adverse Events), SAS
   Input : raw/ae.csv, metadata/sdtm_ct.csv, sdtm/data/sas/dm.xpt
   Output: sdtm/data/sas/ae.xpt */

%include "&root/common/setup.sas";

%read_raw(ae)
%read_xpt(DM, sdtm, out=dm)

data ae_map;
  set raw_ae;
  %ct_hash
  length studyid $8 domain $2 usubjid $11 aeterm $100
         aeout aesev aeser aerel aescan_ aescong aesdisab aesdth aeshosp aeslife aesod_ $30
         aeacn $30 aedtc aestdtc aeendtc $10;
  studyid = "&studyid";
  domain  = "AE";
  usubjid = cats("01-", patnum);
  aeterm  = upcase(it_aeterm);
  %ct(aeout,    C66768, aeoutcome)
  %ct(aesev,    C66769, it_aesev)
  %ct(aeser,    C66742, it_aeser)
  %ct(aerel,    AEREL,  it_aerel)
  %ct(aescan_,  C66742, aescan)
  %ct(aescong,  C66742, aescno)
  %ct(aesdisab, C66742, aedis)
  %ct(aesdth,   C66742, it_aesdth)
  %ct(aeshosp,  C66742, it_aeshosp)
  %ct(aeslife,  C66742, it_aeslife)
  %ct(aesod_,   C66742, aesod)
  aeacn    = it_aeacn;
  aedtc    = %iso_mdy(aedtcol);
  aestdtc  = %iso_mdy(it_aestdat);
  aeendtc  = %iso_mdy(it_aeendat);
  /* coded terms come straight from the raw file (already MedDRA-coded) */
  aelltcd_  = input(aelltcd, best32.);
  aeptcd_   = input(aeptcd, best32.);
  aehltcd_  = input(aehltcd, best32.);
  aehlgtcd_ = input(aehlgtcd, best32.);
  aebdsycd_ = input(aebdsycd, best32.);
  aesoccd_  = input(aesoccd, best32.);
  drop aescan aesod aelltcd aeptcd aehltcd aehlgtcd aebdsycd aesoccd;
  rename aescan_ = aescan aesod_ = aesod
         aelltcd_ = aelltcd aeptcd_ = aeptcd aehltcd_ = aehltcd aehlgtcd_ = aehlgtcd
         aebdsycd_ = aebdsycd aesoccd_ = aesoccd;
run;

/* AESEQ: order by subject and term (ties keep the raw order). */
proc sort data=ae_map; by usubjid aeterm; run;

data ae_seq;
  merge ae_map(in=inae) dm(keep=usubjid rfxstdtc);
  by usubjid;
  if inae;
  if first.usubjid then aeseq = 0;
  aeseq + 1;
  %study_day(aestdtc, rfxstdtc, aestdy)
  %study_day(aeendtc, rfxstdtc, aeendy)
run;

proc sort data=ae_seq; by usubjid aeseq; run;

%apply_spec(AE, ae_seq)
%write_xpt(AE, sdtm)
