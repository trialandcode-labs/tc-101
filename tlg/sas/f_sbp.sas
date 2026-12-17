/* TC-101 Figure 14.2.1 Mean change from baseline in systolic blood pressure
   (supine, after lying down for 5 minutes) by visit and arm, safety population.
   SAS, PROC SGPLOT.
   Input : adam/data/sas/advs.xpt
   Output: output/figures/f_sbp_sas.png, and the plotted numbers
           (output/figures/f_sbp_data_sas.xpt) for the SAS-vs-R compare */

%include "&root/common/setup.sas";
%mkdir(&root/output/figures)

%read_xpt(ADVS, adam, out=advs)

proc means data=advs noprint nway;
  where saffl = 'Y' and paramcd = 'SYSBP' and atpt = 'AFTER LYING DOWN FOR 5 MINUTES'
        and avisitn > 0 and not missing(chg);
  class trta trtan avisitn avisit;
  var chg;
  output out=plot_data(drop=_type_ _freq_) n=n mean=mean;
run;

proc sort data=plot_data; by trtan avisitn; run;

libname _fig xport "&root/output/figures/f_sbp_data_sas.xpt";
data _fig.fsbp;
  retain trta trtan avisitn avisit n mean;
  set plot_data;
  attrib _all_ label='';
run;
libname _fig clear;

ods listing gpath="&root/output/figures" image_dpi=150;
ods graphics on / reset=index imagename="f_sbp_sas" imagefmt=png width=10.67in height=6.67in;
title1 "Systolic blood pressure, supine: mean change from baseline";
title2 "Safety population, Study TC-101";
proc sgplot data=plot_data;
  styleattrs datacontrastcolors=(cx1b6ca8 cxe08e0b cx2a9d5c);
  series x=avisitn y=mean / group=trta markers markerattrs=(symbol=circlefilled) lineattrs=(thickness=2 pattern=solid);
  refline 0 / axis=y lineattrs=(color=grey pattern=dash);
  xaxis label="Week" values=(2 4 6 8 12 16 20 24 26);
  yaxis label="Mean change from baseline (mmHg)";
  keylegend / title="" location=inside position=bottomleft;
run;
title;
ods graphics off;
