#!/usr/bin/env python3
"""Verify the owned final-publication increment; never infer app or release acceptance."""
from __future__ import annotations
import argparse
import ast
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
from test_native_mutation import ROOT, SOURCE, TEST


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--evidence-parent', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    parent = args.evidence_parent.resolve(); output = args.output.resolve()
    if output.exists(): parser.error('Output must be new; historical evidence is immutable')
    evidence = {}
    def load(name: str) -> dict:
        path = parent/name
        evidence[name] = {'path': str(path), 'sha256': digest(path)}
        return json.loads(path.read_text())
    intact = load('publication-expanded-green/result.json')
    repeated = load('publication-repetitions/result.json')
    s3 = load('publication-sensitivity/result.json')
    mutation = load('current-mutation-sensitivity/result.json')
    death = load('publication-death-regression/result.json')
    authority = load('incumbent-authority.json')
    retention = load('incumbent-retention.json')
    scheduling = load('incumbent-publication-controls.json')
    red = load('publication-api-red/api-red-verification.json')
    recovery = load('recovery-manifest.json')
    assert intact['compile_exit'] == intact['run_exit'] == 0
    assert intact['executions'] == 32 and intact['failures'] == intact['skipped'] == 0
    assert len(intact['fixture_completions']) == 60
    assert repeated['executions'] == 320 and repeated['backend_completions'] == 600 and len(repeated['runs']) == 10
    assert digest(parent/'publication-expanded-green/tests') == repeated['binary_sha256']
    for report in (intact, repeated, s3, mutation, death):
        for name, value in report['source_sha256'].items(): assert digest(ROOT/name) == value, name
    for report in (authority, retention, scheduling):
        hashes = report.get('source_sha256', report.get('sources_sha256', {}))
        assert hashes, 'Missing source provenance'
        for name, value in hashes.items(): assert digest(ROOT/name) == value, name
    for report in (s3, mutation):
        assert report['controls_completed'] == 4
        for row in report['records']:
            assert row['compiled'] and row['intended_assertion_failed'] and row['failures'] > 0
            assert sorted(candidate for _, candidate in row['fixture_completions']) == ['bundle', 'sqlite']
    assert death['process_death_cases_completed'] == 10 and not death['app_or_power_loss_claim']
    assert authority['intact_runs'][0]['executions'] == 27 and authority['intact_runs'][0]['failures'] == authority['intact_runs'][0]['skipped'] == 0
    assert retention['native_runs'][0]['executions'] == 16 and retention['native_runs'][0]['failures'] == 0
    assert len(scheduling['controls']) == 6 and all(row['expected_result_observed'] for row in scheduling['controls'])
    assert red['baseline_compiled'] and red['driver_exit'] == 1 and red['observed_missing_member'] == 'makeSelectedReadSlot'
    assert digest(parent/'publication-api-red/test-source.swift') == red['test_sha256']
    assert digest(parent/'publication-api-red/compile.log') == red['compile_log_sha256']
    assert 'no member \'makeSelectedReadSlot\'' in (parent/'publication-api-red/compile.log').read_text()
    tests = re.findall(r'^    func (test\w+)\(', (ROOT/TEST).read_text(), re.M)
    assert len(tests) == len(set(tests)) == 32
    new_tests = [name for name in tests if name.startswith('testManaged')]; assert len(new_tests) == 12
    for log in ('incumbent-authored-regression.log', 'incumbent-backup-regression.log', 'source-regressions.log'):
        path = parent/log; evidence[log] = {'path': str(path), 'sha256': digest(path)}
    authored = (parent/'incumbent-authored-regression.log').read_text()
    assert 'Executed 95 tests, with 0 failures' in authored and 'Executed 3 tests, with 0 failures' in authored
    assert 'Executed 15 tests, with 0 failures' in (parent/'incumbent-backup-regression.log').read_text()
    node = (parent/'source-regressions.log').read_text()
    assert re.search(r'^# tests 22$', node, re.M) and re.search(r'^# pass 22$', node, re.M)
    assert re.search(r'^# fail 0$', node, re.M) and re.search(r'^# skipped 0$', node, re.M)
    for name in ('tools/test_native_publication_controls.py', 'tools/verify_native_publication_checkpoint.py'):
        ast.parse((ROOT/name).read_text())
    env = {**os.environ, 'GIT_OPTIONAL_LOCKS': '0'}
    def git(root: Path, *args: str) -> bytes:
        return subprocess.check_output(['git', '-C', str(root), *args], env=env, timeout=15)
    primary = Path('/Users/lesz/Developer/Aurelian_v2')
    before = json.loads((parent/'primary-before.json').read_text())
    assert git(primary, 'rev-parse', 'HEAD').decode().strip() == before['head']
    assert git(primary, 'branch', '--show-current').decode().strip() == before['branch']
    assert git(primary, 'status', '--porcelain=v1', '-z').hex() == before['status']
    assert digest(primary/'.git/index') == before['index_sha256']
    for name, value in before['dirty_tracked_sha256'].items():
        path = primary/name; assert (digest(path) if path.exists() else None) == value, name
    historical = ['docs/evidence/operator-engine-foundations/native-mutation-vertical-slice-verification.json',
                  'docs/evidence/operator-engine-foundations/mutation-contract-codec-review.json',
                  'docs/decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_VERTICAL_SLICE_CHECKPOINT.md']
    for name in historical:
        assert (ROOT/name).read_bytes() == git(ROOT, 'show', recovery['recovered_tree']+':'+name)
    for flag in ([], ['--cached']): git(ROOT, 'diff', *flag, '--check')
    plist = subprocess.run(['plutil', '-lint', str(ROOT/'iTerm2.xcodeproj/project.pbxproj')], capture_output=True, text=True, timeout=15)
    assert plist.returncode == 0, plist.stdout+plist.stderr
    report = {'schema': 'aurelian.native-final-publication.fixture-verification.v1',
        'scope': __doc__, 'verified_at': datetime.now(timezone.utc).isoformat(),
        'worktree': str(ROOT), 'branch': git(ROOT, 'branch', '--show-current').decode().strip(),
        'base': git(ROOT, 'rev-parse', 'HEAD').decode().strip(), 'recovered_prior_index_tree': recovery['recovered_tree'],
        'source_sha256': intact['source_sha256'],
        'harness_sha256': {name: digest(ROOT/name) for name in ('tools/test_native_mutation.py', 'tools/test_native_publication_controls.py', 'tools/verify_native_publication_checkpoint.py')},
        'new_tests': new_tests, 'native': {'unique_tests': 32, 'new_tests': 12, 'runs': 10, 'executions': 320,
            'backend_fixture_completions': 600, 'failures': 0, 'skipped': 0},
        'S3': s3['records'], 'S2_S4_S5_S6': mutation['records'], 'unexecuted_contract_controls': ['S1'],
        'per_harness_noncoverage_note': 'The unchanged four-control harness still lists S3 as not covered by that harness; separate S3 evidence is above. It is not an overall S3 failure or six-of-six acceptance.',
        'api_red': red,
        'regressions': {'authored_work': 95, 'native_project_identity': 3, 'authority': 27, 'retention': 16,
            'backup_pair': 15, 'selected_scheduling_positive_cases': 5, 'selected_scheduling_guard_variants': 5,
            'SIGKILL_reopen_cases': 10, 'node_source_tests': 22},
        'primary_preserved': {'head': before['head'], 'branch': before['branch'], 'index_sha256': before['index_sha256'],
            'status_identical': True, 'dirty_tracked_content_identical': True},
        'historical_artifacts_unchanged': {name: digest(ROOT/name) for name in historical}, 'evidence': evidence,
        'limits': ['MC16 selected-read publication subset, not complete MC01–MC28 acceptance',
            'S1 remains unexecuted; full Xcode/hosted matching-head verification remains pending',
            'No app-host/Sidebar wiring, managed general writer or eligible backup/certification implementation',
            'No consumer callback; preparation and publication are separate synchronous background-only calls',
            'Already-published authored copies are not recalled or current observation admission',
            'Per-client 32 live slots and page/deadline bounds are not scheduler/global memory/fairness guarantees',
            'Independent fixture gate races are not hostile filesystem authentication; SIGKILL is not power loss',
            'No commit/push, enablement, migration, provider enrollment, live data or release approval']}
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open('x') as file: file.write(json.dumps(report, indent=2)+'\n')
    print(json.dumps({'native_executions': 320, 'backend_completions': 600, 'S3_variants': 4,
                      'S1_pending': True, 'primary_preserved': True, 'output': str(output)}, indent=2))


if __name__ == '__main__': main()
