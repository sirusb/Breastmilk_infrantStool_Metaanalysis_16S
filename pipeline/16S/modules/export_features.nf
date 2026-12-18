// Quote configuration values safely for Bash.
def q(value) {
    "'" + value.toString().replace("'", "'\"'\"'") + "'"
}

process EXPORT_FEATURES {
    beforeScript 'source /etc/profile.d/modules.sh'
    tag "${cfg.prefix}"

    publishDir "${params.outdir}/${cfg.prefix}",
        mode: 'copy',
        overwrite: true,
        pattern: 'finalized/**',
        saveAs: { filename ->
            def category = filename.endsWith('.qza') ? 'qza' : 'reports'
            "${category}/04-finalize/${filename.replaceFirst('^finalized/', '')}"
        }

    input:
    tuple val(cfg),
        path(metadata),
        path(denoised)

    output:
    tuple val(cfg),
        path('finalized/exported-rep-seqs/dna-sequences.fasta'),
        path('finalized/exported-feature-table/feature-table.biom'),
        emit: functional
    path 'finalized/**', type: 'file', emit: results

    script:
    def table = q(denoised.find { it.name == 'table.qza' })
    def sequences = q(denoised.find { it.name == 'rep-seqs.qza' })

    """
    module load ${q(params.qiime_module)}

    export TMPDIR=${q(cfg.temp_dir ?: 'tmp')}
    mkdir -p "\$TMPDIR"
    export OMP_NUM_THREADS=${task.cpus}

    mkdir finalized

    qiime feature-table summarize \
        --i-table ${table} \
        --m-sample-metadata-file ${q(metadata)} \
        --o-visualization finalized/table.qzv

    qiime tools export \
        --input-path finalized/table.qzv \
        --output-path finalized/exported_table_summary

    qiime tools export \
        --input-path ${sequences} \
        --output-path finalized/exported-rep-seqs

    qiime tools export \
        --input-path ${table} \
        --output-path finalized/exported-feature-table

    biom convert \
        -i finalized/exported-feature-table/feature-table.biom \
        -o finalized/exported-feature-table/ASV_table.tsv \
        --to-tsv

    sed '/^# Constructed/d' finalized/exported-feature-table/ASV_table.tsv |
        sed '1s/^#//' > finalized/exported-feature-table/ASV_table.fixed.tsv
    """
}
