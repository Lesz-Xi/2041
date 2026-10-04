#!/usr/bin/env python3
"""Actual native retention XCTest and disposable guard controls; owned fixtures only."""
from __future__ import annotations
import argparse
import ast
import hashlib
import json
import os
from pathlib import Path
import re
import tempfile
import characterize_authored_storage as owned
from characterize_checkpoint_backup import NATIVE

ROOT = Path(__file__).resolve().parents[1]
TEST = 'ModernTests/ContextObservationRetentionTests.swift'
ADMISSION = 'sources/ContextWorkflow/ContextDurableObservationAdmission.swift'
BACKUP = 'sources/ContextWorkflow/ContextCheckpointBackup.swift'


def build(developer: Path, target: Path, selected: list[str] | None = None,
          copies: Path | None = None) -> Path:
    platform = developer/'Platforms/MacOSX.platform'
    frameworks = platform/'Developer/Library/Frameworks'
    names = selected or re.findall(r'^    func (test\w+)\(', (ROOT/TEST).read_text(), re.M)
    assert names and len(names) == len(set(names))
    target.mkdir(mode=0o700)
    runner = target/'main.swift'
    runner.write_text('import Foundation\nimport XCTest\nlet names = '+json.dumps(names)+'\n'
        'let suite = XCTestSuite(name: "Observation retention")\n'
        'for test in ContextObservationRetentionTests.defaultTestSuite.tests where names.contains(where: { test.name.contains($0) }) { suite.addTest(test) }\n'
        'guard suite.testCaseCount == names.count else { exit(2) }\nsuite.run()\n'
        'guard let result = suite.testRun, result.executionCount == names.count else { exit(2) }\n'
        'print("EXECUTIONS=\\(result.executionCount) FAILURES=\\(result.failureCount)")\n'
        'for test in suite.tests { print("TEST_FAILURES|\\(test.name)|\\(test.testRun?.failureCount ?? -1)") }\nexit(0)\n')
    command = [str(developer/'Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'),
        '-swift-version','5','-warnings-as-errors','-O','-sdk',str(platform/'Developer/SDKs/MacOSX.sdk'),
        '-F',str(frameworks),'-I',str(platform/'Developer/usr/lib'),'-L',str(platform/'Developer/usr/lib'),'-lXCTestSwiftSupport']
    for folder in [frameworks,platform/'Developer/usr/lib',platform/'Developer/Library/PrivateFrameworks']:
        command += ['-Xlinker','-rpath','-Xlinker',str(folder)]
    command += ['-D','AUTHORED_FOUNDATION_STANDALONE']
    command += [str((copies or ROOT)/p) for p in NATIVE+[TEST]]
    binary = target/'tests'
    owned.execute(command+[str(runner),'-o',str(binary)],timeout=150)
    return binary


def result(binary: Path) -> dict[str, object]:
    log = owned.execute([str(binary)],timeout=90)
    match = re.search(r'EXECUTIONS=(\d+) FAILURES=(\d+)', log)
    assert match, log[-2000:]
    failures = {}
    for line in log.splitlines():
        if line.startswith('TEST_FAILURES|'):
            _,name,count = line.split('|')
            failures[name] = int(count)
    assert len(failures) == int(match[1]) and sum(failures.values()) == int(match[2])
    return {'executions':int(match[1]),'failures':int(match[2]),'test_failure_counts':failures,
            'log_sha256':hashlib.sha256(log.encode()).hexdigest()}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--repetitions',type=int,default=3)
    parser.add_argument('--controls',action='store_true')
    args = parser.parse_args()
    if not 1 <= args.repetitions <= 10: parser.error('repetitions must be 1..10')
    output = args.output.resolve()
    if output.exists(): parser.error('output must be new; never overwrite evidence')
    developer = Path(os.environ.get('DEVELOPER_DIR') or owned.execute(['xcode-select','-p']).strip())
    files = NATIVE+[TEST,'tools/test_observation_retention.py']
    before = {p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in files}
    ast.parse((ROOT/'tools/test_observation_retention.py').read_text())
    controls = [
        ('stale-state-check-removed',BACKUP,
         'if snapshot.authoredBytes != current.authoredBytes || snapshot.observationBytes != current.observationBytes {',
         'if false {', 'testRestoreAssessmentRejectsOlderAuthoredBodiesAfterDeletion',2),
        ('source-binding-check-removed',BACKUP,
         'if current.payload.sourceRoots != snapshot.payload.sourceRoots {',
         'if false {', 'testRestoreAssessmentRejectsIdenticalBytesAtDifferentNativeRoots',2),
        ('project-registration-check-removed',BACKUP,
         'if !projects.isSubset(of: registeredProjectIDs) {',
         'if !projects.isSubset(of: registeredProjectIDs.union(projects)) {',
         'testRestoreAssessmentRequiresIndependentCurrentProjectRegistration',8),
        ('tombstone-history-check-removed',ADMISSION,
         'source.origin == .nativeFreshIngress, source.payloadsDeleted != true else {',
         'source.origin == .nativeFreshIngress else {',
         'testCorruptDeletionMarkersCannotRetainBodiesOrRemainLive',2),
    ]
    runs = []; records = []
    with tempfile.TemporaryDirectory(prefix='observation-retention-owned-') as directory:
        work = Path(directory)
        binary = build(developer,work/'intact')
        for repetition in range(args.repetitions):
            row = result(binary)
            assert row['failures'] == 0, row
            row['repetition'] = repetition; runs.append(row)
        if args.controls:
            for name,path,old,new,test,count in controls:
                copy = work/(name+'-source'); copy.mkdir(mode=0o700)
                for p in NATIVE+[TEST]:
                    target = copy/p; target.parent.mkdir(parents=True,exist_ok=True)
                    target.write_bytes((ROOT/p).read_bytes())
                target = copy/path; text = target.read_text()
                assert text.count(old) == 1, (name,old)
                target.write_text(text.replace(old,new))
                row = result(build(developer,work/name,[test],copy))
                assert row['executions'] == 1 and row['failures'] == count, (name,row,count)
                row['control'] = name; row['expected_result_observed'] = True; records.append(row)
    after = {p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in files}
    assert after == before, 'Source changed during verification'
    report = {'schema':'aurelian.observation-retention.characterization.v1','status':'passed',
        'compiler_optimization':'-O','sdk':str(developer/'Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk'),
        'native_runs':runs,'sensitivity_controls':records,'source_sha256':before,
        'source_unchanged_during_run':True,
        'limits':['Owned native fixtures and independent backend instances, not running-app/live restore.',
                  'Positive assessment is a point-in-time diagnostic, not a restore capability.',
                  'No secure erasure, power-loss or catastrophic recovery proof.']}
    with output.open('x') as file: file.write(json.dumps(report,indent=2)+'\n')
    print(json.dumps({'status':'passed','executions':sum(int(r['executions']) for r in runs),
        'controls':len(records),'output':str(output)}))


if __name__ == '__main__': main()
