#!/usr/bin/env python3
"""S1: disposable late physical authority publication; no canonical source/API change or app claim."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
from test_native_mutation import ROOT, SOURCE, TEST, NATIVE

TEST_NAME = 'testS1PersistedDenialPrecedesPhysicalDeletion'

def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    if output.exists(): parser.error('Evidence directory must be new')
    output.mkdir(mode=0o700)
    paths = list(dict.fromkeys(NATIVE+['sources/ContextWorkflow/ContextRecoveryAuthority.swift', SOURCE, TEST,
        'tools/native_backup_lock_probe.py','tools/test_native_mutation.py','tools/test_native_s1_control.py']))
    before = {path: sha(ROOT/path) for path in paths}
    def run(checkout: Path, folder: Path, negative: bool) -> dict:
        command = [sys.executable, str(checkout/'tools/test_native_mutation.py'), '--output', str(folder), '--select', TEST_NAME]
        if negative: command.append('--expect-test-failure')
        result = subprocess.run(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=400)
        folder.parent.mkdir(parents=True, exist_ok=True)
        folder.with_name(folder.name+'-driver.log').write_text(result.stdout)
        assert result.returncode == 0, result.stdout[-6000:]
        report = json.loads((folder/'result.json').read_text())
        assert report['baseline_compile_exit'] == report['compile_exit'] == 0
        assert report['executions'] == 1 and report['skipped'] == 0
        assert sorted(candidate for _,candidate in report['fixture_completions']) == ['bundle','sqlite']
        stdout = (folder/'stdout.log').read_text()
        assert all('S1_EFFECT_COMPLETED|'+candidate in stdout for candidate in ['bundle','sqlite'])
        for candidate in ['bundle','sqlite']:
            assert f'S1_BOUNDARY|{candidate}|beforeDeletion|denied={str(not negative).lower()}|deleted=false' in stdout
            assert f'S1_BOUNDARY|{candidate}|afterDeletion|denied=true|deleted=true' in stdout
        if negative:
            assert report['run_exit'] == 1 and report['failures'] > 0
            stderr = (folder/'stderr.log').read_text()
            assert stderr.count('S1_DURABLE_DENIAL_BEFORE_EFFECT') == 2
        else:
            assert report['run_exit'] == report['failures'] == 0
        return report
    intact = run(ROOT, output/'intact', False)
    clone = output/'S1-late-authority-publication/checkout'
    clone.mkdir(parents=True, mode=0o700)
    for path in paths:
        target = clone/path; target.parent.mkdir(parents=True, exist_ok=True); shutil.copyfile(ROOT/path,target)
    for path in (ROOT/'tools').glob('*.py'):
        target = clone/'tools'/path.name; target.parent.mkdir(parents=True,exist_ok=True); shutil.copyfile(path,target)
    source = clone/SOURCE; text = source.read_text()
    changes = [
        ('    private var stamp: (logical: String, physical: String)?',
         '    private var stamp: (logical: String, physical: String)?\n    private var s1DeferredAuthority: (expected: String, data: Data)? // Disposable S1 violation only.'),
        ('        let value = try decode(physical.read())',
         '        let value = try decode(s1DeferredAuthority?.data ?? physical.read()) // Lie to the local machine, not the physical observer.'),
        ('        try physical.compareAndSwap(expectedDigest: expectedPhysical, data: bytes)\n        self.stamp = nil',
         '''        if domain == .authority && (current.command != nil || s1DeferredAuthority != nil) {
            s1DeferredAuthority = (s1DeferredAuthority?.expected ?? expectedPhysical, bytes)
        } else {
            try physical.compareAndSwap(expectedDigest: expectedPhysical, data: bytes)
        }
        self.stamp = nil'''),
        ('    func read() throws -> Data? { try envelope().0.payload }',
         '''    func flushS1DeferredAuthority() throws {
        guard domain == .authority, let deferred = s1DeferredAuthority else { throw NativeMutationFailure.inconsistent }
        try physical.compareAndSwap(expectedDigest: deferred.expected, data: deferred.data)
        s1DeferredAuthority = nil; stamp = nil
    }
    func read() throws -> Data? { try envelope().0.payload }'''),
        ('                try admission.deleteSourcePayloads(id: command.record.namespaceID, projectID: command.record.projectID)\n                context.receipt = nil',
         '                try admission.deleteSourcePayloads(id: command.record.namespaceID, projectID: command.record.projectID)\n                try authorityBackend.flushS1DeferredAuthority() // Publish denial too late, after the real content CAS.\n                context.receipt = nil'),
    ]
    for old,new in changes:
        assert text.count(old) == 1, ('Non-unique mutation site',old)
        text = text.replace(old,new)
    source.write_text(text)
    negative_folder = output/'S1-late-authority-publication/evidence'
    negative = run(clone, negative_folder, True)
    for path,digest in before.items(): assert sha(ROOT/path) == digest, ('Canonical source changed',path)
    report = {'scope':__doc__,'status':'passed','control':'S1-denial-before-effect','test':TEST_NAME,
        'mechanism':'Only disposable authority adapter caches valid intent/reservation envelopes, acknowledges them locally, then flushes them after the real observation cleanup CAS. Receipt, scope and validation guards remain.',
        'source_sha256':before,'canonical_source_unchanged':True,
        'intact_report_sha256':sha(output/'intact/result.json'),
        'negative_report_sha256':sha(negative_folder/'result.json'),
        'variant_source_sha256':sha(source),'compiled':True,'specific_before_effect_assertion_failures':2,
        'intact_fixture_completions':intact['fixture_completions'],'negative_fixture_completions':negative['fixture_completions'],
        'actual_effect_completed_on_both_candidates':True,'negative_assertion_failures':negative['failures'],
        'limits':['Native participating-writer fixture ordering, not hostile filesystem/authentication, power-loss or app recovery',
                  'Delayed authority/CAS mutation exists only in disposable control; no published API or canonical implementation change',
                  'S1 alone does not establish full MC01–MC28, lifecycle, hosted or release acceptance']}
    (output/'result.json').write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps({'status':'passed','control':report['control'],'compiled':True,'specific_assertion_failures':2,'both_real_effects_completed':True,'output':str(output)},indent=2))


if __name__ == '__main__': main()
