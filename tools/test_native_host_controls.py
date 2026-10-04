#!/usr/bin/env python3
"""Native host sensitivity in disposable source copies and owned test stores only."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import tempfile
import characterize_authored_storage as owned
from test_selected_read_controls import NATIVE, TEST

ROOT = Path(__file__).resolve().parents[1]
HOST = "sources/ContextWorkflow/ContextAuthoredWorkHost.swift"
WINDOW = "sources/ContextWorkflow/ContextAuthoredWindowSelection.swift"
STORE = "sources/ContextWorkflow/ContextAuthoredWorkStore.swift"
NAMES = ["testHostLateExpiryAndCancellationInsideValidationDoNotApplySelection",
         "testHostReservedSaveReportsActualOutcomeAfterCloseAndStop",
         "testHostEditsDuringReceiptValidationCannotBeSilentlyCleared",
         "testHostFactorySharesOneOwnerAndRejectsMainThreadAndOtherRoot",
         "testHostFinalClockSamplingLinearizesWithCancellation"]


def replace(path: Path, old: str, new: str) -> None:
    text = path.read_text()
    assert text.count(old) == 1, (path, old)
    path.write_text(text.replace(old, new))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    if output.exists(): parser.error("output must be new")
    developer = Path(os.environ.get("DEVELOPER_DIR") or owned.execute(["xcode-select", "-p"]).strip())
    platform = developer / "Platforms/MacOSX.platform"
    frameworks = platform / "Developer/Library/Frameworks"
    original = {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in NATIVE + [TEST]}
    controls = ["intact", "late-ticket-eligibility-removed", "reserved-write-outcome-removed",
                "newer-draft-protection-removed", "factory-reuse-removed",
                "command-clock-sampled-before-lock", "read-clock-sampled-before-lock"]
    records = []
    with tempfile.TemporaryDirectory(prefix="native-host-controls-") as directory:
        for index, control in enumerate(controls):
            target = Path(directory) / control
            target.mkdir(mode=0o700)
            for p in NATIVE + [TEST]:
                copy = target / p
                copy.parent.mkdir(parents=True, exist_ok=True)
                copy.write_bytes((ROOT / p).read_bytes())
            if index == 1:
                replace(target / HOST, "if let denied = eligibilityLocked(now: clock()) { value = denied }",
                        "if let denied = ignoredHostEligibility(clock()) { value = denied }")
                with (target / HOST).open("a") as f:
                    f.write("\nprivate func ignoredHostEligibility(_ now: UInt64) -> AuthoredHostOutcome? { nil }\n")
            if index == 2:
                replace(target / HOST, "if outcome == nil && !writing && denial == nil", "if outcome == nil && denial == nil")
                replace(target / HOST, "outcome = writing ? value : (denial ?? value)", "outcome = denial ?? value")
            if index == 3:
                replace(target / WINDOW,
                    "guard hostSavedDraftGeneration == hostDraftGeneration else { throw AuthoredWorkError.dirtyEditor }",
                    "// Disposable newer-draft guard removal only.")
            if index == 4:
                replace(target / STORE, "if let host = openedHost { return host }", "// Disposable host reuse guard removal only.")
            if index == 5:
                replace(target / HOST,
                    "        condition.lock(); defer { condition.unlock() }\n        if let outcome = outcome { return outcome }\n        let value: AuthoredHostOutcome\n        if let denied = eligibilityLocked(now: clock()) { value = denied }",
                    "        let sampled = clock() // Disposable early sample only.\n        condition.lock(); defer { condition.unlock() }\n        if let outcome = outcome { return outcome }\n        let value: AuthoredHostOutcome\n        if let denied = eligibilityLocked(now: sampled) { value = denied }")
            if index == 6:
                replace(target / "sources/ContextWorkflow/ContextSelectedWorkReadScheduler.swift",
                    "        condition.lock(); defer { condition.unlock() }\n        // The trusted native clock must be bounded/non-reentrant. Sample after locking, not\n        // before a potentially delayed lock acquisition. This is not a delivery callback.\n        let now = clock()",
                    "        let now = clock() // Disposable early sample only.\n        condition.lock(); defer { condition.unlock() }")
            runner = target / "main.swift"
            runner.write_text("import Foundation\nimport XCTest\nlet names = " + json.dumps(NAMES) + "\n"
                + 'let suite = XCTestSuite(name: "Native host sensitivity")\n'
                + "for test in ContextAuthoredWorkTests.defaultTestSuite.tests where names.contains(where: { test.name.contains($0) }) { suite.addTest(test) }\n"
                + "guard suite.testCaseCount == names.count else { exit(2) }\nsuite.run()\n"
                + "guard let run = suite.testRun, run.executionCount == names.count else { exit(2) }\n"
                + 'for test in suite.tests { print("CONTROL_TEST_FAILURES|\\(test.name)|\\(test.testRun?.failureCount ?? -1)") }\nexit(0)\n')
            command = [str(developer / "Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"),
                "-swift-version", "5", "-warnings-as-errors", "-O", "-sdk", str(platform / "Developer/SDKs/MacOSX.sdk"),
                "-F", str(frameworks), "-I", str(platform / "Developer/usr/lib"), "-L", str(platform / "Developer/usr/lib"), "-lXCTestSwiftSupport",
                "-Xlinker", "-rpath", "-Xlinker", str(frameworks), "-Xlinker", "-rpath", "-Xlinker", str(platform / "Developer/usr/lib"),
                "-Xlinker", "-rpath", "-Xlinker", str(platform / "Developer/Library/PrivateFrameworks"), "-D", "AUTHORED_FOUNDATION_STANDALONE"]
            binary = target / "tests"
            command.extend(str(target / p) for p in NATIVE + [TEST])
            command.extend([str(runner), "-o", str(binary)])
            owned.execute(command, timeout=120)
            log = owned.execute([str(binary)], timeout=90)
            counts = {}
            for line in log.splitlines():
                if line.startswith("CONTROL_TEST_FAILURES|"):
                    _, name, count = line.split("|")
                    counts[next(part for part in NAMES if part in name)] = int(count)
            assert set(counts) == set(NAMES) and all(n >= 0 for n in counts.values()), counts
            expected = set() if index == 0 else {NAMES[min(index - 1, 4)]}
            assert {name for name, count in counts.items() if count > 0} == expected, (control, counts, expected)
            records.append({"control": control, "executions": len(NAMES), "test_failures": counts,
                            "expected_result_observed": True, "log_sha256": hashlib.sha256(log.encode()).hexdigest()})
            print(control, counts, flush=True)
    assert all(hashlib.sha256((ROOT / p).read_bytes()).hexdigest() == h for p, h in original.items())
    evidence = {"schema": "aurelian.native-host.sensitivity.v1", "status": "passed", "tests": NAMES,
                "controls": records, "source_sha256": original,
                "harness_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                "limits": ["Disposable native source copies and owned fixtures; not live app or release proof."]}
    with output.open("x") as f: f.write(json.dumps(evidence, indent=2) + "\n")


if __name__ == "__main__": main()
