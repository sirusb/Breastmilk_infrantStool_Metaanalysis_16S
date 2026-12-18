include { IMPORT_READS } from '../modules/import_reads'
include { TRIM_READS } from '../modules/trim_reads'
include { DENOISE } from '../modules/denoise'
include { EXPORT_FEATURES } from '../modules/export_features'
include { TAXONOMY } from '../modules/taxonomy'
include { PHYLOGENY } from '../modules/phylogeny'
include { DIVERSITY } from '../modules/diversity'
include { PICRUST2 } from '../modules/picrust2'


workflow AMPLICON_16S {
    main:

    if (!params.config) {
        error 'Provide --config /path/to/study.tsv (key/value TSV, not Nextflow -c)'
    }

    def configFile = file(params.config, checkIfExists: true)
    def overrides = [
        'trim',
        'denoise',
        'finalize',
        'diversity',
        'picrust2',
        'fastq_root',
        'classifier'
    ].collectEntries { key ->
        [key, params[key]]
    }

    def runCfg = StudyConfig.load(configFile, overrides, workflow.launchDir)
    def inputs = StudyInputs.prepare(runCfg, workflow.workDir, file(params.outdir))

    log.info "Validated ${runCfg.prefix}: ${runCfg.layout} inputs"

    if (!params.validate_only) {
        def published = file(params.outdir).resolve(runCfg.prefix)
        // A recomputed dependency invalidates its descendants, even if old outputs exist.
        def reuseImport = !params.rewrite && PublishedResults.complete(published, 'import', runCfg)
        def reuseTrim = reuseImport && PublishedResults.complete(published, 'trim', runCfg)
        def reuseDenoise = reuseTrim && PublishedResults.complete(published, 'denoise', runCfg)
        def reuseExport = reuseDenoise && PublishedResults.complete(published, 'export', runCfg)
        def reuseTree = reuseDenoise && PublishedResults.complete(published, 'phylogeny', runCfg)
        def reuseTaxonomy = reuseDenoise && PublishedResults.complete(published, 'taxonomy', runCfg)
        def reuseDiversity = reuseTree && PublishedResults.complete(published, 'diversity', runCfg)
        def reusePicrust = reuseExport && PublishedResults.complete(published, 'picrust2', runCfg)

        if (reuseImport) {
            log.info 'Reusing published IMPORT_READS results'
            imported = Channel.value(tuple(runCfg, inputs.metadata, published.resolve('qza/01-import/demux.qza')))
        } else {
            IMPORT_READS(Channel.value(tuple(runCfg, inputs.manifest, inputs.metadata)))
            imported = IMPORT_READS.out.reads
        }

        if (reuseTrim) {
            log.info 'Reusing published TRIM_READS results'
            trimmed = Channel.value(tuple(runCfg, inputs.metadata, published.resolve('qza/02-trim/demux.qza')))
        } else {
            TRIM_READS(imported)
            trimmed = TRIM_READS.out.reads
        }

        if (runCfg.denoise || runCfg.finalize) {
            if (reuseDenoise) {
                log.info 'Reusing published DENOISE results'
                denoised = Channel.value(tuple(runCfg, inputs.metadata,
                    PublishedResults.DENOISED.collect { published.resolve("qza/03-denoise/${it}") }))
            } else {
                DENOISE(trimmed)
                denoised = DENOISE.out.artifacts
            }

            if (runCfg.finalize) {
                if (reuseExport) {
                    log.info 'Reusing published EXPORT_FEATURES results'
                    functional = Channel.value(tuple(runCfg,
                        published.resolve('reports/04-finalize/exported-rep-seqs/dna-sequences.fasta'),
                        published.resolve('reports/04-finalize/exported-feature-table/feature-table.biom')))
                } else {
                    EXPORT_FEATURES(denoised)
                    functional = EXPORT_FEATURES.out.functional
                }

                if (reuseTaxonomy) {
                    log.info 'Reusing published TAXONOMY results'
                } else {
                    TAXONOMY(denoised.map { cfg, metadata, artifacts ->
                        tuple(cfg, metadata, artifacts, file(cfg.classifier, checkIfExists: true))
                    })
                }

                if (reuseTree) {
                    log.info 'Reusing published PHYLOGENY results'
                    trees = denoised.map { cfg, metadata, artifacts ->
                        tuple(cfg, metadata, artifacts, published.resolve('qza/04-finalize/rooted-tree.qza'))
                    }
                } else {
                    PHYLOGENY(denoised)
                    trees = PHYLOGENY.out.tree
                }

                if (runCfg.diversity) {
                    if (reuseDiversity) {
                        log.info 'Reusing published DIVERSITY results'
                    } else {
                        DIVERSITY(trees)
                    }
                }
                if (runCfg.picrust2) {
                    if (reusePicrust) {
                        log.info 'Reusing published PICRUST2 results'
                    } else {
                        PICRUST2(functional)
                    }
                }
            }
        }
    }
}
