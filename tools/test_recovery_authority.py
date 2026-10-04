#!/usr/bin/env python3
"""Owned native authority fixtures and disposable sensitivity controls; never a provider/restore."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import tempfile
import characterize_authored_storage as owned
from characterize_checkpoint_backup import NATIVE

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'sources/ContextWorkflow/ContextRecoveryAuthority.swift'
TEST = 'ModernTests/ContextRecoveryAuthorityTests.swift'


def build(developer: Path, target: Path, copies: Path = ROOT, selected: list[str] | None = None) -> Path:
    target.mkdir(mode=0o700)
    platform = developer/'Platforms/MacOSX.platform'
    frameworks = platform/'Developer/Library/Frameworks'
    names = selected or re.findall(r'^    func (test\w+)\(', (copies/TEST).read_text(), re.M)
    assert names and len(names) == len(set(names))
    runner = target/'main.swift'
    runner.write_text('import Foundation\nimport XCTest\nlet names = '+json.dumps(names)+'\n'
        'let suite = XCTestSuite(name: "Recovery authority core")\n'
        'for test in ContextRecoveryAuthorityTests.defaultTestSuite.tests where names.contains(where: { test.name.contains($0) }) { suite.addTest(test) }\n'
        'guard suite.testCaseCount == names.count else { exit(2) }\nsuite.run()\n'
        'guard let result = suite.testRun, result.executionCount == names.count else { exit(2) }\n'
        'print("EXECUTIONS=\\(result.executionCount) FAILURES=\\(result.failureCount) SKIPPED=\\(result.skipCount)")\n'
        'for test in suite.tests { print("TEST_FAILURES|\\(test.name)|\\(test.testRun?.failureCount ?? -1)") }\nexit(0)\n')
    command = [str(developer/'Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'),
        '-swift-version','5','-warnings-as-errors','-O','-sdk',str(platform/'Developer/SDKs/MacOSX.sdk'),
        '-F',str(frameworks),'-I',str(platform/'Developer/usr/lib'),'-L',str(platform/'Developer/usr/lib'),'-lXCTestSwiftSupport']
    for folder in [frameworks,platform/'Developer/usr/lib',platform/'Developer/Library/PrivateFrameworks']:
        command += ['-Xlinker','-rpath','-Xlinker',str(folder)]
    command += ['-D','AUTHORED_FOUNDATION_STANDALONE']
    sources = NATIVE + ([SOURCE] if (copies/SOURCE).exists() else []) + [TEST]
    binary = target/'tests'
    owned.execute(command+[str(copies/p) for p in sources]+[str(runner),'-o',str(binary)],timeout=180)
    return binary


def result(binary: Path, log_path: Path) -> dict[str, object]:
    log = owned.execute([str(binary)],timeout=120)
    log_path.write_text(log)
    match = re.search(r'EXECUTIONS=(\d+) FAILURES=(\d+) SKIPPED=(\d+)', log)
    assert match, log[-2000:]
    failures = {}
    for line in log.splitlines():
        if line.startswith('TEST_FAILURES|'):
            _,name,count = line.split('|'); failures[name] = int(count)
    assert len(failures) == int(match[1]) and sum(failures.values()) == int(match[2])
    completions = {}
    for line in log.splitlines():
        if line.startswith('AUTHORITY_FIXTURE_COMPLETE|'):
            _,name,candidate = line.split('|'); completions.setdefault(name, []).append(candidate)
    return {'executions':int(match[1]),'failures':int(match[2]),'skipped':int(match[3]),
            'test_failure_counts':failures,'fixture_completions':completions,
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
    files = NATIVE + ([SOURCE] if (ROOT/SOURCE).exists() else []) + [TEST,'tools/test_recovery_authority.py']
    before = {p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in files}
    controls = [
        ('freshness-check-removed', 'guard response.challenge == challenge else { return .denied(.witnessReplay) }',
         '// Disposable challenge guard removal.', 'testWitnessChallengeAndLineageCannotBeReplayed'),
        ('authority-state-digest-check-removed', 'response.revision == initial.state.revision && response.stateDigest == initial.digest',
         'response.revision == initial.state.revision', 'testWitnessExactStateDigestCannotBeReplacedByMatchingCounter'),
        ('denial-before-effect-removed', 'case .retireNamespace(let id): state.retiredNamespaces.append(.init(projectID: intent.projectID, namespaceID: id))',
         'case .retireNamespace: break', 'testNamespaceDenialExistsBeforeEffectAndSurvivesRejectedPurge'),
        ('certification-cas-check-removed', 'guard binding.stateDigest == current.digest else { throw RecoveryAuthorityError.conflict }',
         '// Disposable prepared-state guard removal.', 'testPrepareThenIndependentMutationRejectsCertificationCAS'),
        ('owner-fence-check-removed', 'guard owner.client == client && owner.lineage == state.lineage && owner.incarnation == state.ownerIncarnation else { throw RecoveryAuthorityError.wrongOwner }',
         '// Disposable native owner guard removal.', 'testOldOwnerAndForeignClientHandlesFailAfterIncarnationChange'),
    ]
    records = []
    with tempfile.TemporaryDirectory(prefix='authority-fixture-build-') as directory:
        target = Path(directory)
        intact = build(developer, target/'intact')
        for index in range(args.repetitions):
            log = output.parent/(output.stem+f'-intact-{index}.log')
            if log.exists(): parser.error('log path exists')
            record = result(intact, log); assert record['failures'] == 0 and record['skipped'] == 0, record
            expected = {name for name in record['test_failure_counts'] if 'testAllAuthorityIORejectsMainThread' not in name}
            assert set(record['fixture_completions']) == expected, record
            assert all(sorted(record['fixture_completions'][name]) == ['bundle','sqlite'] for name in expected), record
            records.append(record)
        sensitivity = []
        if args.controls:
            for name, old, new, test in controls:
                copy = target/name; copy.mkdir()
                for p in NATIVE+[SOURCE,TEST]:
                    dest = copy/p; dest.parent.mkdir(parents=True,exist_ok=True); dest.write_bytes((ROOT/p).read_bytes())
                text = (copy/SOURCE).read_text(); assert text.count(old) == 1, (name,old)
                (copy/SOURCE).write_text(text.replace(old,new))
                binary = build(developer,target/(name+'-build'),copy,[test])
                log = output.parent/(output.stem+'-'+name+'.log')
                if log.exists(): parser.error('log path exists')
                record = result(binary,log)
                assert record['executions'] == 1 and record['failures'] > 0 and record['skipped'] == 0, (name,record)
                sensitivity.append({'variant':name,'intended_test':test,**record})
    assert before == {p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in files}
    evidence = {'schema':'aurelian.recovery-authority.characterization.v1','scope':'Owned fixture model only; not app/provider/body validation/restore proof',
        'command':os.sys.argv,'developer':str(developer),'sources_sha256':before,
        'intact_runs':records,'sensitivity':sensitivity,
        'limits':['No production independent survival/authentication or metadata transmission.',
                  'No app wiring, production stores, automatic policy or restore activation.',
                  'CAS/fault fixture proof is not power-loss durability proof.']}
    output.write_text(json.dumps(evidence,indent=2)+'\n')
    print(json.dumps({'output':str(output),'executions':sum(r['executions'] for r in records),'controls':len(sensitivity)}))

if __name__ == '__main__': main()
