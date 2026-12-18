# Generic Nextflow 16S pipeline

Reusable QIIME2 workflow for single-end, paired-end and pyrosequencing reads.
Study configurations, manifests, clinical metadata and literature evidence are
external inputs; none belong in this pipeline repository.

The layout follows the ONT pipeline:

```text
main.nf                       entry point
nextflow.config               parameters, resources and executor profiles
params.example.tsv            generic parameter/value template
workflows/amplicon_16s.nf      stage wiring and execution switches
modules/
  import_reads.nf             import and quality summary
  trim_reads.nf               Cutadapt or reuse without trimming
  denoise.nf                  DADA2 single/paired/pyro and statistics
  export_features.nf          feature summaries and BIOM/FASTA exports
  taxonomy.nf                 taxonomy classification and barplots
  phylogeny.nf                alignment and tree construction
  diversity.nf                optional rarefaction and diversity metrics
  picrust2.nf                 optional functional prediction
lib/
  StudyConfig.groovy          config defaults, overrides and validation
  StudyInputs.groovy          manifest, metadata and FASTQ checks
  PublishedResults.groovy     required outputs for published-stage reuse
  Tsv.groovy                  tab-separated file reading and writing
tests/                        synthetic workflow integration tests
```

Each process module contains:

```groovy
beforeScript 'source /etc/profile.d/modules.sh'
```

QIIME2 stages load `qiime2/2021.4.0`; PICRUSt2 loads `Picrust2/14DEC22`, preserving
the original Groovy pipeline's module names. The modules are loaded in each
task's script, after the HPC
module system is initialized. Each analysis module contains its shell commands directly in its `script:` block.

The default executor remains local with one task at a time. On the cluster:

```bash
nextflow run /path/to/16S/main.nf \
  --config /path/to/project/configs/study.tsv \
  --outdir /path/to/project/results -profile lsf -resume
```

Optional diversity and PICRUSt2 stages each default to disabled. Enable them
with `diversity=true` and `picrust2=true` in the study TSV, or override those
settings with `--diversity true --picrust2 true`. Both require `finalize=true`
(or `--finalize true`) to produce their upstream inputs.

The `lsf` profile uses queue `normal`; set site project/resource options through
Nextflow `-c site.config`. A `slurm` profile is also available. Absolute FASTQ
and classifier paths must be accessible to execution nodes.

`--config` is a **parameter/value TSV**, not Nextflow's `-c` Groovy config file.
Copy `params.example.tsv` into your project and edit it. Manifest and metadata
paths resolve relative to that TSV. Manifests use QIIME2 Phred33 V2 columns:
`sample-id` and `absolute-filepath` for SE; `sample-id`,
`forward-absolute-filepath`, and `reverse-absolute-filepath` for PE. `${FASTQ_ROOT}` placeholders are expanded using
`fastq_root` before import. Metadata requires `sample-id` as the first column.

```bash
# Validate input paths and first FASTQ records only.
nextflow run /path/to/16S/main.nf --config /project/study.tsv --validate_only

# Enable denoising after reviewing quality and truncation settings.
nextflow run /path/to/16S/main.nf --config /project/study.tsv --denoise true -resume

# Full analysis with a compatible classifier.
nextflow run /path/to/16S/main.nf --config /project/study.tsv \
  --finalize true --classifier /references/classifier.qza -resume
```

CLI overrides: `--trim`, `--denoise`, `--finalize`, `--fastq_root`, `--classifier`.
Other biological settings are edited in the TSV. `finalize=true` implies
DADA2, taxonomy, tree and exports. Set `picrust2=true` and/or `diversity=true` in
the TSV for those optional final stages. `depth` controls core-metrics sampling;
`max_depth` controls alpha rarefaction. No email notifications are sent.

`p_front_f/r` are the only primer inputs: 5-prime primers in read orientation.
PE trimming requires both; SE trimming requires only `p_front_f`. No 3-prime
read-through trimming is performed. Published primer provenance belongs in
project evidence files. Omit primer fields when `trim=false`. Optional settings
use defaults from `lib/StudyConfig.groovy`; the template includes only common inputs. `trim=false` reuses the imported artifact. Truncation zero disables
fixed-length truncation; choose actual lengths after reviewing quality and PE
overlap. Empty `temp_dir` uses a task-local temporary directory.

