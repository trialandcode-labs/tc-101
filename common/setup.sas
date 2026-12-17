/* TC-101 shared SAS setup, included at the top of every SAS program.
   &root is the tc101 folder; run_all.sas sets it before including this. */

options nocenter nodate nonumber linesize=200 pagesize=max
        mergenoby=error varinitchk=error dkricond=error dkrocond=error
        validvarname=v7 nofmterr;

%let studyid = TC-101;

/* Create a folder (and its parents) if it does not exist yet. */
%macro mkdir(path);
  %local i part sofar;
  %let sofar = %scan(&path, 1, /);
  %do i = 2 %to %sysfunc(countw(&path, /));
    %let part = %scan(&path, &i, /);
    %let sofar = &sofar/&part;
    %if not %sysfunc(fileexist(&sofar)) %then
      %let part = %sysfunc(dcreate(&part, %substr(&sofar, 1, %eval(%length(&sofar) - %length(&part) - 1))));
  %end;
%mend mkdir;

/* Read a raw CSV: every column as character, empty means missing. */
%macro read_raw(name, out=raw_&name);
  %local vars;
  data _null_;
    infile "&root/raw/&name..csv" obs=1 lrecl=32767 truncover;
    input header $32767.;
    call symputx('vars', translate(header, ' ', ','), 'L');
  run;
  data &out;
    infile "&root/raw/&name..csv" dsd firstobs=2 lrecl=32767 truncover;
    length &vars $200;
    input (&vars) (:$200.);
  run;
%mend read_raw;

/* Study controlled terminology, shared with R. A raw value is looked up
   first as the submission value, then as the collected value, then as a
   synonym; the first match wins. No match: the raw value in upper case. */
%macro ct_load;
  data _ct_long;
    infile "&root/metadata/sdtm_ct.csv" dsd firstobs=2 lrecl=2000 truncover;
    length codelist_code term_code term_value collected_value term_preferred_term term_synonyms
           ct_from ct_to $200;
    input codelist_code term_code term_value collected_value term_preferred_term term_synonyms;
    ct_row = _n_;
    ct_to = strip(term_value);
    if term_value ne '' then do; ct_prio = 1; ct_from = strip(term_value); output; end;
    if collected_value ne '' then do; ct_prio = 2; ct_from = strip(collected_value); output; end;
    if term_synonyms ne '' then do _i = 1 to countw(term_synonyms, ';');
      ct_prio = 3; ct_from = strip(scan(term_synonyms, _i, ';'));
      if ct_from ne '' then output;
    end;
    keep codelist_code ct_from ct_to ct_prio ct_row;
  run;
  proc sort data=_ct_long; by codelist_code ct_from ct_prio ct_row; run;
  data ct_map;
    set _ct_long;
    by codelist_code ct_from;
    if first.ct_from;
    keep codelist_code ct_from ct_to;
  run;
%mend ct_load;

/* Put in a DATA step once, before any %ct() call. */
%macro ct_hash;
  if 0 then set ct_map;
  if _n_ = 1 then do;
    declare hash _ct(dataset: 'ct_map');
    _ct.defineKey('codelist_code', 'ct_from');
    _ct.defineData('ct_to');
    _ct.defineDone();
  end;
  drop codelist_code ct_from ct_to;
%mend ct_hash;

/* target = controlled term for the raw value (blank stays blank). */
%macro ct(target, codelist, raw);
  if missing(&raw) then call missing(&target);
  else do;
    codelist_code = "&codelist";
    ct_from = &raw;
    if _ct.find() = 0 then &target = ct_to;
    else &target = upcase(&raw);
  end;
%mend ct;

/* target = controlled term for a fixed value, where the raw value exists. */
%macro ct_fixed(target, codelist, value, raw);
  if missing(&raw) then call missing(&target);
  else do;
    codelist_code = "&codelist";
    ct_from = "&value";
    if _ct.find() = 0 then &target = ct_to;
    else &target = upcase("&value");
  end;
%mend ct_fixed;

