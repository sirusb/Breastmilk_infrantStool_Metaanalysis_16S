import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.Paths
import java.security.MessageDigest
import java.util.zip.GZIPInputStream

/** Validate sample files and write stable normalized inputs without copying reads. */
class StudyInputs {
    static Map prepare(Map cfg, Path workDir, Path outDir) {
        def manifestPath = Paths.get(cfg.manifest)
        def manifest = Tsv.read(manifestPath)
        def header = cfg.layout == 'PE'
            ? ['sample-id', 'forward-absolute-filepath', 'reverse-absolute-filepath']
            : ['sample-id', 'absolute-filepath']

        StudyConfig.require(
            manifest[0] == header,
            "Expected manifest columns: ${header}"
        )
        StudyConfig.require(
            manifest.size() > 1,
            'No samples in manifest'
        )

        def ids = [] as Set
        def paths = [] as Set
        def fingerprints = []

        manifest.drop(1).each { row ->
            StudyConfig.require(
                row[0] && ids.add(row[0]),
                "Empty or duplicate sample-id: ${row[0]}"
            )

            (1..<row.size()).each { column ->
                StudyConfig.require(
                    row[column],
                    "Missing read path for ${row[0]}"
                )

                def path = StudyConfig.resolve(
                    row[column].replace('${FASTQ_ROOT}', cfg.fastq_root),
                    manifestPath.parent
                )
                StudyConfig.require(
                    paths.add(path.toString()),
                    "FASTQ reused for multiple samples or mates: ${path}"
                )

                checkFastq(path)
                row[column] = path.toString()
                fingerprints << [
                    path.toString(),
                    Files.size(path),
                    Files.getLastModifiedTime(path).toString()
                ]
            }
        }

        def metadata = Tsv.read(Paths.get(cfg.metadata))
        checkMetadata(metadata, ids)

        // Reads are referenced inside a manifest, so record their attributes for cache invalidation.
        cfg.input_fingerprints = fingerprints
        def content = [manifest, metadata].toString()
        def hash = MessageDigest.getInstance('SHA-256')
            .digest(content.getBytes('UTF-8'))
            .encodeHex()
            .toString()

        def normalized = workDir.resolve('inputs').resolve(hash)
        Files.createDirectories(normalized)
        Tsv.write(normalized.resolve('manifest.tsv'), manifest)
        Tsv.write(normalized.resolve('metadata.tsv'), metadata)

        def published = outDir.resolve(cfg.prefix).resolve('inputs')
        Files.createDirectories(published)
        Tsv.write(published.resolve('manifest.tsv'), manifest)
        Tsv.write(published.resolve('metadata.tsv'), metadata)

        Tsv.write(published.resolve('validation.tsv'), [
            ['prefix', 'layout', 'samples', 'files', 'trim', 'denoise', 'finalize'],
            [
                cfg.prefix,
                cfg.layout,
                ids.size(),
                paths.size(),
                cfg.trim,
                cfg.denoise || cfg.finalize,
                cfg.finalize
            ]
        ])

        return [
            manifest: normalized.resolve('manifest.tsv'),
            metadata: normalized.resolve('metadata.tsv')
        ]
    }

    static void checkMetadata(List rows, Set samples) {
        StudyConfig.require(
            rows[0][0] == 'sample-id',
            'Metadata first column must be sample-id'
        )

        def ids = rows.drop(1)
            .findAll { !it[0].startsWith('#') }
            .collect { it[0] }
        StudyConfig.require(
            ids.every { it } && ids.toSet().size() == ids.size(),
            'Metadata has empty or duplicate sample IDs'
        )
        StudyConfig.require(
            ids.containsAll(samples),
            'Metadata is missing manifest samples'
        )
    }

    static void checkFastq(Path path) {
        StudyConfig.require(
            Files.isRegularFile(path) && Files.size(path) > 0,
            "FASTQ missing/empty: ${path}"
        )
        Files.newInputStream(path).withCloseable { stream ->
            def input = path.toString().endsWith('.gz')
                ? new GZIPInputStream(stream)
                : stream
            input.newReader('UTF-8').withCloseable { reader ->
                def head = reader.readLine()
                def sequence = reader.readLine()
                def plus = reader.readLine()
                def quality = reader.readLine()

                StudyConfig.require(
                    head?.startsWith('@') &&
                        plus?.startsWith('+') &&
                        sequence &&
                        quality?.length() == sequence.length(),
                    "Invalid first FASTQ record: ${path}"
                )
            }
        }
    }
}
