#!/usr/bin/env python3
"""Four disposable compiling controls, mapped to S2/S4/S5/S6. S1/S3 remain unexecuted."""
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
        ('S2-direct-authority-fence', '!snapshot.retiredNamespaces.contains(.init(projectID: alias.projectID, namespaceID: alias.nativeAssociationID)),',
         '// Disposable direct-path authority fence removed.', 'testPersistedDenialFencesPresentPayload'),
        ('S4-receipt-publication', 'next.receipts[receipt.requestID.uuidString] = receipt',
         '// Disposable same-CAS receipt publication removed.', 'testReceiptRequiredForCommittedResult'),
        ('S5-preserved-proof', 'try observations.projectionDigest(namespace: command.namespaceID, excludingReceipt: id) == receipt.preservedProjectionDigest',
         'true /* Disposable non-target outcome proof removed. */', 'testNonTargetDriftIsPreservedAndNotCertified'),
        ('S6-owner-fence', 'guard supplied.client == client, supplied.lineage == owner.lineage, supplied.incarnation == owner.incarnation,\n              supplied.roots == roots.fingerprint else { throw NativeMutationFailure.wrongOwner }',
         '// Disposable native owner fence removed.', 'testForeignOwnerCannotRead'),
    ]
    records = []
    for name, old, new, test in controls:
        copy = out/name/'checkout'; copy.mkdir(parents=True, mode=0o700)
        for path in paths:
            target = copy/path; target.parent.mkdir(parents=True, exist_ok=True); shutil.copyfile(ROOT/path, target)
        # Import dependencies used by the existing standalone graph descriptors.
        for path in (ROOT/'tools').glob('*.py'):
            target = copy/'tools'/path.name; target.parent.mkdir(parents=True, exist_ok=True); shutil.copyfile(path, target)
        file = copy/SOURCE; text = file.read_text(); assert text.count(old) == 1, (name, text.count(old))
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
    for name, value in before.items(): assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest() == value
    report = {'scope': __doc__, 'source_sha256': before, 'controls_completed': 4,
              'unexecuted_contract_controls': ['S1-denial-before-effect', 'S3-final-publication'], 'records': records}
    (out/'result.json').write_text(json.dumps(report, indent=2)+'\n')
    print(json.dumps({'controls_completed': 4, 'S1_S3_complete': False, 'output': str(out)}, indent=2))

if __name__ == '__main__': main()
