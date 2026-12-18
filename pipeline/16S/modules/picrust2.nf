// Quote configuration values safely for Bash.
def q(value) {
    "'" + value.toString().replace("'", "'\"'\"'") + "'"
}

process PICRUST2 {
    beforeScript 'source /etc/profile.d/modules.sh'
    tag "${cfg.prefix}"

    publishDir "${params.outdir}/${cfg.prefix}",
        mode: 'copy',
        overwrite: true,
        pattern: 'picrust2/**',
        saveAs: { filename ->
            def category = filename.endsWith('.qza') ? 'qza' : 'reports'
            "${category}/05-picrust2/${filename.replaceFirst('^picrust2/', '')}"
        }

    input:
    tuple val(cfg),
        path(sequences),
        path(table)

    output:
    path 'picrust2/**', type: 'file'

    script:

    """
    module load ${q(params.picrust2_module)}

    export TMPDIR=${q(cfg.temp_dir ?: 'tmp')}
    mkdir -p "\$TMPDIR"
    export OMP_NUM_THREADS=${task.cpus}

    picrust2_pipeline.py \
        -s ${q(sequences)} \
        -i ${q(table)} \
        -o picrust2 \
        -p ${task.cpus}
    """
}
