#!/usr/bin/env python3
"""SIGKILL/reopen owned synthetic native fixtures. Not power-loss or app disaster recovery."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import signal
import subprocess
import tempfile
from test_native_mutation import ROOT, SOURCE, NATIVE


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--compile-manifest', type=Path, required=True)
    args = parser.parse_args()
    out = args.output.resolve()
    if out.exists(): parser.error('Evidence directory must be new')
    out.mkdir(mode=0o700)
    manifest = json.loads(args.compile_manifest.read_text())
    helper = 'tools/native-mutation-probe/main.swift'
    paths = NATIVE + ['sources/ContextWorkflow/ContextRecoveryAuthority.swift', SOURCE, helper, 'tools/test_native_mutation_death.py']
    hashes = {p: hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in paths}
    # Use the same pinned successful graph/options, replacing only XCTest/runner entries.
    command = manifest['compile_command'][:-4] + [str(ROOT/helper), '-o', str(out/'probe')]
    (out/'manifest.json').write_text(json.dumps({'scope': __doc__, 'source_sha256': hashes, 'compile_command': command}, indent=2)+'\n')
    (out/'probe-source.swift').write_bytes((ROOT/helper).read_bytes())
    compile_run = subprocess.run(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=180)
    (out/'compile.log').write_text(compile_run.stdout)
    assert compile_run.returncode == 0, compile_run.stdout[-6000:]
    phases = [('after-intent', 'pendingUnreserved', 2, 1), ('after-reservation', 'rejectedNoLocalCommit', 2, 0),
              ('observation-before-commit', 'rejectedNoLocalCommit', 2, 0),
              ('observation-after-commit', 'committed', 1, 0), ('after-outcome', 'committed', 1, 0)]
    records = []
    with tempfile.TemporaryDirectory(prefix='native-mutation-death.') as directory:
        base = Path(directory)
        for candidate in ('bundle', 'sqlite'):
            for phase, outcome, count, pending in phases:
                root = base/f'{candidate}-{phase}'; root.mkdir(mode=0o700)
                (root/'.owned-native-mutation-fixture').write_text('owned native mutation fixture v1\n')
                def run(mode: str) -> subprocess.CompletedProcess[str]:
                    return subprocess.run([str(out/'probe'), mode, str(root), candidate, phase], text=True,
                                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=45)
                create = run('create'); assert create.returncode == 0, create.stdout
                killed = run('delete'); assert killed.returncode == -signal.SIGKILL, (candidate, phase, killed.returncode, killed.stdout)
                reopened = run('reconcile'); assert reopened.returncode == 0, reopened.stdout
                observed = json.loads(reopened.stdout)
                expected = {'cleanup': outcome, 'denial': 'accepted', 'observations': count, 'pending': pending}
                assert observed == expected, (candidate, phase, observed)
                replay = run('reconcile'); assert replay.returncode == 0 and json.loads(replay.stdout) == observed, replay.stdout
                logs = '\n'.join([create.stdout, killed.stdout, reopened.stdout, replay.stdout])
                log = out/f'{candidate}-{phase}.log'; log.write_text(logs)
                records.append({'candidate': candidate, 'boundary': phase, 'death_signal': 'SIGKILL', 'observed': observed,
                                'reopen_and_replay_completed': True, 'log_sha256': hashlib.sha256(log.read_bytes()).hexdigest()})
    for name, value in hashes.items(): assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest() == value
    report = {'scope': __doc__, 'source_sha256': hashes, 'compile_command': command,
              'process_death_cases_completed': len(records), 'records': records, 'app_or_power_loss_claim': False}
    (out/'result.json').write_text(json.dumps(report, indent=2)+'\n')
    print(json.dumps({'process_death_cases_completed': len(records), 'output': str(out)}, indent=2))

if __name__ == '__main__': main()
