// Quote configuration values safely for Bash.
def q(value) {
    "'" + value.toString().replace("'", "'\"'\"'") + "'"
}

process PHYLOGENY {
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
        path(metadata),
        path(denoised),
        path('finalized/rooted-tree.qza'),
        emit: tree
    path 'finalized/**', type: 'file', emit: results

    script:
    def sequences = q(denoised.find { it.name == 'rep-seqs.qza' })

    """
    module load ${q(params.qiime_module)}

    export TMPDIR=${q(cfg.temp_dir ?: 'tmp')}
    mkdir -p "\$TMPDIR"
    export OMP_NUM_THREADS=${task.cpus}

    mkdir finalized

    qiime phylogeny align-to-tree-mafft-fasttree \
        --i-sequences ${sequences} \
        --p-n-threads ${task.cpus} \
        --o-alignment finalized/aligned-rep-seqs.qza \
        --o-masked-alignment finalized/masked-aligned-rep-seqs.qza \
        --o-tree finalized/unrooted-tree.qza \
        --o-rooted-tree finalized/rooted-tree.qza
    """
}
