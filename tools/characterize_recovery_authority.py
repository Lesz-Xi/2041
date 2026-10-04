#!/usr/bin/env python3
"""Owned SIGKILL/reopen/exact-replay authority tests; not power loss or provider survival."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import selectors
import signal
import subprocess
import tempfile
import characterize_authored_storage as owned
from characterize_checkpoint_backup import NATIVE

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'sources/ContextWorkflow/ContextRecoveryAuthority.swift'
HELPER = 'tools/recovery-authority-probe/main.swift'
MARKER = 'owned recovery authority fixture v1\n'


def build(developer: Path, binary: Path) -> None:
    platform = developer/'Platforms/MacOSX.platform'
    command = [str(developer/'Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'),
        '-swift-version','5','-warnings-as-errors','-O','-sdk',str(platform/'Developer/SDKs/MacOSX.sdk')]
    owned.execute(command+[str(ROOT/p) for p in NATIVE+[SOURCE,HELPER]]+['-o',str(binary)],timeout=180)


def call(binary: Path, action: str, candidate: str, root: Path) -> dict[str, object]:
    text = owned.execute([str(binary),action,candidate,str(root)],timeout=30)
    return {} if action == 'initialize' else json.loads(text)


def kill_at(binary: Path, action: str, candidate: str, root: Path, boundary: str) -> dict[str, object]:
    process = subprocess.Popen([str(binary),action,candidate,str(root),boundary],stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,text=True,start_new_session=True,cwd=ROOT)
    try:
        assert process.stdout is not None
        with selectors.DefaultSelector() as selector:
            selector.register(process.stdout,selectors.EVENT_READ)
            if not selector.select(timeout=15): raise RuntimeError('Owned writer did not reach requested boundary')
            ready = process.stdout.readline().strip()
            if ready != 'AT_BOUNDARY|'+boundary:
                raise RuntimeError('Owned writer exited before boundary: '+ready)
        os.kill(process.pid,signal.SIGKILL)
        stdout,stderr = process.communicate(timeout=15)
        if process.returncode != -signal.SIGKILL: raise RuntimeError('Expected SIGKILL of owned fixture PID')
        return {'exit':process.returncode,'boundary_line':ready,'trailing_stdout':stdout,'stderr':stderr}
    finally:
        if process.poll() is None:
            os.killpg(process.pid,signal.SIGKILL); process.communicate(timeout=15)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--repetitions',type=int,default=2)
    args = parser.parse_args()
    if not 1 <= args.repetitions <= 5: parser.error('repetitions must be 1..5')
    output = args.output.resolve()
    if output.exists() or not output.parent.is_dir(): parser.error('output must be new in an existing directory')
    developer = Path(os.environ.get('DEVELOPER_DIR') or owned.execute(['xcode-select','-p']).strip())
    files = NATIVE+[SOURCE,HELPER,'tools/characterize_recovery_authority.py','tools/characterize_authored_storage.py']
    before = {p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in files}
    cases = []
    with tempfile.TemporaryDirectory(prefix='authority-death-fixtures-') as directory:
        work = Path(directory); binary = work/'probe'; build(developer,binary)
        for candidate in ['bundle','sqlite']:
            for operation in ['intent','reserve','outcome','certify']:
                for boundary in ['beforeCommit','afterCommit']:
                    for repetition in range(args.repetitions):
                        root = work/f'{candidate}-{operation}-{boundary}-{repetition}'
                        root.mkdir(mode=0o700); (root/'.recovery-authority-fixture').write_text(MARKER)
                        call(binary,'initialize',candidate,root)
                        if operation in ['reserve','outcome']: call(binary,'intent',candidate,root)
                        if operation == 'outcome': call(binary,'reserve',candidate,root)
                        prior = call(binary,'inspect',candidate,root)
                        death = kill_at(binary,operation,candidate,root,boundary)
                        recovered = call(binary,'inspect',candidate,root)
                        if boundary == 'beforeCommit':
                            assert recovered == prior, (candidate,operation,boundary,prior,recovered)
                        else:
                            assert int(recovered['revision']) == int(prior['revision'])+1, recovered
                            assert recovered['stateDigest'] != prior['stateDigest'], recovered
                            expected = {'intent':'intentRecorded','reserve':'effectReserved','outcome':'committed'}
                            if operation in expected: assert recovered['status'] == expected[operation], recovered
                            if operation == 'intent':
                                assert recovered['retired'] and int(recovered['coverageEpoch']) == int(prior['coverageEpoch'])+1, recovered
                            else: assert recovered['coverageEpoch'] == prior['coverageEpoch'], recovered
                            if operation == 'outcome': assert recovered['checkpoint']['authoredDigest'] == hashlib.sha256(b'next-authored').hexdigest(), recovered
                            if operation == 'certify': assert recovered['certificate']['coverageEpoch'] == prior['coverageEpoch'], recovered
                        reconciled = call(binary,operation,candidate,root)
                        if boundary == 'afterCommit': assert reconciled == recovered, (operation,reconciled,recovered)
                        replay = call(binary,operation,candidate,root)
                        assert replay == reconciled, (operation,replay,reconciled)
                        assert call(binary,'inspect',candidate,root) == replay
                        cases.append({'candidate':candidate,'operation':operation,'boundary':boundary,'repetition':repetition,
                            'death':death,'prior':prior,'recovered':recovered,'reconciled':reconciled,
                            'exact_replay_no_write':True,'status':'passed'})
    assert before == {p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in files}
    output.write_text(json.dumps({'schema':'aurelian.recovery-authority.process-characterization.v1',
        'command':os.sys.argv,'developer':str(developer),'sources_sha256':before,'cases':cases,
        'limits':['SIGKILL/reopen is not power-loss proof.',
                  'Owned metadata fixture only; no actual source effect, provider or restore.',
                  'Separate fixture directories do not establish independent failure domains.']},indent=2)+'\n')
    print(json.dumps({'output':str(output),'cases':len(cases)}))

if __name__ == '__main__': main()