/* ISO 8601 text from raw dates. A year on its own stays a partial date. */
%macro iso_mdy(raw);   /* 01/03/2014 or 01-03-2014, or 2013 */
  ifc(prxmatch('/^\d\d[\/-]\d\d[\/-]\d{4}$/', strip(&raw)), put(input(&raw, ?? mmddyy10.), yymmdd10.),
      ifc(prxmatch('/^\d{4}$/', strip(&raw)), strip(&raw), ''))
%mend iso_mdy;

%macro iso_dmy(raw);   /* 02-Jan-2014 */
  ifc(prxmatch('/^\d\d-[A-Za-z]{3}-\d{4}$/', strip(&raw)), put(input(&raw, ?? date11.), yymmdd10.), '')
%mend iso_dmy;

/* Study day: the day of the reference date is day 1, the day before is -1. */
%macro study_day(dtc, ref, dy);
  if length(&dtc) >= 10 and length(&ref) >= 10 then do;
    _dy_t = input(substr(&dtc, 1, 10), yymmdd10.);
    _dy_r = input(substr(&ref, 1, 10), yymmdd10.);
    if _dy_t >= _dy_r then &dy = _dy_t - _dy_r + 1;
    else &dy = _dy_t - _dy_r;
  end;
  else &dy = .;
  drop _dy_t _dy_r;
%mend study_day;

/* Dataset specification, shared with R: order, label, type, length. */
%macro spec_load;
  data spec;
    infile "&root/metadata/tc101_spec.csv" dsd firstobs=2 lrecl=1000 truncover;
    length dataset $8 order 8 variable $8 label $40 type $4 length 8 format $10;
    input dataset order variable label type length format;
  run;
%mend spec_load;

/* Keep and order the variables, set labels, lengths and date formats
   (format and informat, as haven writes them).
   Stops if a variable is missing or a value is longer than the spec. */
%macro apply_spec(ds, in);
  %local attrs renames assigns checks;
  proc sql noprint;
    select catx(' ', variable, ifc(type = 'Char', cats('length=$', length), 'length=8'),
                cats('label="', label, '"'), ifc(format ne '', catx(' ', cats('format=', format), cats('informat=', format)), '')),
           cats(variable, '=_s', order),
           cats(variable, '=_s', order, ';'),
           ifc(type = 'Char', cats('if length(_s', order, ') > ', length,
               ' then do; put "ERR" "OR: ', "&ds..", variable, ' longer than spec"; abort cancel; end;'), '')
      into :attrs separated by ' ', :renames separated by ' ',
           :assigns separated by ' ', :checks separated by ' '
      from spec where dataset = "&ds" order by order;
  quit;
  data &ds;
    attrib &attrs;
    set &in(rename=(&renames));
    &checks
    &assigns
    keep %sysfunc(prxchange(s/=_s\d+//, -1, &renames));
  run;
%mend apply_spec;

/* Write SAS transport (v5) and read it straight back: the copy on disk
   must match the dataset exactly. */
%macro write_xpt(ds, layer);
  %local file rc;
  %mkdir(&root/&layer/data/sas)
  %let file = &root/&layer/data/sas/%lowcase(&ds).xpt;
  libname _xpt xport "&file";
  proc copy in=work out=_xpt memtype=data; select &ds; run;
  libname _xpt clear;
  libname _xpt xport "&file" access=readonly;
  proc compare base=work.&ds compare=_xpt.&ds noprint; run;
  %let rc = &sysinfo;
  libname _xpt clear;
  %if &rc ne 0 %then %put ERR%str(OR): &ds read back from &file differs (sysinfo=&rc).;
  %else %put NOTE: &ds written to &file and read back identical.;
%mend write_xpt;

/* Read a TC-101 transport file into WORK. */
%macro read_xpt(ds, layer, side=sas, out=&ds);
  libname _xpt xport "&root/&layer/data/&side/%lowcase(&ds).xpt" access=readonly;
  data &out; set _xpt.&ds; run;
  libname _xpt clear;
%mend read_xpt;

%spec_load
%ct_load
