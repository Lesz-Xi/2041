#!/usr/bin/env python3
"""Managed final-publication S3 controls in disposable copies, not app/release proof."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
from test_native_mutation import ROOT, SOURCE, TEST, NATIVE


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    out = args.output.resolve()
    if out.exists(): parser.error('Evidence directory must be new')
    out.mkdir(mode=0o700)
    paths = NATIVE + ['sources/ContextWorkflow/ContextRecoveryAuthority.swift', SOURCE, TEST]
    before = {p: hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in paths}
    controls = [
        ('S3-final-authority-stamps',
         'guard candidate.authorityDigest == authorityDigest, candidate.checkpoint == checkpoint else {\n                return ticket.rejectStalePublication()\n            }',
         '_ = authorityDigest; _ = checkpoint // Disposable final-stamp removal.',
         'testManagedFinalPublicationRejectsPersistedDenialWithPayloadStillPresent'),
        ('S3-observation-physical-stamp',
         'candidate.checkpoint == checkpoint',
         'candidate.checkpoint.authoredDigest == checkpoint.authoredDigest /* Disposable observation stamp removal. */',
         'testManagedPublicationRejectsChangedObservationPhysicalStamp'),
        ('S3-shared-final-gate',
         'guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { close(fd); throw NativeMutationFailure.busy }',
         'guard fd >= 0 else { close(fd); throw NativeMutationFailure.busy } // Disposable shared gate removal.',
         'testManagedPublicationGateExcludesIndependentDenialThroughSlot'),
        ('S3-request-ticket-binding',
         'candidate.bindingID == binding.id, ticket.id == binding.ticketID,',
         'candidate.bindingID == binding.id, /* Disposable ticket identity removal. */',
         'testManagedPublicationRejectsReopenedClientAndBorrowedTicket'),
    ]
    records = []
    for name, old, new, test in controls:
        copy = out/name/'checkout'; copy.mkdir(parents=True, mode=0o700)
        for path in paths:
            target = copy/path; target.parent.mkdir(parents=True, exist_ok=True); shutil.copyfile(ROOT/path, target)
        for path in (ROOT/'tools').glob('*.py'):
            target = copy/'tools'/path.name; target.parent.mkdir(parents=True, exist_ok=True); shutil.copyfile(path, target)
        file = copy/SOURCE; text = file.read_text()
        assert text.count(old) == 1, (name, text.count(old))
        file.write_text(text.replace(old, new))
        command = [sys.executable, str(copy/'tools/test_native_mutation.py'), '--output', str(out/name/'evidence'),
                   '--select', test, '--expect-test-failure']
        run = subprocess.run(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=400)
        (out/name/'driver.log').write_text(run.stdout)
        assert run.returncode == 0, (name, run.stdout[-6000:])
        report = json.loads((out/name/'evidence/result.json').read_text())
        assert report['compile_exit'] == 0 and report['run_exit'] == 1 and report['intended_failed_test'] == test
        assert sorted(candidate for _, candidate in report['fixture_completions']) == ['bundle', 'sqlite']
        records.append({'control': name, 'test': test, 'compiled': True, 'intended_assertion_failed': True,
                        'failures': report['failures'], 'fixture_completions': report['fixture_completions'],
                        'variant_source_sha256': hashlib.sha256(file.read_bytes()).hexdigest(),
                        'evidence_sha256': hashlib.sha256((out/name/'evidence/result.json').read_bytes()).hexdigest()})
        print(name, 'intended failures', report['failures'], flush=True)
    for name, value in before.items(): assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest() == value
    report = {'scope': __doc__, 'source_sha256': before, 'controls_completed': len(records),
              'records': records, 'limits': ['S1 remains unexecuted', 'No managed general writers or app-host wiring',
                                           'Independent fixture instances, not hostile filesystem authentication']}
    (out/'result.json').write_text(json.dumps(report, indent=2)+'\n')
    print(json.dumps({'controls_completed': len(records), 'output': str(out)}, indent=2))


if __name__ == '__main__': main()
