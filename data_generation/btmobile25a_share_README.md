# Data release — team size, speed, and impact of responses to focusing events

**Altmetric mention counts in this archive are SIMULATED, not real.** Response
speed and scholarly citations come from OpenAlex and reproduce the published
results exactly; news mentions and policy citations are synthetic and will not.
The real fitted results ship alongside, in `analysis_ready/exports/`, so the
numbers the manuscript reports stay checkable. `papers.Rds` carries an
`altmetric_source = "SIMULATED"` attribute and `load_papers()` warns on it.

Point `data_dir` at `analysis_ready/` and every script in the repository runs
unmodified. `MANIFEST.csv` lists each file with its size, MD5, and provenance.

The release also carries the raw draws behind the 2,134,638 non-event
comparison papers (random articles from the same journals and years as the event
papers) under `OpenAlex/btmobile25a_controls/`, with their DOI lists;
`btmobile25a_benchmark.R` applies the exclusions. Their Altmetric mention
counts are likewise SIMULATED (`Altmetric/controls/Altmetric_pulls/`).

Sources: OpenAlex (CC0); World Bank Worldwide Governance Indicators (CC-BY 4.0).
Altmetric data is licensed and is not redistributed.

Code and full documentation are in the repository this archive was released from.
