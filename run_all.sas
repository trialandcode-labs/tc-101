/* TC-101: rebuild the SAS side from raw/ in one go (PC SAS 9.4, batch).

     sas.exe -sysin "<path>\tc101\run_all.sas" -log "<path>\tc101\output\logs\run_all_sas.log" -nosplash

   Each program gets its own log and listing in output/logs/sas/.
   -sysparm "sdtm/sas/dm.sas" runs just the programs listed (space separated).
   The last step compares every SAS dataset and table with the R side
   (PROC COMPARE); it needs run_all.R to have run first. */

%let root = %sysfunc(translate(%sysfunc(getoption(sysin)), /, \));
%let root = %substr(&root, 1, %eval(%sysfunc(find(&root, /, -%length(&root))) - 1));
%put NOTE: TC-101 root is &root;

%include "&root/common/setup.sas";
%mkdir(&root/output/logs/sas)

%macro run_prog(prog);
  %local name;
  %let name = %sysfunc(translate(%scan(&prog, 1, .), _, /));
  %put NOTE: running &prog (log: output/logs/sas/&name..log);
  %global current_lst;
  %let current_lst = &root/output/logs/sas/&name..lst;
  proc datasets lib=work kill nolist nowarn; quit;
  proc printto log="&root/output/logs/sas/&name..log" print="&current_lst" new; run;
  %include "&root/&prog";
  proc printto; run;
  /* an error in one program must not leave the next one in syntax-check mode */
  options obs=max replace nosyntaxcheck;
%mend run_prog;

%macro run_all;
  %local programs i;
  %let programs =
    sdtm/sas/dm.sas sdtm/sas/ae.sas sdtm/sas/ds.sas sdtm/sas/ex.sas sdtm/sas/vs.sas
    adam/sas/adsl.sas adam/sas/advs.sas adam/sas/adae.sas
    tlg/sas/t_dm.sas tlg/sas/t_ae.sas tlg/sas/f_sbp.sas
    compare/sas/round_demo.sas compare/sas/compare_sas_r.sas;
  %if %length(&sysparm) %then %let programs = &sysparm;
  %do i = 1 %to %sysfunc(countw(&programs, %str( )));
    %run_prog(%scan(&programs, &i, %str( )))
  %end;
%mend run_all;
%run_all
