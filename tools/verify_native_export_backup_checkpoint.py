#!/usr/bin/env python3
"""Verify local managed export/backup subset evidence and preservation, not app/release acceptance."""
from __future__ import annotations
import argparse
import ast
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
PRIMARY = Path('/Users/lesz/Developer/Aurelian_v2')
PREFIX = 'docs/evidence/operator-engine-foundations/'
DOC = 'docs/decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_EXPORT_BACKUP_CHECKPOINT.md'
REPORT = PREFIX+'native-export-backup-verification.json'


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def command(*values: str) -> str:
    return subprocess.check_output(list(values), env={**os.environ, 'GIT_OPTIONAL_LOCKS': '0'}, text=True, timeout=45).strip()


def git(root: Path, *values: str) -> bytes:
    return subprocess.check_output(['git', '-C', str(root), *values], env={**os.environ, 'GIT_OPTIONAL_LOCKS': '0'}, timeout=45)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--evidence-root', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    evidence = args.evidence_root.resolve(); output = args.output.resolve()
    assert ROOT.resolve() == evidence/'checkout'
    if output.exists(): parser.error('Verification output must be new')
    baseline = json.loads((evidence/'baseline.json').read_text())
    assert git(ROOT, 'rev-parse', 'HEAD').decode().strip() == baseline['base']
    assert git(ROOT, 'branch', '--show-current').decode().strip() == baseline['branch']
    prior = Path(baseline['prior_worktree'])
    prior_index = Path(git(prior, 'rev-parse', '--path-format=absolute', '--git-path', 'index').decode().strip())
    assert sha(prior_index) == baseline['prior_index_sha256']
    for path in baseline['paths']:
        expected = git(ROOT, 'show', baseline['tree']+':'+path)
        assert (prior/path).read_bytes() == expected, ('Prior worktree changed', path)
    primary_before = json.loads((evidence/'primary-before.json').read_text())
    assert git(PRIMARY, 'rev-parse', 'HEAD').decode().strip() == primary_before['head']
    assert git(PRIMARY, 'branch', '--show-current').decode().strip() == primary_before['branch']
    assert sha(PRIMARY/'.git/index') == primary_before['index_sha256']
    assert git(PRIMARY, 'status', '--porcelain=v1', '-z').hex() == primary_before['status']
    for path, digest in primary_before['dirty_tracked_sha256'].items():
        assert (sha(PRIMARY/path) if (PRIMARY/path).exists() else None) == digest
    changed = {'sources/ContextWorkflow/ContextNativeMutationCoordinator.swift',
               'ModernTests/ContextNativeMutationCoordinatorTests.swift',
               'docs/decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_COORDINATOR_CONTRACT.md',
               PREFIX+'README.md', 'docs/plans/AURELIAN_OPERATOR_ENGINE_TODO.md',
               'docs/plans/AURELIAN_OPERATOR_ENGINE_INTEGRATION_PLAN.md'}
    historical = {}
    for path in baseline['paths']:
        if path not in changed:
            assert (ROOT/path).read_bytes() == git(ROOT, 'show', baseline['tree']+':'+path), ('Historical path changed', path)
            historical[path] = sha(ROOT/path)
    for path in [PREFIX+'backup-recovery-authority-acceptance.json', PREFIX+'recovery-authority-acceptance-coverage.json']:
        assert (ROOT/path).read_bytes() == git(ROOT, 'show', baseline['base']+':'+path)
        historical[path] = sha(ROOT/path)
    artifacts = {}
    def load(name: str, source_root: Path = ROOT) -> dict:
        path = evidence/name; data = json.loads(path.read_text())
        artifacts[name] = sha(path)
        for key in ('source_sha256', 'sources_sha256'):
            for source, digest in data.get(key, {}).items(): assert sha(source_root/source) == digest, (name, source)
        folder = path.parent
        for log, digest in data.get('logs_sha256', {}).items(): assert sha(folder/log) == digest, (name, log)
        return data
    native = load('export-strong-native/result.json')
    assert native['baseline_compile_exit'] == native['compile_exit'] == native['run_exit'] == 0
    assert native['executions'] == 46 and native['failures'] == native['skipped'] == 0 and len(native['fixture_completions']) == 88
    repeated = load('export-strong-repeat/result.json')
    assert repeated['repetitions'] == 10 and repeated['executions'] == 460 and repeated['fixture_completions'] == 880
    assert all(run['executions'] == 46 and run['failures'] == run['skipped'] == 0 and run['fixture_completions'] == 88 for run in repeated['runs'])
    for name, count in [('export-strong-controls/result.json', 5), ('export-incumbent-controls/result.json', 4),
                        ('export-publication-controls/result.json', 4)]:
        data = load(name); assert data['controls_completed'] == len(data['records']) == count
        for record in data['records']:
            assert record['compiled'] and record['intended_assertion_failed']
            assert sorted(candidate for _, candidate in record['fixture_completions']) == ['bundle', 'sqlite']
            control = Path(name).parent/record['control']
            assert sha(evidence/control/'evidence/result.json') == record['evidence_sha256']
            assert sha(evidence/control/'checkout/sources/ContextWorkflow/ContextNativeMutationCoordinator.swift') == record['variant_source_sha256']
            nested = load(str(control/'evidence/result.json'), source_root=evidence/control/'checkout')
            assert nested['compile_exit'] == 0 and nested['run_exit'] == 1
            assert nested['intended_failed_test'] == record['test'] and nested['failures'] == record['failures'] > 0
            assert nested['fixture_completions'] == record['fixture_completions']
    types = load('export-type-guards/result.json')
    assert types['cases_completed'] == len(types['records']) == 5
    for record in types['records']:
        assert record['baseline_compiled'] and record['intended_type_refusal'] and record['compile_exit'] != 0
        folder = evidence/'export-type-guards'/record['case']
        assert sha(folder/'main.swift') == record['source_sha256']
        assert sha(folder/'compile.log') == record['log_sha256']
        diagnostic = (folder/'compile.log').read_text()
        assert record['source_type'] in diagnostic and record['target_type'] in diagnostic
        assert ('requires that' if record['target_type'] == 'Encodable' else 'cannot convert value of type') in diagnostic
        assert not re.search(r'SDK is not supported|failed to build module|cannot find.*in scope', diagnostic)
        artifacts[str((folder/'compile.log').relative_to(evidence))] = record['log_sha256']
    artifacts['export-type-guards/baseline/compile.log'] = sha(evidence/'export-type-guards/baseline/compile.log')
    death = load('export-death-regression/result.json')
    assert death['process_death_cases_completed'] == 10 and death['app_or_power_loss_claim'] is False
    retention = load('regressions/retention'); authority = load('regressions/authority'); scheduling = load('regressions/scheduling.json')
    assert retention['status'] == 'passed' and retention['source_unchanged_during_run']
    assert len(retention['native_runs']) == 1 and retention['native_runs'][0]['executions'] == 16
    assert len(authority['intact_runs']) == 1 and authority['intact_runs'][0]['executions'] == 27
    assert authority['intact_runs'][0]['failures'] == authority['intact_runs'][0]['skipped'] == 0
    assert scheduling['status'] == 'passed' and len(scheduling['controls']) == 6
    assert all(record['expected_result_observed'] for record in scheduling['controls'])
    for name, counts in [('authored-identity.log', [('95','0'),('3','0')]), ('backup.log', [('15','0')])]:
        text = (evidence/'regressions'/name).read_text()
        assert re.findall(r'Executed (\d+) tests?, with (\d+) failures', text) == counts
        artifacts['regressions/'+name] = sha(evidence/'regressions'/name)
    node = (evidence/'regressions/source-node.log').read_text()
    for key, count in [('tests',24),('pass',24),('fail',0),('skipped',0),('cancelled',0)]: assert re.search(r'^# '+key+' '+str(count)+'$', node, re.M)
    artifacts['regressions/source-node.log'] = sha(evidence/'regressions/source-node.log')
    red = json.loads((evidence/'export-api-red/verification.json').read_text())
    assert red['baseline_compiled'] and red['observed_missing_members'] == ['authoredExportPreview','backupDiagnostic']
    assert red['missing_members_not_independently_diagnosed'] == ['observationExportPreview']
    assert sha(evidence/'export-api-red/test-source.swift') == red['test_sha256']
    assert sha(evidence/'export-api-red/coordinator-source.swift') == red['coordinator_sha256']
    assert sha(evidence/'export-api-red/compile.log') == red['compile_log_sha256']
    artifacts['export-api-red/verification.json'] = sha(evidence/'export-api-red/verification.json')
    source = (ROOT/'sources/ContextWorkflow/ContextNativeMutationCoordinator.swift').read_text()
    begin = source.index('let (authoredBytes, observationBytes) = try observationBackend.physical.withLockedSnapshot')
    end = source.index('try fault?(.afterBackupPairCapture)', begin)
    callbacks = source[begin:end]
    for forbidden in ['fault?', 'Self.snapshot(', 'machine.', 'store.', 'admission.', 'ManagedEnvelope.decode', 'AuthoredWorkCodec', 'ContextWorkHash']:
        assert forbidden not in callbacks, forbidden
    for schema in ['aurelian.fixture-managed-export-preview.v1', 'aurelian.native-observation.archive.v1']:
        assert schema in source
    for path in ['tools/native_backup_lock_probe.py', 'tools/test_native_export_backup_controls.py',
                 'tools/test_native_export_backup_type_guards.py', 'tools/verify_native_export_backup_checkpoint.py']:
        ast.parse((ROOT/path).read_text())
    docs = [DOC, 'docs/decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_COORDINATOR_CONTRACT.md',
            PREFIX+'README.md', 'docs/plans/AURELIAN_OPERATOR_ENGINE_TODO.md', 'docs/plans/AURELIAN_OPERATOR_ENGINE_INTEGRATION_PLAN.md']
    for path in docs:
        text = (ROOT/path).read_text()
        for link in re.findall(r'\]\(([^)]+)\)', text):
            target = link.split('#')[0]
            if not target or '://' in target: continue
            resolved = (ROOT/path).parent/target
            assert resolved.exists() or resolved.resolve() == (ROOT/REPORT).resolve(), (path, link)
    todo = (ROOT/'docs/plans/AURELIAN_OPERATOR_ENGINE_TODO.md').read_text()
    ids = re.findall(r'^(?:-|\|) \[[ x]\] ([A-Z]+\d+)(?: —| \|)', todo, re.M)
    assert len(ids) == len(set(ids)) == 195
    assert sorted(value for value in ids if re.fullmatch(r'R\d+', value)) == [f'R{index:02d}' for index in range(1,49)]
    assert sorted(value for value in ids if re.fullmatch(r'T\d+', value)) == [f'T{index:02d}' for index in range(1,19)]
    assert all(re.search(r'^- \[ \] M'+f'{index:02d}'+r' —', todo, re.M) for index in range(8,16))
    assert len(re.findall(r'^\| G-[A-Z]+ \| \[ \]', todo, re.M)) == 6
    git(ROOT, 'diff', '--check'); git(ROOT, 'diff', '--cached', '--check')
    pbx = command('plutil', '-lint', str(ROOT/'iTerm2.xcodeproj/project.pbxproj')); assert 'OK' in pbx
    paths = sorted(set(baseline['paths']) | changed | {DOC, 'tools/native_backup_lock_probe.py',
        'tools/test_native_export_backup_controls.py','tools/test_native_export_backup_type_guards.py',
        'tools/verify_native_export_backup_checkpoint.py', 'tests/aurelian_sidebar_rename_test.mjs',
        'tests/aurelian_build_ci_contract_test.mjs','tests/aurelian_workspace_restoration_test.mjs'})
    report = {'scope': __doc__, 'status': 'passed', 'base': baseline['base'], 'baseline_staged_tree': baseline['tree'],
        'staged_tree_before_verification_report': git(ROOT, 'write-tree').decode().strip(),
        'source_sha256': {path: sha(ROOT/path) for path in paths}, 'artifacts_sha256': artifacts,
        'results': {'native_tests':46,'repeated_executions':460,'backend_fixture_completions':880,
            'export_guard_variants':5,'type_refusals':5,'retained_guard_variants':8,'existing_SIGKILL_reopen_cases':10,
            'authored':95,'identity':3,'backup':15,'retention':16,'authority':27,'node_source_tests':24},
        'primary_preserved': {'head':primary_before['head'],'branch':primary_before['branch'],
            'index_sha256':primary_before['index_sha256'],'status_identical':True,'dirty_tracked_content_identical':True},
        'prior_worktree_preserved': {'path':str(prior),'index_sha256':baseline['prior_index_sha256'],'staged_paths':len(baseline['paths'])},
        'historical_artifacts_unchanged': historical, 'api_red':red, 'todo_unique_ids':len(ids),
        'pbx_syntax':pbx,'evidence_root':str(evidence),
        'preserved_attempts': ['export-first-green','export-expanded-first','export-expanded-second',
            'export-expanded-green','export-final-native','export-repeat','export-controls',
            'export-final-verifier-first-failure.log'],
        'limits': ['MC18 scoped-preview and MC19 non-grant diagnostic/legacy-rejection subsets only',
            'S1/full MC coverage, typed unknown/lifecycle delivery, full matching native/hosted and independent review pending',
            'No eligible managed backup/certification/restore, app wiring, migration, live-data use, provider enrollment or Twin child runner',
            'No commit/push; logical purge and SIGKILL are not secure erasure or power-loss/app recovery proof']}
    output.write_text(json.dumps(report, indent=2)+'\n')
    print(json.dumps({'status':report['status'],'results':report['results'],'todo_unique_ids':len(ids),'output':str(output)}, indent=2))


if __name__ == '__main__': main()
