# 16S Nextflow pipeline

## Run

From the repository root with Nextflow ≥24.10 and the required environment modules.

```bash
# Run an existing study on LSF
bash single-end/analysis/ERP016173/run.sh

# Validate inputs
nextflow run pipeline/16S/main.nf \
  --config single-end/configs/ERP016173.tsv \
  --validate_only

# Run through taxonomy and phylogeny
nextflow run pipeline/16S/main.nf \
  --config single-end/configs/ERP016173.tsv \
  --fastq_root /path/to/fastq \
  --classifier /path/to/classifier.qza \
  --finalize true \
  --outdir results/16S \
  -resume
```

## Command-line parameters

| Option | Purpose |
|---|---|
| `--config` | Required [study TSV](params.example.tsv) |
| `--outdir` | Output root (default `results/16S`) |
| `--validate_only` | Check inputs and exit |
| `--rewrite` | Recompute existing results |
| `--qiime_module` | Default `qiime2/2021.4.0`. Use QIIME 2 ≥2022.11 for 454 reads |
| `--picrust2_module` | Default `Picrust2/14DEC22` |
| `-profile` | Local by default. Use `lsf` or `slurm` for a cluster |
| `-c` | Nextflow site config, e.g. `single-end/hpc.config` |
| `-resume` | Reuse cached tasks |

## Study TSV

Use tab-separated `parameter` and `value` columns. Relative paths resolve from the TSV directory.
Options marked * can also be passed as CLI overrides, e.g. `--denoise true`.

| Parameter | Default | Purpose |
|---|---|---|
| `prefix` | Required | Study output folder name |
| `manifest` | Required | QIIME 2 Phred33 V2 FASTQ manifest |
| `metadata` | Required | TSV with `sample-id` first |
| `fastq_root` * | TSV directory | Replaces `${FASTQ_ROOT}` in manifest paths |
| `layout` | `SE` | Single-end (`SE`) or paired-end (`PE`) |
| `denoiser` | `single` | `single` or `pyro` for SE, `paired` for PE |
| `trim` * | `true` | Remove primers with Cutadapt |
| `p_front_f`, `p_front_r` | Empty | 5′ primers in read orientation. Trimming requires forward for SE and both for PE |
| `p_error_rate` | 0.1 | Maximum primer error rate |
| `p_overlap` | 10 | Minimum primer overlap (bp) |
| `p_minimum_length` | 100 | Minimum trimmed length (bp) |
| `discard_untrimmed` | `false` | Discard reads without a primer match |
| `denoise` * | `false` | Run DADA2 |
| `p_trim_left_f`, `p_trim_left_r` | 0 | Bases removed from the 5′ end |
| `p_trunc_len_f`, `p_trunc_len_r` | 0 | Truncation position (0 disables truncation) |
| `p_max_ee_f`, `p_max_ee_r` | 2 | Maximum expected errors per read |
| `finalize` * | `false` | Run denoising, exports, taxonomy and phylogeny |
| `classifier` * | Empty | Classifier QZA required for finalization |
| `diversity` *, `picrust2` * | `false` | Optional stages requiring finalization |
| `depth` | 5000 | Core diversity sampling depth |
| `max_depth` | 20000 | Maximum alpha rarefaction depth |
| `demux_n` | 10000 | Reads sampled for quality summaries |
| `temp_dir` | Task directory | Temporary workspace |
