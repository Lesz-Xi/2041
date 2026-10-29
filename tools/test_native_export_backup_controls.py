#!/usr/bin/env python3
"""Disposable managed export/backup guard controls; not app, eligible backup or certification proof."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
from test_native_mutation import ROOT, SOURCE, TEST, NATIVE


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    if output.exists(): parser.error('Evidence directory must be new')
    output.mkdir(mode=0o700)
    paths = NATIVE + ['sources/ContextWorkflow/ContextRecoveryAuthority.swift', SOURCE, TEST,
                      'tools/native_backup_lock_probe.py']
    before = {path: digest(ROOT/path) for path in paths}
    gate = 'guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { close(fd); throw NativeMutationFailure.busy }'
    controls = [
        ('E1-denied-payload', [(
            'guard !authority.retiredNamespaces.contains(.init(projectID: alias.projectID, namespaceID: alias.nativeAssociationID)) else {\n                    throw NativeMutationFailure.wrongScope\n                }',
            '_ = authority // Disposable privacy guard removal.')],
            'testManagedRejectedCleanupCannotExportDeniedPayloadOrDiagnoseBackup'),
        ('E2-unresolved-intent', [(
            'guard !authority.entries.contains(where: { $0.status == .intentRecorded || $0.status == .effectReserved || $0.status == .localUnknown }) else {\n            throw NativeMutationFailure.inconsistent\n        }',
            '// Disposable unresolved-intent guard removal.')],
            'testManagedUnresolvedEmptyNamespaceStillBlocksAllRootBackupDiagnostic'),
        ('E3-export-gate', [(gate, 'guard fd >= 0 else { close(fd); throw NativeMutationFailure.busy } // Disposable gate removal.')],
            'testManagedExportReturnHoldsSharedGateAgainstIndependentDenial'),
        ('E4-backup-gate', [(gate, 'guard fd >= 0 else { close(fd); throw NativeMutationFailure.busy } // Disposable gate removal.')],
            'testManagedBackupDiagnosticReturnHoldsSharedGateAgainstIndependentDenial'),
        ('E5-reservation-release', [(
            'return (authored, observations)',
            'try fault?(.afterBackupPairCapture) // Disposable hook-under-reservations violation.\n                return (authored, observations)'), (
            'try fault?(.afterBackupPairCapture)\n        let authored = try ManagedEnvelope.decode(authoredBytes, domain: .authored)',
            'let authored = try ManagedEnvelope.decode(authoredBytes, domain: .authored)')],
            'testManagedBackupCaptureReleasesBothReservationsBeforeValidationHook'),
    ]
    records = []
    for name, edits, test in controls:
        checkout = output/name/'checkout'
        checkout.mkdir(parents=True, mode=0o700)
        for path in paths:
            target = checkout/path; target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT/path, target)
        for path in (ROOT/'tools').glob('*.py'):
            target = checkout/'tools'/path.name; target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)
        source = checkout/SOURCE
        text = source.read_text()
        for old, new in edits:
            assert text.count(old) == 1, (name, text.count(old))
            text = text.replace(old, new)
        source.write_text(text)
        command = [sys.executable, str(checkout/'tools/test_native_mutation.py'), '--output', str(output/name/'evidence'),
                   '--select', test, '--expect-test-failure']
        run = subprocess.run(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=400)
        (output/name/'driver.log').write_text(run.stdout)
        assert run.returncode == 0, (name, run.stdout[-6000:])
        report = json.loads((output/name/'evidence/result.json').read_text())
        assert report['compile_exit'] == 0 and report['run_exit'] == 1 and report['intended_failed_test'] == test
        assert sorted(candidate for _, candidate in report['fixture_completions']) == ['bundle', 'sqlite']
        records.append({'control': name, 'test': test, 'compiled': True, 'intended_assertion_failed': True,
                        'failures': report['failures'], 'fixture_completions': report['fixture_completions'],
                        'variant_source_sha256': digest(source), 'evidence_sha256': digest(output/name/'evidence/result.json')})
        print(name, 'intended failures', report['failures'], flush=True)
    for path, value in before.items(): assert digest(ROOT/path) == value
    report = {'scope': __doc__, 'source_sha256': before, 'controls_completed': len(records), 'records': records,
              'limits': ['S1 remains unexecuted', 'No eligible managed backup writer/certification/restore path',
                         'Independent fixture instances and trusted physical controls, not hostile-filesystem authentication']}
    (output/'result.json').write_text(json.dumps(report, indent=2)+'\n')
    print(json.dumps({'controls_completed': len(records), 'output': str(output)}, indent=2))


if __name__ == '__main__': main()
