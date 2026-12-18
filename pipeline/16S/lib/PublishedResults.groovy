import java.nio.file.Files
import java.nio.file.Path

/** Expected published outputs for each independently reusable process. */
class PublishedResults {
    static final List DENOISED = ['table.qza', 'rep-seqs.qza', 'denoising-stats.qza']
    static final List TREE = ['aligned-rep-seqs.qza', 'masked-aligned-rep-seqs.qza',
                             'unrooted-tree.qza', 'rooted-tree.qza']
    static final List CORE = [
        'rarefied_table.qza', 'faith_pd_vector.qza', 'observed_features_vector.qza',
        'shannon_vector.qza', 'evenness_vector.qza',
        'unweighted_unifrac_distance_matrix.qza', 'weighted_unifrac_distance_matrix.qza',
        'jaccard_distance_matrix.qza', 'bray_curtis_distance_matrix.qza',
        'unweighted_unifrac_pcoa_results.qza', 'weighted_unifrac_pcoa_results.qza',
        'jaccard_pcoa_results.qza', 'bray_curtis_pcoa_results.qza'
    ]
    static final List EMPEROR = ['unweighted_unifrac_emperor.qzv',
        'weighted_unifrac_emperor.qzv', 'jaccard_emperor.qzv', 'bray_curtis_emperor.qzv']

    static List<String> expected(String stage, Map cfg) {
        switch (stage) {
            case 'import':
                return ['qza/01-import/demux.qza', 'reports/01-import/demux.qzv',
                        'reports/01-import/quality/index.html']
            case 'trim':
                return ['qza/02-trim/demux.qza'] + (cfg.trim
                    ? ['reports/02-trim/demux.qzv', 'reports/02-trim/quality/index.html']
                    : ['reports/02-trim/trimming-skipped.txt'])
            case 'denoise':
                return DENOISED.collect { "qza/03-denoise/${it}" } + [
                    'reports/03-denoise/denoising-stats.qzv',
                    'reports/03-denoise/exported-denoising-stats/stats.tsv']
            case 'export':
                return ['table.qzv', 'exported_table_summary/index.html',
                    'exported-rep-seqs/dna-sequences.fasta',
                    'exported-feature-table/feature-table.biom',
                    'exported-feature-table/ASV_table.tsv',
                    'exported-feature-table/ASV_table.fixed.tsv'
                ].collect { "reports/04-finalize/${it}" }
            case 'taxonomy':
                return ['qza/04-finalize/taxonomy.qza',
                    'reports/04-finalize/exported_taxonomy/taxonomy.tsv',
                    'reports/04-finalize/taxa-bar-plots.qzv']
            case 'phylogeny':
                return TREE.collect { "qza/04-finalize/${it}" }
            case 'diversity':
                return ['reports/04-finalize/alpha-rarefaction.qzv'] +
                    CORE.collect { "qza/04-finalize/core-metrics-results/${it}" } +
                    EMPEROR.collect { "reports/04-finalize/core-metrics-results/${it}" }
            case 'picrust2':
                return ['EC_metagenome_out/pred_metagenome_unstrat.tsv.gz',
                    'KO_metagenome_out/pred_metagenome_unstrat.tsv.gz',
                    'pathways_out/path_abun_unstrat.tsv.gz'
                ].collect { "reports/05-picrust2/${it}" }
            default:
                throw new IllegalArgumentException("Unknown stage: ${stage}")
        }
    }

    static boolean complete(Path root, String stage, Map cfg) {
        expected(stage, cfg).every { name ->
            def path = root.resolve(name)
            Files.isRegularFile(path) && Files.size(path) > 0
        }
    }
}
