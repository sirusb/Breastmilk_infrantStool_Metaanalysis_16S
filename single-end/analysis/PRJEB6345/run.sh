#!/usr/bin/env bash
set -euo pipefail

# Set NEXTFLOW_MODULE to an installed Nextflow module, or load it beforehand.
nextflow_module=nextflow/v25.04.7
nextflow_module="${NEXTFLOW_MODULE:-$nextflow_module}"

if [[ -n "$nextflow_module" ]]; then
    source /etc/profile.d/modules.sh
    module load "$nextflow_module"
fi

if ! command -v nextflow >/dev/null 2>&1; then
    echo 'Load Nextflow or set NEXTFLOW_MODULE to an installed module.' >&2
    exit 1
fi

# Resolve inputs relative to this script so the project can be moved or uploaded.
study=PRJEB6345
study_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
analysis_dir="$(dirname -- "$study_dir")"
project_dir="$(dirname -- "$analysis_dir")"
config_file="$project_dir/configs/"PRJEB6345.tsv

PIPELINE="$project_dir/../pipeline/16S/main.nf"
scratch_root=/gpfs/scratch/mdjekidel1/Metaanalysis/single-end
scratch_dir="$scratch_root/$study"
fastq_root=/gpfs/projects/salkhodor_Lab/workspace/MDjekidel1/analysis/salkhodor_Lab/Metaanalysis/fastq

taxonomy_classifier=/gpfs/projects/salkhodor_Lab/workspace/MDjekidel1/Resources/16S/Qiime2/silva-138-99-nb-classifier.qza

# Convert SRA archives before importing this study.
while IFS=$'\t' read -r run archive fastq url checksum; do
    if [[ ! -s "$fastq_root/$fastq" ]]; then
        echo "Missing FASTQ: $fastq_root/$fastq" >&2
        echo "Run bash $study_dir/prepare_fastq.sh first." >&2
        exit 1
    fi
done < <(tail -n +2 "$study_dir/fastq_sources.tsv")


mkdir -p "$scratch_dir/work" "$scratch_dir/tmp"

export NXF_WORK="$scratch_dir/work"
export NXF_TEMP="$scratch_dir/tmp"

# Keep personal R packages and startup files out of the QIIME2 environment.
export R_ENVIRON_USER=/dev/null
export R_PROFILE_USER=/dev/null
export R_LIBS_USER=/nonexistent
unset R_LIBS

# Keep each study's Nextflow cache and logs together for resume.
cd "$study_dir"

# The pipeline appends the study prefix to outdir: analysis/<study>/.
nextflow run "$PIPELINE" \
    -c "$project_dir/hpc.config" \
    -profile lsf \
    --config "$config_file" \
    --outdir "$analysis_dir" \
    --fastq_root "$fastq_root" \
    --denoise false \
    --finalize false \
    --classifier "$taxonomy_classifier" \
    -resume \
    "$@"
