#!/usr/bin/env bash
set -euo pipefail

study_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
fastq_root="${FASTQ_ROOT:-/gpfs/projects/salkhodor_Lab/workspace/MDjekidel1/analysis/salkhodor_Lab/Metaanalysis/fastq}"
source_mode="${FASTQ_SOURCE:-sra}"

# Use the full-quality local SRA archives by default. ENA is an alternative.
if [[ -n "${SRA_MODULE:-}" ]]; then
    source /etc/profile.d/modules.sh
    module load "$SRA_MODULE"
fi

case "$source_mode" in
    sra)
        command -v fastq-dump >/dev/null || {
            echo 'Load SRA Toolkit or set SRA_MODULE to its installed module.' >&2
            echo 'Alternatively: FASTQ_SOURCE=ena bash prepare_fastq.sh' >&2
            exit 1
        }
        ;;
    ena)
        command -v curl >/dev/null
        command -v md5sum >/dev/null
        ;;
    *) echo 'FASTQ_SOURCE must be sra or ena.' >&2; exit 1 ;;
esac

# One file at a time; no scheduler jobs or uncompressed FASTQ copies.
while IFS=$'\t' read -r run archive fastq url checksum; do
    output="$fastq_root/$fastq"
    if [[ -s "$output" ]] && gzip -t "$output" 2>/dev/null; then
        continue
    fi

    mkdir -p "$(dirname -- "$output")"
    partial="$output.part"
    trap 'rm -f -- "$partial"' EXIT
    echo "Preparing $run ($source_mode)"

    if [[ "$source_mode" == sra ]]; then
        [[ -s "$fastq_root/$archive" ]] || {
            echo "Missing SRA archive: $fastq_root/$archive" >&2
            exit 1
        }
        fastq-dump \
            --stdout \
            --skip-technical \
            "$fastq_root/$archive" | gzip -c > "$partial"
    else
        curl --fail --location --retry 3 "$url" --output "$partial"
        printf '%s  %s\n' "$checksum" "$partial" | md5sum --check --status
    fi

    gzip -t "$partial"
    # Reject empty/non-FASTQ output without creating an uncompressed copy.
    gzip -cd "$partial" | awk '
        NR == 1 && substr($0, 1, 1) != "@" { bad = 1 }
        NR % 4 == 3 && substr($0, 1, 1) != "+" { bad = 1 }
        NR % 4 == 2 { len = length($0) }
        NR % 4 == 0 && length($0) != len { bad = 1 }
        END { if (bad || NR == 0 || NR % 4 != 0) exit 1 }
    '
    mv -- "$partial" "$output"
    trap - EXIT
done < <(tail -n +2 "$study_dir/fastq_sources.tsv")

echo 'FASTQs ready. Run bash run.sh for import and primer-trimming QC.'
