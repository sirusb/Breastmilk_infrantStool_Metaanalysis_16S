import java.nio.file.Path
import java.nio.file.Paths

/** Load one study's settings, apply CLI overrides, and validate their meaning. */
class StudyConfig {
    static final Map DEFAULTS = [
        trim: true,
        denoise: false,
        finalize: false,
        picrust2: false,
        diversity: false,
        discard_untrimmed: false,
        p_error_rate: 0.1,
        p_overlap: 10,
        p_minimum_length: 100,
        p_trim_left_f: 0,
        p_trim_left_r: 0,
        p_trunc_len_f: 0,
        p_trunc_len_r: 0,
        p_max_ee_f: 2.0,
        p_max_ee_r: 2.0,
        depth: 5000,
        max_depth: 20000,
        demux_n: 10000,
        layout: 'SE',
        denoiser: 'single',
        fastq_root: '',
        classifier: '',
        temp_dir: '',
        p_front_f: '',
        p_front_r: '',
        prefix: '',
        manifest: '',
        metadata: ''
    ].asImmutable()

    static Map load(Path config, Map overrides, Path launchDir) {
        def rows = Tsv.read(config)
        require(
            rows[0] == ['parameter', 'value'],
            'Config header must be parameter<TAB>value'
        )

        def settings = new LinkedHashMap(DEFAULTS)
        def seen = [] as Set

        rows.drop(1).each { row ->
            def key = row[0].trim()

            if (!key || key.startsWith('#')) {
                return
            }

            require(
                DEFAULTS.containsKey(key),
                "Unknown config key: ${key}"
            )
            require(
                seen.add(key),
                "Duplicate config key: ${key}"
            )
            settings[key] = row[1].trim()
        }

        overrides.findAll { key, value ->
            value != null
        }.each { key, value ->
            settings[key] = key in ['fastq_root', 'classifier']
                ? resolve(value.toString(), launchDir).toString()
                : value
        }

        DEFAULTS.each { key, defaultValue ->
            def value = settings[key].toString()

            if (defaultValue instanceof Boolean) {
                require(
                    value in ['true', 'false'],
                    "${key} must be true or false"
                )
                settings[key] = value == 'true'
            } else if (defaultValue instanceof Number) {
                require(
                    value.isNumber(),
                    "${key} must be numeric"
                )

                def number = new BigDecimal(value)
                require(
                    number >= 0,
                    "${key} must be nonnegative"
                )

                if (defaultValue instanceof Integer) {
                    require(
                        number.stripTrailingZeros().scale() <= 0,
                        "${key} must be an integer"
                    )
                    settings[key] = number.intValueExact()
                } else {
                    settings[key] = number
                }
            }
        }

        validate(settings)
        ['manifest', 'metadata', 'fastq_root', 'classifier', 'temp_dir'].each { key ->

            if (settings[key] || key == 'fastq_root') {
                settings[key] = resolve(settings[key], config.parent).toString()
            }
        }

        if (settings.finalize) {
            require(
                new File(settings.classifier).isFile(),
                "Classifier file does not exist: ${settings.classifier}"
            )
        }

        return settings
    }

    static void validate(Map cfg) {
        require(cfg.prefix ==~ /[A-Za-z0-9_-]+/, 'prefix must contain only letters, numbers, underscores or hyphens')
        require(
            cfg.manifest && cfg.metadata,
            'manifest and metadata paths are required'
        )
        require(
            cfg.layout in ['SE', 'PE'],
            'layout must be SE or PE'
        )
        require(cfg.denoiser in ['single', 'paired', 'pyro'], 'denoiser must be single, paired or pyro')
        require(
            (cfg.layout == 'PE') == (cfg.denoiser == 'paired'),
            'PE requires paired denoiser; SE requires single or pyro'
        )
        require(
            cfg.p_error_rate <= 1,
            'p_error_rate must be between 0 and 1'
        )
        ['p_overlap', 'p_minimum_length', 'depth', 'max_depth', 'demux_n'].each {
            require(
                cfg[it] >= 1,
                "${it} must be at least 1"
            )
        }

        ['f', 'r'].each { end ->
            def primer = cfg["p_front_${end}"]
            require(!primer || primer ==~ /\^?[ACGTRYSWKMBDHVN]+\$?/, "p_front_${end} must be uppercase IUPAC DNA, optionally anchored")

            if (cfg.trim && (end == 'f' || cfg.layout == 'PE')) {
                require(
                    primer,
                    "Trimming ${cfg.layout} reads requires p_front_${end}"
                )
            }

            def length = cfg["p_trunc_len_${end}"]
            require(
                !length || length > cfg["p_trim_left_${end}"],
                "Truncation must exceed trim-left for read ${end}"
            )
        }

        require(
            !cfg.finalize || cfg.classifier,
            'finalize=true requires a QIIME2-compatible classifier path'
        )
    }

    static Path resolve(String value, Path base) {
        def expanded = value.replaceAll(/\$\{(\w+)\}|\$(\w+)/) { match, braced, bare ->
            def name = braced ?: bare
            def resolved = System.getenv(name)
            require(
                resolved != null,
                "Undefined environment variable: ${name}"
            )
            resolved
        }

        if (expanded == '~' || expanded.startsWith('~/')) {
            expanded = System.getProperty('user.home') + expanded.substring(1)
        }

        def path = Paths.get(expanded)

        return (path.isAbsolute() ? path : base.resolve(path))
            .toAbsolutePath()
            .normalize()
    }

    static void require(def condition, String message) {

        if (!condition) {
            throw new IllegalArgumentException(message)
        }
    }
}
