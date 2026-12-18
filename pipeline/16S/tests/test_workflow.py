#!/usr/bin/env python3
"""Run real Nextflow with mock QIIME2/PICRUSt2 tools; no biological analysis."""
import csv
import gzip
import json
import os
import shutil
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
def write_tsv(path, fields, rows):
    with path.open('w', newline='') as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, delimiter='\t', lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)

MOCK = r'''#!/usr/bin/env python3
import csv,json,os,sys
from pathlib import Path
args=sys.argv[1:]
with open(os.environ['COMMAND_LOG'],'a') as h:h.write(json.dumps([Path(sys.argv[0]).name]+args)+'\n')
def option(flag):return args[args.index(flag)+1]
if Path(sys.argv[0]).name=='biom':
 Path(option('-o')).write_text('# Constructed from biom file\n#OTU ID\tS1\na\t100\n')
elif Path(sys.argv[0]).name=='picrust2_pipeline.py':
 p=Path(option('-o'));p.mkdir();(p/'KO_predicted.tsv.gz').write_bytes(b'mock')
 for name in ('EC_metagenome_out/pred_metagenome_unstrat.tsv.gz','KO_metagenome_out/pred_metagenome_unstrat.tsv.gz','pathways_out/path_abun_unstrat.tsv.gz'):
  f=p/name;f.parent.mkdir(exist_ok=True);f.write_bytes(b'mock')
else:
 for i,a in enumerate(args):
  if a.startswith('--i-'):assert Path(args[i+1]).is_file(),args[i+1]
 if args[:2]==['tools','import']:
  with open(option('--input-path')) as h:
   reader=csv.DictReader(h,delimiter='\t')
   expected=['sample-id','forward-absolute-filepath','reverse-absolute-filepath'] if option('--input-format')=='PairedEndFastqManifestPhred33V2' else ['sample-id','absolute-filepath']
   assert reader.fieldnames==expected,reader.fieldnames
   for row in reader:
    assert all(Path(value).exists() for key,value in row.items() if key!='sample-id')
 for i,a in enumerate(args):
  if a.startswith('--o-'):
   p=Path(args[i+1]);p.parent.mkdir(parents=True,exist_ok=True);p.write_text('mock artifact')
 if '--output-path' in args and args[1]=='import':Path(option('--output-path')).write_text('mock imported reads')
 if args[:2]==['tools','export']:
  p=Path(option('--output-path'));p.mkdir(parents=True)
  name=Path(option('--input-path')).name
  filename='feature-table.biom' if name=='table.qza' else 'dna-sequences.fasta' if name=='rep-seqs.qza' else 'taxonomy.tsv' if name=='taxonomy.qza' else 'metadata.tsv'
  (p/filename).write_text('mock export\n')
  if name.endswith('.qzv'):(p/'index.html').write_text('mock report')
  if name=='denoising-stats.qza':(p/'stats.tsv').write_text('mock stats')
 if '--output-dir' in args:
  p=Path(option('--output-dir'));p.mkdir();(p/'shannon_vector.qza').write_text('mock diversity')
  (p/'emperor.qzv').write_text('mock visualization')
  for name in ('rarefied_table','faith_pd_vector','observed_features_vector','evenness_vector','unweighted_unifrac_distance_matrix','weighted_unifrac_distance_matrix','jaccard_distance_matrix','bray_curtis_distance_matrix','unweighted_unifrac_pcoa_results','weighted_unifrac_pcoa_results','jaccard_pcoa_results','bray_curtis_pcoa_results'):
   (p/(name+'.qza')).write_text('mock artifact')
  for name in ('unweighted_unifrac','weighted_unifrac','jaccard','bray_curtis'):
   (p/(name+'_emperor.qzv')).write_text('mock visualization')
'''


def fixture(root, layout, denoiser, trim, finalize, denoise=True):
    root.mkdir(parents=True)
    for mate in (1,2):
        with gzip.open(root/f'r{mate}.fastq.gz','wt') as h:h.write('@read\nACGT\n+\nIIII\n')
    fields = (['sample-id', 'forward-absolute-filepath', 'reverse-absolute-filepath']
              if layout == 'PE' else ['sample-id', 'absolute-filepath'])
    values=['S1','${FASTQ_ROOT}/r1.fastq.gz']+(['${FASTQ_ROOT}/r2.fastq.gz'] if layout=='PE' else [])
    write_tsv(root/'reads.tsv',fields,[dict(zip(fields,values))])
    write_tsv(root/'meta.tsv',['sample-id','group'],[{'sample-id':'S1','group':'control'}])
    (root/'classifier.qza').write_text('mock classifier')
    cfg=dict(prefix='test',manifest='reads.tsv',metadata='meta.tsv',fastq_root=str(root),layout=layout,denoiser=denoiser,
             trim=str(trim).lower(),denoise=str(denoise).lower(),finalize=str(finalize).lower(),picrust2=str(finalize).lower(),
             diversity=str(finalize).lower(),classifier='classifier.qza',p_front_f='ACGT',p_front_r='TGCA')
    write_tsv(root/'config.tsv',['parameter','value'],[{'parameter':k,'value':v} for k,v in cfg.items()])
    return root/'config.tsv'


