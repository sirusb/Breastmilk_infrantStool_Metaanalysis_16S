// Author: Mohamed Nadhir Djekidel
nextflow.enable.dsl = 2

include { AMPLICON_16S } from './workflows/amplicon_16s'

workflow {
    AMPLICON_16S()
}
