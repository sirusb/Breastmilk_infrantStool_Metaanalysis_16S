// Quote configuration values safely for Bash.
def q(value) {
    "'" + value.toString().replace("'", "'\"'\"'") + "'"
}

process TAXONOMY {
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
        path(denoised),
        path(classifier)

    output:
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

    qiime feature-classifier classify-sklearn \
        --i-classifier ${q(classifier)} \
        --i-reads ${sequences} \
        --p-n-jobs ${task.cpus} \
        --o-classification finalized/taxonomy.qza

    qiime tools export \
        --input-path finalized/taxonomy.qza \
        --output-path finalized/exported_taxonomy

    qiime taxa barplot \
        --i-table ${table} \
        --i-taxonomy finalized/taxonomy.qza \
        --m-metadata-file ${q(metadata)} \
        --o-visualization finalized/taxa-bar-plots.qzv
    """
}
