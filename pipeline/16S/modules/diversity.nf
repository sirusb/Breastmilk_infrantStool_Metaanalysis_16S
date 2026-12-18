// Quote configuration values safely for Bash.
def q(value) {
    "'" + value.toString().replace("'", "'\"'\"'") + "'"
}

process DIVERSITY {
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
        path(tree)

    output:
    path 'finalized/**', type: 'file', emit: results

    script:
    def table = q(denoised.find { it.name == 'table.qza' })

    """
    module load ${q(params.qiime_module)}

    export TMPDIR=${q(cfg.temp_dir ?: 'tmp')}
    mkdir -p "\$TMPDIR"
    export OMP_NUM_THREADS=${task.cpus}

    mkdir finalized

    qiime diversity alpha-rarefaction \
        --i-table ${table} \
        --i-phylogeny ${q(tree)} \
        --p-max-depth ${cfg.max_depth} \
        --m-metadata-file ${q(metadata)} \
        --o-visualization finalized/alpha-rarefaction.qzv

    qiime diversity core-metrics-phylogenetic \
        --i-table ${table} \
        --i-phylogeny ${q(tree)} \
        --p-sampling-depth ${cfg.depth} \
        --m-metadata-file ${q(metadata)} \
        --p-n-jobs-or-threads ${task.cpus} \
        --output-dir finalized/core-metrics-results
    """
}
