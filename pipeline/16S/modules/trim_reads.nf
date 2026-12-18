// Quote configuration values safely for Bash.
def q(value) {
    "'" + value.toString().replace("'", "'\"'\"'") + "'"
}

process TRIM_READS {
    beforeScript 'source /etc/profile.d/modules.sh'
    tag "${cfg.prefix}"

    publishDir "${params.outdir}/${cfg.prefix}",
        mode: 'copy',
        overwrite: true,
        pattern: 'trimmed/**',
        saveAs: { filename ->
            def category = filename.endsWith('.qza') ? 'qza' : 'reports'
            "${category}/02-trim/${filename.replaceFirst('^trimmed/', '')}"
        }

    input:
    tuple val(cfg),
        path(metadata),
        path(demux)

    output:
    tuple val(cfg),
        path(metadata),
        path('trimmed/demux.qza'),
        emit: reads
    path 'trimmed/**', type: 'file', emit: results

    script:
    def paired = cfg.layout == 'PE'
    def primers = paired ? """
        --p-front-f ${q(cfg.p_front_f)} \
        --p-front-r ${q(cfg.p_front_r)}
    """.trim() : "--p-front ${q(cfg.p_front_f)}"

    if (!cfg.trim) {
        """
        module load ${q(params.qiime_module)}

        export TMPDIR=${q(cfg.temp_dir ?: 'tmp')}
        mkdir -p "\$TMPDIR"
        export OMP_NUM_THREADS=${task.cpus}

        mkdir trimmed
        ln -s "\$(readlink -f ${q(demux)})" trimmed/demux.qza
        echo 'trim=false; input artifact reused without copying.' > trimmed/trimming-skipped.txt
        """
    } else {
        """
        module load ${q(params.qiime_module)}

        export TMPDIR=${q(cfg.temp_dir ?: 'tmp')}
        mkdir -p "\$TMPDIR"
        export OMP_NUM_THREADS=${task.cpus}

        mkdir trimmed

        qiime cutadapt trim-${paired ? 'paired' : 'single'} \
            --i-demultiplexed-sequences ${q(demux)} \
            --p-error-rate ${cfg.p_error_rate} \
            --p-overlap ${cfg.p_overlap} \
            --p-minimum-length ${cfg.p_minimum_length} \
            --p-cores ${task.cpus} \
            --p-match-adapter-wildcards \
            --p-no-match-read-wildcards \
            ${cfg.discard_untrimmed ? '--p-discard-untrimmed' : '--p-no-discard-untrimmed'} \
            ${primers} \
            --o-trimmed-sequences trimmed/demux.qza

        qiime demux summarize \
            --i-data trimmed/demux.qza \
            --p-n ${cfg.demux_n} \
            --o-visualization trimmed/demux.qzv

        qiime tools export \
            --input-path trimmed/demux.qzv \
            --output-path trimmed/quality
        """
    }
}
