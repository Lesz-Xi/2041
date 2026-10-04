#!/usr/bin/env python3
"""Sensitivity controls in disposable source copies; never mutate original admission/cache guards."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import tempfile
import characterize_authored_storage as owned
from characterize_selected_reads import SOURCES

ROOT = Path(__file__).resolve().parents[1]
NATIVE = [p for p in SOURCES if p.startswith("sources/")]
TEST = "ModernTests/ContextAuthoredWorkTests.swift"
NAMES = ["testIndexedCorrectionWithdrawalAndDeletionInvalidateViewsAndReceipts",
         "testIndexedUnrelatedCorruptionFailsClosedAndOwnedRestoreRevalidates",
         "testCachedAdmissionSnapshotStillExcludesIndependentRevocationDuringLookup"]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    if output.exists():
        parser.error("output must be new")
    developer = Path(os.environ.get("DEVELOPER_DIR") or owned.execute(["xcode-select", "-p"]).strip())
    platform = developer / "Platforms/MacOSX.platform"
    frameworks = platform / "Developer/Library/Frameworks"
    records: list[dict[str, object]] = []
    original_hashes = {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in NATIVE + [TEST]}
    with tempfile.TemporaryDirectory(prefix="selected-read-guard-controls-") as directory:
        scratch = Path(directory)
        for control in ["intact", "fingerprint-guard-removed", "snapshot-lock-removed"]:
            target = scratch / control
            target.mkdir(mode=0o700)
            (target / ".owned-selected-read-control").write_text("owned disposable source-copy control v1\n")
            for p in NATIVE + [TEST]:
                copy = target / p
                copy.parent.mkdir(parents=True, exist_ok=True)
                copy.write_bytes((ROOT / p).read_bytes())
            if control == "fingerprint-guard-removed":
                path = target / "sources/ContextWorkflow/ContextValidatedCheckpointRead.swift"
                text = path.read_text()
                old = "cached.digest == digest"
                assert text.count(old) == 1
                path.write_text(text.replace(old, "true"))
            if control == "snapshot-lock-removed":
                path = target / "sources/ContextWorkflow/ContextDurableObservationAdmission.swift"
                text = path.read_text()
                old = "backend.withLockedSnapshot { bytes in"
                assert text.count(old) == 1
                text = text.replace(old, "unprotectedFixtureSnapshot { bytes in")
                text += "\nprivate extension ContextDurableObservationAdmission {\n"
                text += "    func unprotectedFixtureSnapshot<T>(_ operation: (Data?) throws -> T) throws -> T { try operation(backend.read()) }\n}\n"
                path.write_text(text)
            runner = target / "main.swift"
            names = ", ".join(json.dumps(name) for name in NAMES)
            runner.write_text("import Foundation\nimport XCTest\n"
                + f"let names = [{names}]\n"
                + 'let suite = XCTestSuite(name: "Selected read sensitivity")\n'
                + "for test in ContextAuthoredWorkTests.defaultTestSuite.tests where names.contains(where: { test.name.contains($0) }) { suite.addTest(test) }\n"
                + "guard suite.testCaseCount == names.count else { exit(2) }\n"
                + "suite.run()\n"
                + "guard let run = suite.testRun, run.executionCount == names.count else { exit(2) }\n"
                + 'print("CONTROL_EXECUTIONS=\\(run.executionCount) CONTROL_FAILURES=\\(run.failureCount)")\n'
                + 'for test in suite.tests { print("CONTROL_TEST_FAILURES|\\(test.name)|\\(test.testRun?.failureCount ?? -1)") }\n'
                + "exit(0)\n")
            binary = target / "tests"
            command = [str(developer / "Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"),
                       "-swift-version", "5", "-warnings-as-errors", "-O", "-sdk", str(platform / "Developer/SDKs/MacOSX.sdk"),
                       "-F", str(frameworks), "-I", str(platform / "Developer/usr/lib"),
                       "-L", str(platform / "Developer/usr/lib"), "-lXCTestSwiftSupport",
                       "-Xlinker", "-rpath", "-Xlinker", str(frameworks),
                       "-Xlinker", "-rpath", "-Xlinker", str(platform / "Developer/usr/lib"),
                       "-Xlinker", "-rpath", "-Xlinker", str(platform / "Developer/Library/PrivateFrameworks"),
                       "-D", "AUTHORED_FOUNDATION_STANDALONE"]
            command.extend(str(target / p) for p in NATIVE + [TEST])
            command.extend([str(runner), "-o", str(binary)])
            owned.execute(command, timeout=120)
            result = owned.execute([str(binary)], timeout=60)
            match = re.search(r"CONTROL_EXECUTIONS=(\d+) CONTROL_FAILURES=(\d+)", result)
            assert match and int(match[1]) == len(NAMES)
            failures = int(match[2])
            outcomes: dict[str, int] = {}
            for line in result.splitlines():
                if line.startswith("CONTROL_TEST_FAILURES|"):
                    _, name, count = line.split("|")
                    method = next(method for method in NAMES if method in name)
                    outcomes[method] = int(count)
            assert set(outcomes) == set(NAMES) and all(count >= 0 for count in outcomes.values())
            # The shared fingerprint guard protects authored reads AND cached source revocation.
            expected_failed = set(NAMES) if control == "fingerprint-guard-removed" else {NAMES[2]} if control == "snapshot-lock-removed" else set()
            observed_failed = {method for method, count in outcomes.items() if count > 0}
            assert observed_failed == expected_failed, (control, outcomes, sorted(expected_failed))
            records.append({"control": control, "executions": len(NAMES), "failures": failures, "test_failures": outcomes,
                            "expected_result_observed": True,
                            "test_log_sha256": hashlib.sha256(result.encode()).hexdigest()})
            print(control, "executions", len(NAMES), "failures", failures, flush=True)
    assert all(hashlib.sha256((ROOT / p).read_bytes()).hexdigest() == h for p, h in original_hashes.items())
    evidence = {"schema": "aurelian.selected-read.sensitivity.v1", "status": "passed", "controls": records,
                "tests": NAMES, "source_sha256": original_hashes,
                "harness_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                "limits": ["Disposable source-copy controls, owned fixtures, no production guard mutation or release proof."]}
    with output.open("x") as handle:
        handle.write(json.dumps(evidence, indent=2) + "\n")


if __name__ == "__main__":
    main()
