import java.nio.file.Path

/** Plain tab-separated input/output shared by config and sample validation. */
class Tsv {
    static List<List<String>> read(Path path) {
        def lines = path.toFile().readLines('UTF-8')

        if (!lines) {
            throw new IllegalArgumentException("Empty TSV: ${path}")
        }

        lines[0] = lines[0].replaceFirst('^\uFEFF', '')
        def rows = lines
            .findAll { it.trim() }
            .collect { it.split('\t', -1).toList() }

        if (rows.any { it.size() != rows[0].size() }) {
            throw new IllegalArgumentException("Inconsistent TSV columns: ${path}")
        }

        return rows
    }

    static void write(Path path, List rows) {
        def text = rows.collect { row ->
            row.collect { it.toString() }.join('\t')
        }.join('\n') + '\n'

        // Preserve mtimes of unchanged normalized inputs for Nextflow resume.
        if (!path.toFile().exists() || path.toFile().getText('UTF-8') != text) {
            path.toFile().setText(text, 'UTF-8')
        }
    }
}