The module versions are configurable with `--qiime_module` and
`--picrust2_module`. **454 `denoise-pyro` requires QIIME2 >=2022.11**, so select an
installed newer QIIME2 module for that mode. Later CLI options were checked
against QIIME2 2024.10 documentation; actual HPC module contents were not tested.
A classifier must match the selected QIIME2/scikit-learn versions. Retaining
an original module name does not make newer classifiers compatible with it.

Input FASTQs are not copied into work. Analytical results are copied into the
output directory and remain usable after work directories are removed. Keep
work directories if you want to reuse cached tasks with `-resume`. QIIME2
import/trimming still create their own artifacts. Groovy validation runs on the launch host before any tasks,
revalidates external input paths, and records sizes/mtimes;
`-resume` reuses unchanged downstream work. Nextflow records each task's commands in its work directory's `.command.sh`.

`--rewrite false` (the default) skips processes whose required published files
all exist and are nonempty, even after the work directory has been removed.
Reused import, trim, denoising, feature exports and tree outputs are passed to
downstream processes directly. Missing or empty required files rerun that
process and prevent reuse of its descendants; independent completed branches
can still be reused. Recomputed outputs overwrite their published counterparts.
Input validation still runs before reuse, so source FASTQs, metadata and any
required classifier must remain accessible.

Use `--rewrite true` after changing inputs, biological settings, classifiers or
tool versions: published-file reuse checks presence and size, not provenance
or QIIME2 artifact integrity. This flag recomputes every enabled stage, bypasses
the Nextflow task cache even with `-resume`, and overwrites published files.
It does not remove unrelated or disabled-stage outputs from previous runs.
Without rewrite, `-resume` can still recover missing published files from
matching cached tasks when their work directories remain available.

```bash
# Reuse complete published stages; run missing/incomplete stages.
nextflow run /path/to/16S/main.nf --config /project/study.tsv --finalize true -resume

# Recompute enabled stages and replace their published results.
nextflow run /path/to/16S/main.nf --config /project/study.tsv --finalize true --rewrite true
```

Published outputs are grouped under `<outdir>/<prefix>/`:

```text
reports/<stage>/   # .qzv visualizations, exported reports/tables, PICRUSt2 outputs
qza/<stage>/       # .qza artifacts
inputs/           # validated manifest, metadata, validation report
```

Stage folders are `01-import`, `02-trim`, `03-denoise`, `04-finalize`, and
`05-picrust2`, when enabled. Export and analysis subfolders (such as `quality`,
`exported-feature-table`, and `core-metrics-results`) are preserved within each
stage. Nested `.qza` and `.qzv` files are routed individually to their respective
folders. Existing outputs from earlier runs are not moved automatically.

Run integration tests with:

```bash
python3 tests/test_workflow.py
```

Tests execute real Nextflow using mocked scientific tools and a test-only module
initializer. They check SE, PE, 454, QC-only and full workflow branches, module
loads, artifact wiring, and rejection of missing input files. They do not run
biological analysis or modify the system's `/etc/profile.d/modules.sh`.
They also check published reuse without work/cache, incomplete-stage recovery,
downstream invalidation, and forced rewrite with `-resume`.

To change a stage, edit its `modules/*.nf` script directly. To add a stage,
create a process module with explicit inputs and outputs, then include and wire
it in `workflows/amplicon_16s.nf`. There is no Python stage dispatcher.

Input preparation does not submit a process or load an HPC module. The launch
host must be able to read the FASTQs and classifier. Config, manifest and metadata
are plain TSV files (literal tabs separate fields). Normalized manifests and
metadata are stored under `work/inputs/<content-hash>/` and copied into
`<outdir>/<prefix>/inputs/`, alongside `validation.tsv`. Only these small input
files are copied; FASTQs remain in place. `--validate_only` performs the same
checks without launching analysis tasks. No intermediate JSON settings file is
needed. The FASTQ check inspects the first record only, not the complete file.
