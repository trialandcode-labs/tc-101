/* TC-101 SDTM VS (Vital Signs), SAS
   Input : raw/vs.csv, metadata/sdtm_ct.csv, sdtm/data/sas/dm.xpt
   Output: sdtm/data/sas/vs.xpt

   Tests: SYSBP, DIABP, PULSE (as collected), HEIGHT (in -> cm) and
   WEIGHT (lb -> kg). Temperature is left out: the source mixes Celsius and
   Fahrenheit readings without a unit, and no episode needs it. */

%include "&root/common/setup.sas";

%read_raw(vs)
%read_xpt(DM, sdtm, out=dm)

/* One output row per test that has a value on the raw row. */
%macro vs_test(raw, testcd, test, orresu);
  if not missing(&raw) then do;
    %ct_fixed(vstestcd, C66741, &testcd, &raw)
    %ct_fixed(vstest,   C67153, &test, &raw)
    vsorres = &raw;
    %ct_fixed(vsorresu, C66770, &orresu, &raw)
    output;
  end;
%mend vs_test;

data vs_map;
  set raw_vs;
  %ct_hash
  length studyid $8 domain $2 usubjid $11 vstestcd $8 vstest $40 vsorres $20 vsorresu $10
         vspos $10 vstpt _vstptnum visit _visitnum $40 vsdtc $10;
  studyid  = "&studyid";
  domain   = "VS";
  usubjid  = cats("01-", patnum);
  %ct(vspos,     C71148,   subpos)
  %ct(vstpt,     TPT,      tmptc)
  %ct(_vstptnum, TPTNUM,   tmptc)
  %ct(visit,     VISIT,    instance)
  %ct(_visitnum, VISITNUM, instance)
  vstptnum = input(_vstptnum, best32.);
  visitnum = input(_visitnum, best32.);
  vsdtc    = %iso_dmy(vtld);
  %vs_test(sys_bp,            SYSBP,  Systolic Blood Pressure,  mmHg)
  %vs_test(dia_bp,            DIABP,  Diastolic Blood Pressure, mmHg)
  %vs_test(pulse,             PULSE,  Pulse Rate,               beats/min)
  %vs_test(it_height_vsorres, HEIGHT, Height,                   in)
  %vs_test(it_weight,         WEIGHT, Weight,                   LB)
  drop _vstptnum _visitnum;
run;

/* Standard units: height in cm and weight in kg, rounded to 2 decimals.
   Nine heights in the source are already in centimetres (148.0 "in" would be
   3.8 m), so a height of 100 or more is taken as cm and is not converted. */
data vs_std;
  set vs_map;
  length vsstresc $20 vsstresu $10;
  select (vstestcd);
    when ('HEIGHT') do;
      if input(vsorres, best32.) >= 100 then do;
        vsorresu = 'cm';
        vsstresn = round(input(vsorres, best32.), 0.01);
      end;
      else vsstresn = round(input(vsorres, best32.) * 2.54, 0.01);
      vsstresc = strip(put(vsstresn, 12.2));
      vsstresu = 'cm';
    end;
    when ('WEIGHT') do;
      vsstresn = round(input(vsorres, best32.) / 2.20462, 0.01);
      vsstresc = strip(put(vsstresn, 12.2));
      vsstresu = 'kg';
    end;
    otherwise do;
      vsstresn = input(vsorres, best32.);
      vsstresc = strip(put(vsstresn, best12.));
      vsstresu = vsorresu;
    end;
  end;
  /* R puts a missing time point last; SAS would put it first */
  _tpt_missing = missing(vstptnum);
run;

/* VSSEQ: order by subject, test, visit and time point. */
proc sort data=vs_std; by usubjid vstestcd visitnum _tpt_missing vstptnum; run;

data vs_seq;
  merge vs_std(in=invs) dm(keep=usubjid rfxstdtc);
  by usubjid;
  if invs;
  if first.usubjid then vsseq = 0;
  vsseq + 1;
  %study_day(vsdtc, rfxstdtc, vsdy)
  drop _tpt_missing;
run;

%apply_spec(VS, vs_seq)
%write_xpt(VS, sdtm)
