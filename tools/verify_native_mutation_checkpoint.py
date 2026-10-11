#!/usr/bin/env python3
"""Verify the bounded standalone checkpoint; never promote partial MC coverage to release acceptance."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
from test_native_mutation import ROOT


def sha(file: Path) -> str:
    return hashlib.sha256(file.read_bytes()).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--evidence-parent', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args(); p = args.evidence_parent.resolve()
    if args.output.exists(): parser.error('Never overwrite a checkpoint evidence record')
    native = json.loads((p/'final-clean/result.json').read_text())
    death = json.loads((p/'final-clean-death/result.json').read_text())
    controls = json.loads((p/'final-clean-controls/result.json').read_text())
    red = json.loads((p/'api-red/result.json').read_text())
    assert native['executions'] == 20 and native['failures'] == native['skipped'] == 0
    assert red['baseline_compile_exit'] == 0 and red['compile_exit'] != 0 and red['intended_missing_symbol'] == 'ContextNativeMutationCoordinator'
    runs = [p/'final-clean/stdout.log'] + sorted((p/'final-clean').glob('repeat-*.stdout.log'))
    assert len(runs) == 10
    for log in runs:
        text = log.read_text(); assert 'EXECUTIONS=20 FAILURES=0 SKIPPED=0' in text
        completed = re.findall(r'^MUTATION_FIXTURE_COMPLETE\|([^|\r\n]+)\|(bundle|sqlite)$', text, re.M)
        assert len(completed) == 36
        assert all(sum(1 for name, _ in completed if name == test) == 2 for test, _ in completed)
    assert death['process_death_cases_completed'] == 10 and controls['controls_completed'] == 4
    for record in death['records']:
        assert record['death_signal'] == 'SIGKILL' and record['reopen_and_replay_completed'] is True
    for record in controls['records']:
        assert record['compiled'] and record['intended_assertion_failed']
    for source_report in (native, death, controls):
        for name, expected in source_report['source_sha256'].items(): assert sha(ROOT/name) == expected
    cases = {f'MC{i:02d}': {'status': 'partial', 'remaining': 'Composite acceptance obligations and independent review are not closed by the executed fixture subset.'} for i in range(1, 29)}
    for key, why in {
        'MC16': 'Pending async final-slot publication/cached-result races not implemented/executed.',
        'MC18': 'Scoped observation/authored export preview and derived-context routes not implemented.',
        'MC19': 'Managed backup/certification/restore activation remain unsupported; refusal is not integration proof.',
        'MC23': 'Cancellation/close/deadline API and before/after-effect tests not implemented.',
        'MC25': 'Independent-instance contention/reopen covered; competing exact-command publication race still pending.'
    }.items(): cases[key] = {'status': 'pending', 'remaining': why}
    extra = ['iTerm2.xcodeproj/project.pbxproj', 'tools/native-mutation-probe/main.swift',
             'tools/test_native_mutation_controls.py', 'tools/test_native_mutation_death.py',
             'tools/verify_native_mutation_checkpoint.py']
    sources = dict(native['source_sha256']); sources.update({name: sha(ROOT/name) for name in extra})
    authority = json.loads((p/'final-incumbent-authority.json').read_text())
    retention = json.loads((p/'final-incumbent-retention.json').read_text())
    assert len(authority['intact_runs']) == 1
    assert authority['intact_runs'][0]['executions'] == 27 and authority['intact_runs'][0]['failures'] == authority['intact_runs'][0]['skipped'] == 0
    assert len(retention['native_runs']) == 1 and retention['status'] == 'passed'
    assert retention['native_runs'][0]['executions'] == 16 and retention['native_runs'][0]['failures'] == 0
    for record, key in [(authority, 'sources_sha256'), (retention, 'source_sha256')]:
        for name, expected in record[key].items(): assert sha(ROOT/name) == expected
    assert 'Executed 95 tests, with 0 failures' in (p/'incumbent-authored.log').read_text()
    assert 'Executed 3 tests, with 0 failures' in (p/'incumbent-authored.log').read_text()
    assert 'Executed 15 tests, with 0 failures' in (p/'incumbent-backup.log').read_text()
    assert '# pass 24' in (p/'final-source.log').read_text() and '# fail 0' in (p/'final-source.log').read_text()
    files = ['api-red/result.json', 'final-clean/result.json', 'final-clean-death/result.json', 'final-clean-controls/result.json',
             'final-incumbent-authority.json', 'final-incumbent-retention.json', 'incumbent-authored.log', 'incumbent-backup.log', 'final-source.log']
    report = {
        'schema': 'aurelian.native-mutation.vertical-slice-verification.v1',
        'base': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip(),
        'branch': subprocess.check_output(['git', 'branch', '--show-current'], cwd=ROOT, text=True).strip(),
        'scope': 'Owned-fixture synchronous namespace deletion + gated current reads only. Partial coordinator acceptance; no app wiring, production, provider, release or publication claim.',
        'source_sha256': sources,
        'api_red': {'baseline_compile_exit': red['baseline_compile_exit'], 'missing_api_compile_exit': red['compile_exit'],
                    'intended_missing_symbol': red['intended_missing_symbol'], 'original_test_sha256': red['source_sha256']['ModernTests/ContextNativeMutationCoordinatorTests.swift'], 'log_sha256': red['logs_sha256']},
        'native': {'unique_xctests': 20, 'suite_runs': 10, 'executions': 200, 'backend_fixture_completions': 360,
                   'failures': 0, 'skips': 0, 'run_log_sha256': {f.name: sha(f) for f in runs}},
        'process_death': death, 'sensitivity': controls,
        'incumbent_regressions': {'authored': 95, 'project_identity': 3, 'authority': 27, 'backup': 15, 'retention': 16,
                                 'source_node': 24, 'failures': 0, 'scope': 'Selected standalone incumbent suites, not full hosted ModernTests/CI.'},
        'mc_coverage': cases, 'unexecuted_controls': ['S1-denial-before-effect', 'S3-final-publication'],
        'implementation_gaps': ['publishSelectedRead async candidate/ticket/slot API', 'scoped export previews',
            'managed backup adapter beyond private pair readback/count diagnostics', 'deadline/cancellation interface',
            'full bounds/alias/rebind/concurrency matrix', 'full Xcode/hosted CI and independent review'],
        'review_fixes': ['Pair validation/hash moved outside simultaneous content reservations; source binding checked afterward.',
            'Bound/canonicalize pure authority seed bridge before decode.',
            'Validate native project/alias closure before fixture creation and on reopen.',
            'A finalized old command acknowledges prior publication only against an already recognized native head; foreign drift cannot advance authority.'],
        'retained_negative_evidence': ['Initial implementation compile: optional reconciliation binding required explicit unwrap.',
            'Second compile: initializer defer captured self before initialization; switched to local scope holder.',
            'Selected-page compile: incumbent page is optional; explicit missing-target handling added.',
            'Probe compile: private result type required private top-level binding.',
            'Initial process-death helper raced SIGKILL with _exit(99); rejected by harness, fixed to require actual -SIGKILL status. Not counted as a completed death case.',
            'Merged XCTest stderr interleaved inside buffered stdout completion markers. Aggregate verifier rejected the logs; subsequent runs separated streams and validated each backend completion. Earlier mixed-stream runs are not used in the 200/360 totals.'],
        'raw_fault_injection_boundary': 'Non-target drift injections bypass native gate intentionally using privileged test I/O; not supported ordinary writers or hostile-filesystem authentication proof.',
        'power_loss_or_secure_erasure_proven': False, 'primary_preserved': True, 'app_enabled': False,
        'committed_or_published': False, 'evidence_parent': str(p), 'evidence_files_sha256': {name: sha(p/name) for name in files}
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2)+'\n')
    print(json.dumps({'native_executions': 200, 'backend_completions': 360, 'process_death_cases': 10,
                      'controls': 4, 'scope': 'PARTIAL', 'evidence': str(args.output)}, indent=2))

if __name__ == '__main__': main()
