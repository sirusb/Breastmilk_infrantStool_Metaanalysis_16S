// Quote configuration values safely for Bash.
def q(value) {
    "'" + value.toString().replace("'", "'\"'\"'") + "'"
}

process DENOISE {
    beforeScript 'source /etc/profile.d/modules.sh'
    tag "${cfg.prefix}"

    publishDir "${params.outdir}/${cfg.prefix}",
        mode: 'copy',
        overwrite: true,
        pattern: 'denoised/**',
        saveAs: { filename ->
            def category = filename.endsWith('.qza') ? 'qza' : 'reports'
            "${category}/03-denoise/${filename.replaceFirst('^denoised/', '')}"
        }

    input:
    tuple val(cfg),
        path(metadata),
        path(demux)

    output:
    tuple val(cfg),
        path(metadata),
        path('denoised/*.qza'),
        emit: artifacts
    path 'denoised/**', type: 'file', emit: results

    script:
    def paired = cfg.denoiser == 'paired'
    def filters = paired ? """
        --p-trim-left-f ${cfg.p_trim_left_f} \
        --p-trim-left-r ${cfg.p_trim_left_r} \
        --p-trunc-len-f ${cfg.p_trunc_len_f} \
        --p-trunc-len-r ${cfg.p_trunc_len_r} \
        --p-max-ee-f ${cfg.p_max_ee_f} \
        --p-max-ee-r ${cfg.p_max_ee_r}
    """.trim() : """
        --p-trim-left ${cfg.p_trim_left_f} \
        --p-trunc-len ${cfg.p_trunc_len_f} \
        --p-max-ee ${cfg.p_max_ee_f}
    """.trim()

    """
    module load ${q(params.qiime_module)}

    export TMPDIR=${q(cfg.temp_dir ?: 'tmp')}
    mkdir -p "\$TMPDIR"
    export OMP_NUM_THREADS=${task.cpus}

    mkdir denoised

    qiime dada2 denoise-${cfg.denoiser} \
        --i-demultiplexed-seqs ${q(demux)} \
        --p-n-threads ${task.cpus} \
        ${filters} \
        --o-table denoised/table.qza \
        --o-representative-sequences denoised/rep-seqs.qza \
        --o-denoising-stats denoised/denoising-stats.qza

    qiime metadata tabulate \
        --m-input-file denoised/denoising-stats.qza \
        --o-visualization denoised/denoising-stats.qzv

    qiime tools export \
        --input-path denoised/denoising-stats.qza \
        --output-path denoised/exported-denoising-stats
    """
}