def main():
    with tempfile.TemporaryDirectory(prefix='16s-nextflow-test-') as tmp:
        root=Path(tmp);bin_dir=root/'bin';bin_dir.mkdir()
        for tool in ('qiime','biom','picrust2_pipeline.py'):
            p=bin_dir/tool;p.write_text(MOCK);p.chmod(0o755)
        # The development machine has no HPC modules.sh; emulate only the module
        # initializer through a test-only process override and retain module load calls.
        mock_config=root/'mock-modules.config'
        mock_config.write_text('process { withName: ".*" { beforeScript = \'module() { echo "$*" >> "$MODULE_LOG"; }; export -f module\' } }\n')
        env=dict(os.environ,MODULE_LOG=str(root/'modules.log'),PATH=str(bin_dir)+os.pathsep+os.environ['PATH'],COMMAND_LOG=str(root/'commands.jsonl'))
        for name,layout,denoiser,trim,finalize,denoise in [
            ('paired','PE','paired',True,True,True),
            ('single','SE','single',False,False,True),
            ('pyro','SE','pyro',False,False,True),
            ('quality','SE','single',True,False,False)]:
            folder=root/name
            cfg=fixture(folder,layout,denoiser,trim,finalize,denoise)
            command=['nextflow','run',str(ROOT/'main.nf'),'--config',str(cfg),'--outdir',str(folder/'results'),
                     '-c',str(mock_config),'-work-dir',str(folder/'work'),'-ansi-log','false','-with-trace',str(folder/'trace.tsv')]
            if name == 'paired':
                # CLI flags must override disabled optional stages in the study TSV.
                cfg.write_text(cfg.read_text().replace('diversity\ttrue', 'diversity\tfalse')
                               .replace('picrust2\ttrue', 'picrust2\tfalse'))
                command += ['--diversity', 'true', '--picrust2', 'true']
            subprocess.run(command,cwd=folder,env=env,check=True)
            with (folder/'trace.tsv').open() as h:tasks=list(csv.DictReader(h,delimiter='\t'))
            assert len(tasks)==(8 if finalize else 3 if denoise else 2),tasks
            assert all(t['status']=='COMPLETED' for t in tasks),tasks
            study = folder/'results/test'
            assert (study/'qza/01-import/demux.qza').exists()
            assert (study/'reports/01-import/demux.qzv').exists()
            assert (study/'reports/01-import/quality/metadata.tsv').exists()
            if trim:
                assert (study/'qza/02-trim/demux.qza').exists()
                assert (study/'reports/02-trim/quality/metadata.tsv').exists()
            if denoise:
                assert (study/'qza/03-denoise/table.qza').exists()
                assert (study/'reports/03-denoise/exported-denoising-stats/metadata.tsv').exists()
            if name == 'quality':
                command[command.index('-with-trace')+1] = str(folder/'resume.tsv')
                subprocess.run(command+['-resume'], cwd=folder, env=env, check=True)
                with (folder/'resume.tsv').open() as h: resumed=list(csv.DictReader(h,delimiter='\t'))
                assert not resumed,resumed

            if finalize:
                assert (study/'reports/04-finalize/exported-feature-table/ASV_table.fixed.tsv').read_text().startswith('OTU ID')
                for artifact in ('taxonomy.qza', 'rooted-tree.qza', 'core-metrics-results/shannon_vector.qza'):
                    assert (study/'qza/04-finalize'/artifact).exists(), artifact
                assert (study/'reports/04-finalize/alpha-rarefaction.qzv').exists()
                assert (study/'reports/04-finalize/core-metrics-results/emperor.qzv').exists()
                assert (study/'reports/05-picrust2/KO_predicted.tsv.gz').exists()
            assert not any(path.suffix == '.qza' for path in (study/'reports').rglob('*'))
            assert all(path.suffix == '.qza' for path in (study/'qza').rglob('*') if path.is_file())
            assert {path.name for path in study.iterdir()} == {'inputs', 'reports', 'qza'}
            published = list((folder/'results/test').rglob('*'))
            assert not any(path.is_symlink() for path in published), published
            artifacts = {path: path.read_bytes() for path in published if path.is_file()}
            shutil.rmtree(folder/'work')
            assert all(path.read_bytes() == contents for path, contents in artifacts.items())
            if name == 'paired':
                def rerun(label, extra=()):
                    command[command.index('-with-trace')+1] = str(folder/f'{label}.tsv')
                    subprocess.run(command+list(extra),cwd=folder,env=env,check=True)
                    with (folder/f'{label}.tsv').open() as h:
                        return list(csv.DictReader(h,delimiter='\t'))
                before=(root/'commands.jsonl').read_text()
                assert not rerun('published-reuse')
                assert (root/'commands.jsonl').read_text()==before
                # Missing taxonomy report reruns taxonomy alone; zero bytes also count as missing.
                (study/'reports/04-finalize/taxa-bar-plots.qzv').write_bytes(b'')
                partial=rerun('partial-taxonomy')
                assert len(partial)==1 and partial[0]['name'].startswith('AMPLICON_16S:TAXONOMY'),partial
                # Published artifacts must be wired into partially rerun branches.
                (study/'qza/04-finalize/core-metrics-results/shannon_vector.qza').unlink()
                partial=rerun('partial-diversity')
                assert len(partial)==1 and 'DIVERSITY' in partial[0]['name'],partial
                (study/'reports/04-finalize/exported-rep-seqs/dna-sequences.fasta').unlink()
                partial=rerun('partial-export')
                assert len(partial)==2 and all('EXPORT_FEATURES' in t['name'] or 'PICRUST2' in t['name'] for t in partial),partial
                # Missing denoising output invalidates every dependent stage.
                (study/'qza/03-denoise/table.qza').unlink()
                partial=rerun('partial-denoise')
                assert len(partial)==6,partial
                assert not any('IMPORT_READS' in t['name'] or 'TRIM_READS' in t['name'] for t in partial)
                # Rewrite must execute all enabled tools even with -resume and existing work.
                (study/'qza/01-import/demux.qza').write_text('stale artifact')
                rewritten=rerun('rewrite',['--rewrite','true','-resume'])
                assert len(rewritten)==8 and all(t['status']=='COMPLETED' for t in rewritten),rewritten
                assert (study/'qza/01-import/demux.qza').read_text()=='mock imported reads'
                rewritten=rerun('rewrite-again',['--rewrite','true','-resume'])
                assert len(rewritten)==8 and all(t['status']=='COMPLETED' for t in rewritten),rewritten
        loads=(root/'modules.log').read_text().splitlines()
        assert 'load qiime2/2021.4.0' in loads, loads
        assert 'load Picrust2/14DEC22' in loads, loads
        for module in (ROOT/'modules').glob('*.nf'):
            assert "beforeScript 'source /etc/profile.d/modules.sh'" in module.read_text()
        assert not (ROOT/'bin/run_stage.py').exists()
        assert 'process ' not in (ROOT/'main.nf').read_text()
        assert not any((ROOT/name).exists() for name in ('configs','manifests','metadata','evidence'))
        commands=[json.loads(line) for line in (root/'commands.jsonl').read_text().splitlines()]
        assert any('denoise-paired' in c for c in commands)
        assert any('denoise-single' in c for c in commands)
        assert any('denoise-pyro' in c for c in commands)
        assert any('trim-paired' in c and '--p-minimum-length' in c for c in commands)
        assert any('trim-single' in c for c in commands)
        trims = [c for c in commands if 'trim-paired' in c or 'trim-single' in c]
        assert all(not any(a.startswith('--p-adapter') for a in c) for c in trims)
        assert all('--p-front-f' in c and '--p-front-r' in c for c in trims if 'trim-paired' in c)
        assert all('--p-front' in c and '--p-front-r' not in c for c in trims if 'trim-single' in c)
        # Exercise config and input failures through the real Groovy entry point.
        folder = root/'validation'
        cfg = fixture(folder, 'PE', 'paired', True, False)
        def validate(expected=None):
            result = subprocess.run(['nextflow','run',str(ROOT/'main.nf'),'--config',str(cfg),
                '--validate_only','--outdir',str(folder/'results'),'-work-dir',str(folder/'work')],
                cwd=folder,env=env,text=True,capture_output=True)
            if expected:
                assert result.returncode != 0 and expected in result.stdout + result.stderr, result.stdout + result.stderr
            else:
                assert result.returncode == 0, result.stdout + result.stderr
                assert (folder/'results/test/inputs/validation.tsv').exists()
            assert 'Submitted process' not in result.stdout + result.stderr
        before = (root/'commands.jsonl').read_text()
        validate()
        original = cfg.read_text()
        cfg.write_text(original.replace('p_front_r\tTGCA', 'p_front_r\t'))
        validate('requires p_front_r')
        cfg.write_text(original + 'trim\ttrue\n')
        validate('Duplicate config key')
        cfg.write_text(original)
        manifest = (folder/'reads.tsv').read_text()
        (folder/'reads.tsv').write_text(manifest + manifest.splitlines()[1] + '\n')
        validate('duplicate sample-id')
        (folder/'reads.tsv').write_text(manifest)
        (folder/'meta.tsv').write_text('sample-id\tgroup\nOther\tcontrol\n')
        validate('missing manifest samples')
        assert (root/'commands.jsonl').read_text() == before
        # Validator must stop a partial download before invoking any biological tools.
        (root/'single/r1.fastq.gz').unlink()
        failed = subprocess.run(['nextflow','run',str(ROOT/'main.nf'),'--config',str(root/'single/config.tsv'),
            '--validate_only','--outdir',str(root/'invalid')], cwd=root, env=env, text=True, capture_output=True)
        assert failed.returncode != 0 and 'missing/empty' in failed.stdout + failed.stderr, failed.stdout + failed.stderr
        print('PASS: modular structure, HPC module loads, PE full workflow, SE no-trim, 454 pyro, QC-only, PICRUSt2/diversity, strict missing-input validation')


if __name__=='__main__':main()
