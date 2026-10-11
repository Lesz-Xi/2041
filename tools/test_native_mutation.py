#!/usr/bin/env python3
"""Standalone owned native fixtures. Not app integration, production recovery or release CI."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
from characterize_checkpoint_backup import NATIVE

ROOT = Path(__file__).resolve().parents[1]
TEST = 'ModernTests/ContextNativeMutationCoordinatorTests.swift'
SOURCE = 'sources/ContextWorkflow/ContextNativeMutationCoordinator.swift'


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--expect-api-red', action='store_true')
    parser.add_argument('--select', action='append', default=[])
    parser.add_argument('--expect-test-failure', action='store_true')
    args = parser.parse_args()
    out = args.output.resolve()
    if out.exists(): parser.error('Evidence directory must be new')
    out.mkdir(mode=0o700)
    developer = Path(subprocess.check_output(['xcode-select', '-p'], text=True).strip())
    platform = developer/'Platforms/MacOSX.platform'
    frameworks = platform/'Developer/Library/Frameworks'
    command = [str(developer/'Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'),
               '-swift-version', '5', '-warnings-as-errors', '-sdk', str(platform/'Developer/SDKs/MacOSX.sdk'),
               '-F', str(frameworks), '-I', str(platform/'Developer/usr/lib'),
               '-L', str(platform/'Developer/usr/lib'), '-lXCTestSwiftSupport']
    for folder in [frameworks, platform/'Developer/usr/lib', platform/'Developer/Library/PrivateFrameworks']:
        command += ['-Xlinker', '-rpath', '-Xlinker', str(folder)]
    command += ['-D', 'AUTHORED_FOUNDATION_STANDALONE']
    sources = NATIVE + ['sources/ContextWorkflow/ContextRecoveryAuthority.swift']
    if (ROOT/SOURCE).exists(): sources += [SOURCE]
    hashes = {p: hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in sources + [TEST, 'tools/test_native_mutation.py']}
    baseline = out/'baseline.swift'
    baseline.write_text('import Foundation\nimport XCTest\nprint("BASELINE_COMPILER_OK")\n')
    # Top-level code must live in main.swift, not an arbitrary runner filename.
    runner = out/'main.swift'
    runner.write_bytes(baseline.read_bytes())
    control_command = command + [str(ROOT/p) for p in sources] + [str(runner), '-o', str(out/'baseline')]
    control = subprocess.run(control_command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=180)
    (out/'baseline-compile.log').write_text(control.stdout)
    if control.returncode != 0: raise RuntimeError('Baseline compiler failed; not API-red')
    discovered = re.findall(r'^    func (test\w+)\(', (ROOT/TEST).read_text(), re.M)
    assert discovered and len(discovered) == len(set(discovered))
    names = args.select or discovered
    assert names and len(names) == len(set(names)) and set(names).issubset(discovered)
    runner.write_text('import Foundation\nimport XCTest\n'
        'let selected = '+json.dumps(names)+'\n'
        'let suite = XCTestSuite(name: "Native mutation fixture")\n'
        'for test in ContextNativeMutationCoordinatorTests.defaultTestSuite.tests where selected.contains(where: { test.name.contains($0) }) { suite.addTest(test) }\n'
        f'guard suite.testCaseCount == {len(names)} else {{ exit(2) }}\nsuite.run()\n'
        f'guard let run = suite.testRun, run.executionCount == {len(names)} else {{ exit(2) }}\n'
        'print("EXECUTIONS=\\(run.executionCount) FAILURES=\\(run.failureCount) SKIPPED=\\(run.skipCount)")\n'
        'exit(run.hasSucceeded && run.skipCount == 0 ? 0 : 1)\n')
    full_command = command + [str(ROOT/p) for p in sources + [TEST]] + [str(runner), '-o', str(out/'tests')]
    compile_run = subprocess.run(full_command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=180)
    (out/'compile.log').write_text(compile_run.stdout)
    report = {'scope': __doc__, 'source_sha256': hashes, 'baseline_compile_exit': control.returncode,
              'compile_exit': compile_run.returncode, 'compile_command': full_command, 'api_red': args.expect_api_red}
    if args.expect_api_red:
        assert not (ROOT/SOURCE).exists(), 'API already exists'
        assert compile_run.returncode != 0
        assert re.search(r"cannot find (?:type )?'ContextNativeMutationCoordinator' in scope", compile_run.stdout)
        report['intended_missing_symbol'] = 'ContextNativeMutationCoordinator'
    else:
        if compile_run.returncode: raise RuntimeError('Native mutation compile failed: '+compile_run.stdout[-6000:])
        # communicate() drains both pipes; fixture markers are parsed only from stdout.
        # XCTest stderr can otherwise interleave inside a buffered stdout marker.
        run = subprocess.run([str(out/'tests')], text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=180)
        (out/'stdout.log').write_text(run.stdout)
        (out/'stderr.log').write_text(run.stderr)
        (out/'tests.log').write_text(run.stderr+'\n--- stdout ---\n'+run.stdout)
        report['run_exit'] = run.returncode
        match = re.search(r'EXECUTIONS=(\d+) FAILURES=(\d+) SKIPPED=(\d+)', run.stdout)
        assert match, run.stdout[-6000:]
        report.update(executions=int(match[1]), failures=int(match[2]), skipped=int(match[3]))
        completed = re.findall(r'^MUTATION_FIXTURE_COMPLETE\|([^|\r\n]+)\|(bundle|sqlite)$', run.stdout, re.M)
        report['fixture_completions'] = completed
        for name in names:
            if name not in ('testFrozenAPIRequiresNativeCoordinator', 'testMainThreadDenied'):
                assert sum(1 for test, _ in completed if name in test) == 2, ('Aborted fixture', name)
        if args.expect_test_failure:
            assert len(names) == 1 and run.returncode == 1 and report['failures'] > 0 and report['skipped'] == 0
            assert 'XCTAssert' in (run.stdout+run.stderr) and names[0] in (run.stdout+run.stderr), 'Expected assertion failure missing'
            report['intended_failed_test'] = names[0]
        else:
            assert run.returncode == 0 and report['failures'] == report['skipped'] == 0
    for name, value in hashes.items(): assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest() == value
    report['logs_sha256'] = {f.name: hashlib.sha256(f.read_bytes()).hexdigest() for f in out.glob('*.log')}
    (out/'result.json').write_text(json.dumps(report, indent=2)+'\n')
    print(json.dumps(report, indent=2))

if __name__ == '__main__': main()
