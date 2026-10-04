#!/usr/bin/env python3
"""Owned concurrent checkpoint-pair, process-death and sensitivity evidence only."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import selectors
import signal
import subprocess
import tempfile
import time
import characterize_authored_storage as owned
from characterize_qualified_observations import SOURCES as OBSERVATION_SOURCES

ROOT = Path(__file__).resolve().parents[1]
BACKUP = 'sources/ContextWorkflow/ContextCheckpointBackup.swift'
TEST = 'ModernTests/ContextCheckpointBackupTests.swift'
HELPER = 'tools/checkpoint-backup-probe/main.swift'
NATIVE = [p for p in OBSERVATION_SOURCES if p.startswith('sources/')]
NATIVE += ['sources/ContextWorkflow/ContextWorkValidation.swift', BACKUP]
MARKER = 'owned native checkpoint backup fixture v1\n'


def require(value: bool, message: str) -> None:
    if not value: raise RuntimeError(message)


def fixture(path: Path) -> Path:
    path.mkdir(mode=0o700)
    (path/'.checkpoint-backup-fixture').write_text(MARKER)
    return path.resolve()


def build(developer: Path, binary: Path, changed: Path | None = None,
          tests: bool = False, selected: list[str] | None = None) -> None:
    platform = developer/'Platforms/MacOSX.platform'
    command = [str(developer/'Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'),
               '-swift-version', '5', '-warnings-as-errors', '-O', '-sdk', str(platform/'Developer/SDKs/MacOSX.sdk')]
    files = [str(changed if p == BACKUP and changed else ROOT/p) for p in NATIVE]
    if tests:
        frameworks = platform/'Developer/Library/Frameworks'
        command += ['-F',str(frameworks),'-I',str(platform/'Developer/usr/lib'),'-L',str(platform/'Developer/usr/lib'),'-lXCTestSwiftSupport']
        for folder in [frameworks,platform/'Developer/usr/lib',platform/'Developer/Library/PrivateFrameworks']:
            command += ['-Xlinker','-rpath','-Xlinker',str(folder)]
        command += ['-D','AUTHORED_FOUNDATION_STANDALONE']
        names = selected or re.findall(r'^    func (test\w+)\(', (ROOT/TEST).read_text(), re.M)
        runner = binary.parent/'main.swift'
        runner.write_text('import Foundation\nimport XCTest\nlet names = '+json.dumps(names)+'\n'
            'let suite = XCTestSuite(name: "Backup sensitivity")\n'
            'for test in ContextCheckpointBackupTests.defaultTestSuite.tests where names.contains(where: { test.name.contains($0) }) { suite.addTest(test) }\n'
            'guard suite.testCaseCount == names.count else { exit(2) }\nsuite.run()\n'
            'guard let result = suite.testRun, result.executionCount == names.count else { exit(2) }\n'
            'print("EXECUTIONS=\\(result.executionCount) FAILURES=\\(result.failureCount)")\n'
            'for test in suite.tests { print("TEST_FAILURES|\\(test.name)|\\(test.testRun?.failureCount ?? -1)") }\nexit(0)\n')
        files += [str(ROOT/TEST),str(runner)]
    else: files += [str(ROOT/HELPER)]
    owned.execute(command + files + ['-o',str(binary)], timeout=150)


def call(binary: Path, action: str, candidate: str, root: Path, *extra: str) -> dict[str, object]:
    return json.loads(owned.execute([str(binary),action,candidate,str(root),*extra],timeout=45))


def spawn(command: list[str]) -> subprocess.Popen[str]:
    return subprocess.Popen(command,cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)


def ready(process: subprocess.Popen[str], expected: str) -> None:
    require(process.stdout is not None, 'Missing owned readiness pipe')
    with selectors.DefaultSelector() as selector:
        selector.register(process.stdout,selectors.EVENT_READ)
        require(bool(selector.select(timeout=10)), 'Owned child readiness deadline exceeded')
        require(process.stdout.readline().strip() == expected, 'Owned child did not reach the requested boundary')


def finish(process: subprocess.Popen[str], timeout: float = 20) -> tuple[int,str,str]:
    try: stdout,stderr=process.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid,signal.SIGKILL); process.communicate()
        raise RuntimeError('Owned process completion deadline exceeded') from None
    return process.returncode,stdout,stderr


def cleanup(process: subprocess.Popen[str] | None) -> None:
    if process is not None and process.poll() is None:
        os.killpg(process.pid,signal.SIGKILL); process.communicate(timeout=10)


def concurrent(binary: Path, candidate: str, root: Path, phase: str, negative: bool = False) -> dict[str, object]:
    call(binary,'bootstrap',candidate,root)
    capture = writer = None
    try:
        capture = spawn([str(binary),'capture',candidate,str(root),phase]); ready(capture,'READY')
        action = 'association-writer' if phase == 'observationsReserved' else 'authored-writer'
        writer = spawn([str(binary),action,candidate,str(root)]); ready(writer,'ATTEMPT')
        start=time.monotonic()
        if negative:
            code,output,error=finish(writer)
            require(code == 0 and json.loads(output) == {'writerCompleted':True}, 'Removed reservation did not permit independent writer completion: '+error[-500:])
            blocked=False
        else:
            try:
                writer.wait(timeout=0.20)
                blocked=False
            except subprocess.TimeoutExpired: blocked=True
            require(blocked, 'Independent writer completed while capture reservation was held')
        hold_ms=(time.monotonic()-start)*1000
        os.kill(capture.pid,signal.SIGCONT)
        capture_code,capture_output,capture_error=finish(capture)
        if not negative:
            require(capture_code == 0, 'Intact capture failed: '+capture_error[-500:])
            recovered=json.loads(capture_output)
            require(recovered['authoredVersion']==3 and recovered['observations']==1 and recovered['aliases']==1,
                    'Intact capture did not retain the reserved seed pair')
            writer_code,writer_output,writer_error=finish(writer)
            require(writer_code==0 and json.loads(writer_output)=={'writerCompleted':True}, 'Writer did not progress after release: '+writer_error[-500:])
        elif phase == 'observationsReserved':
            require(capture_code == 1 and 'ContextCheckpointBackupError' in capture_error, 'Skew after removed observation reservation was not rejected')
            recovered=call(binary,'inspect',candidate,root)
            require(recovered['authoredVersion']==3 and recovered['aliases']==1, 'Rejected skew changed the prior published backup')
        else:
            require(capture_code==0, 'Authored exclusion control unexpectedly failed logical readback')
            recovered=json.loads(capture_output)
        return {'candidate':candidate,'phase':phase,'writer_action':action,'writer_blocked':blocked,
                'observed_hold_ms':hold_ms,'writer_completed_after_release':not negative,
                'capture_exit':capture_code,'readback':recovered,'status':'passed'}
    finally: cleanup(capture); cleanup(writer)


def run_tests(binary: Path, expected: int, must_fail: bool = False) -> dict[str, object]:
    output=owned.execute([str(binary)],timeout=90)
    match=re.search(r'EXECUTIONS=(\d+) FAILURES=(\d+)',output)
    require(match is not None and int(match[1]) == expected, 'Test discovery/execution mismatch')
    count=int(match[2]); require((count > 0) if must_fail else count == 0, 'Wrong sensitivity failure count')
    outcomes={}
    for line in output.splitlines():
        if line.startswith('TEST_FAILURES|'):
            _,name,failures=line.split('|'); outcomes[name]=int(failures)
    return {'executions':expected,'failures':count,'test_failure_counts':outcomes}


def main() -> None:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--repetitions',type=int,default=3)
    args=parser.parse_args()
    if not 1 <= args.repetitions <= 5: parser.error('repetitions must be 1..5')
    output=args.output.resolve()
    if output.exists() or not output.parent.is_dir(): parser.error('output must be new, with an existing parent')
    developer=Path(os.environ.get('DEVELOPER_DIR') or owned.execute(['xcode-select','-p']).strip())
    measured=NATIVE+[HELPER,TEST,'tools/test_checkpoint_backup.sh',str(Path(__file__).relative_to(ROOT)),'tools/characterize_authored_storage.py','tools/characterize_qualified_observations.py']
    before={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in measured}
    crashes=[]; races=[]; controls=[]; repeated=[]
    with tempfile.TemporaryDirectory(prefix='checkpoint-backup-characterization-') as directory:
        temporary=Path(directory).resolve(); binary=temporary/'probe'
        build(developer,binary)
        unit=temporary/'unit'; unit.mkdir(); test_binary=unit/'tests'
        build(developer,test_binary,tests=True)
        names=re.findall(r'^    func (test\w+)\(', (ROOT/TEST).read_text(), re.M)
        for repetition in range(10): repeated.append({'repetition':repetition,**run_tests(test_binary,len(names))})
        print('Intact native tests:',len(names),'x 10, zero failures',flush=True)
        for candidate in ['bundle','sqlite']:
            for phase in ['observationsReserved','bothReserved']:
                for repetition in range(args.repetitions):
                    root=fixture(temporary/f'race-{candidate}-{phase}-{repetition}')
                    races.append({'repetition':repetition,**concurrent(binary,candidate,root,phase)})
            for phase in ['observationsReserved','bothReserved','beforeCommit','afterCommit']:
                for repetition in range(args.repetitions):
                    root=fixture(temporary/f'kill-{candidate}-{phase}-{repetition}')
                    call(binary,'bootstrap',candidate,root); call(binary,'prepare',candidate,root)
                    descriptor=json.loads((root/'fixture.json').read_text())
                    action='capture' if phase.endswith('Reserved') else 'publish'
                    killed=owned.stop_and_kill([str(binary),action,candidate,str(root),phase])
                    recovered=call(binary,'inspect',candidate,root)
                    target=phase=='afterCommit'
                    require(recovered['snapshotID']==descriptor['targetSnapshot' if target else 'seedSnapshot']
                            and recovered['authoredVersion']==(4 if target else 3)
                            and recovered['observations']==(2 if target else 1), 'Death boundary published a partial/wrong pair')
                    once=call(binary,'replay',candidate,root); twice=call(binary,'replay',candidate,root)
                    require(once==twice and twice['snapshotID']==descriptor['targetSnapshot'] and twice['authoredVersion']==4 and twice['observations']==2,
                            'Exact pending native snapshot replay changed or duplicated the result')
                    crashes.append({'candidate':candidate,'phase':phase,'repetition':repetition,'writer_exit':killed,
                                    'recovered':recovered,'replayed':twice,'status':'passed'})
            print(candidate,'concurrency and death/replay cases passed',flush=True)
        original=(ROOT/BACKUP).read_text()
        for reservation,phase,field in [('observations','observationsReserved','observationBackend'),('authored','bothReserved','authoredBackend')]:
            token=f'{field}.withLockedSnapshot {{'
            require(original.count(token)==1,'Reservation mutation is not unique')
            changed=temporary/f'no-{reservation}.swift'
            changed.write_text(original.replace(token,f'unreserved{reservation.title()} {{')+
                f'\nprivate extension ContextCheckpointBackupSources {{\n'
                f' func unreserved{reservation.title()}<T>(_ operation: (Data?) throws -> T) throws -> T {{ try operation({field}.read()) }}\n}}\n')
            variant=temporary/f'probe-no-{reservation}'; build(developer,variant,changed)
            cases=[]
            for candidate in ['bundle','sqlite']:
                root=fixture(temporary/f'negative-{reservation}-{candidate}')
                cases.append(concurrent(variant,candidate,root,phase,negative=True))
            controls.append({'control':f'{reservation}-reservation-removed','cases':cases,
                             'variant_sha256':hashlib.sha256(changed.read_bytes()).hexdigest(),'status':'passed'})
        selected=['testPairMemberHashesRejectWellFormedChangedPayload','testCrossLedgerClosureRejectsSkewedPair']
        for control in ['member-hash-removed','alias-closure-removed']:
            text=original
            if control=='member-hash-removed':
                token='payload.authoredDigest == ContextWorkHash.sha256Hex(payload.authoredBytes)'
                require(text.count(token)==1,'Hash guard mutation is not unique')
                text=text.replace(token,'true /* owned negative control */')
            else:
                start=text.index('        for key in ledger.aliases.keys {')
                end=text.index('        return .init(works:',start)
                text=text[:start]+'        // Owned negative control: cross-ledger closure removed.\n'+text[end:]
            folder=temporary/control; folder.mkdir(); changed=folder/'Backup.swift'; changed.write_text(text)
            test_binary=folder/'tests'; build(developer,test_binary,changed,tests=True,selected=selected)
            result=run_tests(test_binary,len(selected),must_fail=True)
            affected=[name for name,count in result['test_failure_counts'].items() if count]
            intended=selected[0] if control=='member-hash-removed' else selected[1]
            require(len(affected)==1 and intended in affected[0], 'Sensitivity failures escaped intended target')
            controls.append({'control':control,**result,'variant_sha256':hashlib.sha256(changed.read_bytes()).hexdigest(),'status':'passed'})
        print('4 reservation/hash/closure sensitivity variants passed',flush=True)
    after={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in measured}
    require(before==after,'Measured source/harness changed during run')
    evidence={'schema':'aurelian.checkpoint-backup.characterization.v1','status':'passed','sdk':str(developer/'Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk'),
        'compiler_optimization':'-O','source_unchanged_during_run':True,'native_test_repeated_runs':repeated,
        'concurrent_writer_cases':races,'process_death_cases':crashes,'sensitivity_controls':controls,'source_sha256':before,
        'limits':['Owned native logical checkpoint fixtures; not app backup/restore or production migration.',
                  'Paused owned processes plus independent writers prove specified backend reservations, not fairness or a UI/RSS/queue budget.',
                  'Authored-reservation removal weakens exclusion but need not corrupt a currently atomic single-BLOB read; its control is not a torn-pair claim.',
                  'Restore into NEW owned fixtures only with explicit fixture project registration; no stale-backup/live-eligibility/deletion-safe long-term retention promise.',
                  'Pending fixture repositories freeze target operation identity for death/replay; they are not a production pending-backup/retention design.',
                  'SIGKILL is not power-loss durability. Hashes detect mismatch, not hostile filesystem provenance or producer authentication.',
                  '40 MiB combined raw / 64 MiB encoded bounds can reject individually valid large ledgers; no truncation, global RSS bound or final indexed schema.',
                  'No app wiring/enablement, full hosted suite, production-store access, foreign archive admission, commit or push.']}
    with output.open('x') as stream: stream.write(json.dumps(evidence,indent=2)+'\n')
    print(f'Passed {len(races)} independent writer cases, {len(crashes)} death cases, {len(controls)} sensitivity variants: {output}')


if __name__=='__main__': main()
