# Breast milk and infant stool 16S meta-analysis

This repository contains the study inputs, launchers and selected QIIME 2 outputs for 16S rRNA gene processing. Each study appears once. The 32 study folders include candidate studies as well as the 28 cohorts used in the manuscript.

## Layout

| Directory | Contents |
| --- | --- |
| `pipeline/16S/` | Nextflow DSL2 16S pipeline |
| `single-end/` | Single-end processing for all studies, including forward reads from paired-end datasets and 454 runs |

The `single-end/` directory contains `configs/`, `manifests/`, `metadata/`, `hpc.config` and `analysis/<study>/`. Study folders contain `run.sh`, available QIIME 2 artifacts under `qza/` and exported denoising counts under `reports/03-denoise/exported-denoising-stats/stats.tsv` where available.

## Running a study

On a configured LSF cluster with Nextflow 24.10 or later and the required environment modules, run from the repository root in a working copy.

```bash
bash single-end/analysis/MSP/run.sh
```

PRJNA350740 includes the same runs as SRP092498. The empty SRP277100_V6 input was omitted. PRJNA604086 has inputs and a launcher only.
