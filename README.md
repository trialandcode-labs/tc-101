# TC-101: the study behind *SAS to R: Clinical Edition*

Code for the YouTube series *SAS to R: Clinical Edition* on [Trial & Code](https://www.youtube.com/@trial-code).

TC-101 is a **fictitious study** built from public data. Every episode of the series shows code from
here, and every program exists twice, in SAS and in R. Both versions have been run and compared, so an
episode only shows code that has already run.

## Data source and credit

- **Raw data:** the CDISC pilot study (CDISCPILOT01), as raw EDC exports in the R package
  [`pharmaverseraw`](https://github.com/pharmaverse/pharmaverseraw) 0.1.1, by the
  [pharmaverse](https://pharmaverse.org) community. It is public example data, not data from a real
  company study.
- **Relabelled:** the study is called TC-101 everywhere (`STUDYID = "TC-101"`, also in the raw files).
  Subject IDs, dates and values are the pilot's.
- **Controlled terminology:** `metadata/sdtm_ct.csv` is `metadata/sdtm_ct.csv` from
  [pharmaverse/examples](https://github.com/pharmaverse/examples) (Apache License 2.0), with TC-101
  additions: the `ARM` values Placebo and Screen Failure, the unscheduled visits, synonyms for the
  collected spellings (Completed, Screen Failure, Lost to Follow-Up, Study Terminated by Sponsor,
  patch, Transdermal, Ambul Ecg Removal) and the randomization milestone codelist C114118.
- **Compared with:** `pharmaversesdtm` 1.5.0 and `pharmaverseadam` 1.4.0, the pharmaverse SDTM and ADaM
  versions of the same pilot data.

## Layout

| Path | What | In git |
| --- | --- | --- |
| `raw/export_raw.R` | writes `raw/ae.csv`, `dm.csv`, `ds.csv`, `ec.csv`, `vs.csv` from pharmaverseraw | program yes, CSVs no |
| `metadata/` | `tc101_spec.csv` (every SDTM/ADaM variable: order, label, type, length, format) and `sdtm_ct.csv`, read by both languages | yes |
| `common/setup.sas`, `common/setup.R` | shared helpers: read raw, terminology lookup, spec, XPT write with read-back check | yes |
| `sdtm/{sas,r}/` | DM, AE, DS, EX (from EC), VS | yes |
| `adam/{sas,r}/` | ADSL, ADVS, ADAE | yes |
| `tlg/{sas,r}/` | `t_dm` demographics table, `t_ae` AE table (RTF), `f_sbp` SBP figure | yes |
| `compare/{sas,r}/` | SAS-vs-R compares, pharmaverse compare, rounding demo, clean-rerun check, report | yes |
| `compare/pharmaverse_notes.csv` | the explanation for every difference from pharmaverse | yes |
| `sdtm/data/{sas,r}/`, `adam/data/{sas,r}/` | the datasets as SAS transport (XPT v5) files | no |
| `output/tables/`, `output/figures/` | tables (RTF, HTML), figures (PNG), displayed numbers (XPT) | no |
| `output/logs/` | one SAS log and listing per program (`sas/`), one logrx log per R program (`r/`) | no |
| `output/compare/` | `README.md` (the compare report), `pharmaverse.md`, diffdf and PROC COMPARE output | no |
| `run_all.sas`, `run_all.R`, `rebuild.ps1` | rebuild everything | yes |
| `tests/test_logscan_gate.ps1` | negative tests for the SAS log gate in `rebuild.ps1` | yes |

`raw/*.csv`, `*/data/` and `output/` are gitignored: they are rebuilt from pharmaverseraw.

## Rebuild

```powershell
.\rebuild.ps1            # clean, then R side, SAS side + PROC COMPARE, R compare + report, log scans
.\rebuild.ps1 -Verify    # the same, and check that the clean rebuild reproduces the previous one
.\rebuild.ps1 -LogscanOnly   # only the SAS log gate, on the logs already in output/logs
```

The steps it runs, which also work on their own:

1. `Rscript run_all.R` writes the raw CSVs and builds the R side. Every program runs through
   `logrx::axecute()`; the run stops if a log has anything under Errors or Warnings. Package versions
   are checked against the series pins first.
2. `sas.exe -sysin <path>\run_all.sas -log <path>\output\logs\run_all_sas.log` (PC SAS 9.4, batch)
   builds the SAS side, each program with its own log, and then PROC COMPAREs every dataset, table
   and figure with the R side. `-sysparm "sdtm/sas/dm.sas"` runs single programs.
3. `Rscript run_all.R compare` runs diffdf on the same pairs, checks that both AE table RTFs show
   every row (`compare/r/check_rtf_ae.R`) and writes `output/compare/README.md`.
4. `py -m saskit logscan` on every SAS log: no errors, warnings or other findings (uninitialized
   variables, conversions, merge notes) allowed. Every log `run_all.sas` writes must be there, and the
   gate fails if the scanner cannot run, exits nonzero or returns JSON without counts;
   `tests/test_logscan_gate.ps1` proves each of those cases fails. `saskit` is our own SAS log
   scanner and is not published, so without it step 4 fails; steps 1 to 3 run without it, and you can
   read the SAS logs in `output/logs/sas/` yourself.

Versions (series pins): R 4.6.0, SAS 9.4 (PC, batch), dplyr 1.2.1, tidyr 1.3.2, haven 2.5.5,
labelled 2.16.1, pharmaverseraw 0.1.1, pharmaversesdtm 1.5.0, pharmaverseadam 1.4.0, sdtm.oak 0.2.0,
admiral 1.5.0, gtsummary 2.6.1, reporter 1.5.0, diffdf 1.1.2, logrx 0.4.0. Base R graphics draw the
R figure (ggplot2 is not in the pinned set).

## What is tested

- **Read-back:** each SDTM and ADaM dataset is written as XPT and read straight back in the same
  program (SAS: PROC COMPARE against the XPORT copy; R: values, labels and dates against
  `haven::read_xpt()`).
- **SAS = R:** every dataset, every displayed cell of both tables, every plotted number and the rounding
  demo, compared in both languages (diffdf and PROC COMPARE). SDTM and ADaM match on values, names,
  types, lengths, labels and formats.
- **Rendered AE table:** both RTFs (SAS PROC REPORT, R reporter) must show every row, the any-TEAE
  row, each SOC and each PT, in order, with its label and all four treatment columns in one table row
  (`output/compare/rtf_ae_check.csv`).
- **pharmaverse:** every dataset against pharmaversesdtm/pharmaverseadam; each difference is listed in
  `output/compare/pharmaverse.md` with its explanation, and the compare fails on an unexplained one.
- **Clean rerun:** `rebuild.ps1 -Verify` deletes everything built and checks that the rebuild gives
  identical datasets, cells and figure numbers.
- **Logs:** logrx logs without errors or warnings; saskit logscan clean on every SAS log.

## Episode to artifact

| Ep | Topic | SAS | R |
| --- | --- | --- | --- |
| 2 | Dates, formats, labels, XPT | `common/setup.sas` (`%iso_mdy`, `%apply_spec`, `%write_xpt`: XPORT with read-back), `adam/sas/adsl.sas` (DATE9. dates) | `common/setup.R` (`apply_spec()`, `write_xpt_checked()`: haven with labels, widths, `DATE9`, read-back), factors in `tlg/r/t_dm.R` |
| 3 | Raw to SDTM DM and AE | `sdtm/sas/dm.sas`, `sdtm/sas/ae.sas` | `sdtm/r/dm.R`, `sdtm/r/ae.R` (sdtm.oak); compare with pharmaversesdtm in `output/compare/pharmaverse.md` |
| 4 | ADSL | `adam/sas/adsl.sas` | `adam/r/adsl.R` (admiral) |
| 5 | ADVS (BDS) | `adam/sas/advs.sas` | `adam/r/advs.R` (admiral: baseline, change, percent change) |
| 6 | ADAE (OCCDS) | `adam/sas/adae.sas` | `adam/r/adae.R` (admiral: date imputation, TRTEMFL, occurrence flags) |
| 7 | Demographics table | `tlg/sas/t_dm.sas` (PROC MEANS + PROC REPORT) | `tlg/r/t_dm.R` (gtsummary) |
| 8 | AE table as RTF | `tlg/sas/t_ae.sas` (PROC REPORT + ODS RTF) | `tlg/r/t_ae.R` (reporter) |
| 9 | Double programming | `compare/sas/compare_sas_r.sas` (PROC COMPARE), `compare/sas/round_demo.sas` | `compare/r/compare_sas_r.R` (diffdf), `compare/r/round_demo.R` |

The figure (`tlg/{sas,r}/f_sbp`: mean change from baseline in supine systolic blood pressure by visit
and arm) is available to any episode.

**Rounding demo (Ep 9):** the median change from baseline in supine SBP at Week 4, Xanomeline High
Dose, is exactly -6.5. R `round(-6.5)` gives -6 (half to even), SAS `ROUND(-6.5)` gives -7 (half away
from zero). Both programs test this; the tables avoid the mismatch by rounding the SAS way in R too.

## TC-101 specification in short

Full variable list, labels and lengths: `metadata/tc101_spec.csv`.

- **DM:** reference start/end = first EC start / last EC end (RFSTDTC = RFXSTDTC, RFENDTC = RFXENDTC);
  RFICDTC from the consent date; RFPENDTC = last DS collection date/time; DTHDTC from the DS death date.
- **AE:** terms upper-cased, MedDRA codes as delivered; a start date of only a year stays partial;
  AESEQ by subject and term.
- **DS:** randomization (PROTOCOL MILESTONE), disposition events, and other events from the free-text
  field (OTHER EVENT); DSSEQ by subject, start date, category, decode, term.
- **EX:** from EC; EXSEQ by subject and start date.
- **VS:** SYSBP, DIABP, PULSE, HEIGHT (in to cm), WEIGHT (lb to kg, /2.20462), 2 decimals. Temperature is
  left out (the source mixes Celsius and Fahrenheit without a unit). Heights of 100 or more are
  already cm in the source (9 records) and are not converted. One weight (01-706-1041, Week 26, 55.5)
  was recorded in kg in the pilot but carries no unit in the raw file; it is converted like the others
  and listed in the pharmaverse compare.
- **ADSL:** TRT01P/TRT01A from ARM/ACTARM (0, 54, 81 mg); TRTSDT/TRTEDT from the first/last valid dose
  (active, or placebo); RANDDT; EOSSTT/EOSDT/DCSREAS from the disposition event; SAFFL (any valid dose),
  ITTFL (randomized); AGEGR1 <65, 65-80, >80.
- **ADVS:** SYSBP, DIABP, PULSE; baseline = last non-missing value on or before TRTSDT per parameter
  and time point; CHG and PCHG for Week 2 to Week 26.
- **ADAE:** a year-only start date is imputed to 1 January (ASTDTF = M); TRTEMFL from first dose to last
  dose + 30 days (or no start date); first-occurrence flags per subject, SOC and preferred term.
- **Tables:** safety population by actual treatment. Percentages and statistics round halves away from
  zero in both languages.

## Licence

The code is MIT-licensed (see `LICENSE`). `metadata/sdtm_ct.csv` is based on pharmaverse/examples
(Apache License 2.0). The data comes from the pharmaverse packages named above and is not included here.
