// Quote configuration values safely for Bash.
def q(value) {
    "'" + value.toString().replace("'", "'\"'\"'") + "'"
}

process IMPORT_READS {
    cache (params.rewrite ? false : 'deep')
    beforeScript 'source /etc/profile.d/modules.sh'
    tag "${cfg.prefix}"

    publishDir "${params.outdir}/${cfg.prefix}",
        mode: 'copy',
        overwrite: true,
        pattern: 'imported/**',
        saveAs: { filename ->
            def category = filename.endsWith('.qza') ? 'qza' : 'reports'
            "${category}/01-import/${filename.replaceFirst('^imported/', '')}"
        }

    input:
    tuple val(cfg),
        path(manifest),
        path(metadata)

    output:
    tuple val(cfg),
        path(metadata),
        path('imported/demux.qza'),
        emit: reads
    path 'imported/**', type: 'file', emit: results

    script:
    def paired = cfg.layout == 'PE'

    """
    module load ${q(params.qiime_module)}

    export TMPDIR=${q(cfg.temp_dir ?: 'tmp')}
    mkdir -p "\$TMPDIR"
    export OMP_NUM_THREADS=${task.cpus}

    mkdir imported

    qiime tools import \
        --type ${q(paired ? 'SampleData[PairedEndSequencesWithQuality]' : 'SampleData[SequencesWithQuality]')} \
        --input-format ${paired ? 'PairedEndFastqManifestPhred33V2' : 'SingleEndFastqManifestPhred33V2'} \
        --input-path ${q(manifest)} \
        --output-path imported/demux.qza

    qiime demux summarize \
        --i-data imported/demux.qza \
        --p-n ${cfg.demux_n} \
        --o-visualization imported/demux.qzv

    qiime tools export \
        --input-path imported/demux.qzv \
        --output-path imported/quality
    """
}
