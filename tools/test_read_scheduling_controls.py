#!/usr/bin/env python3
"""Disposable publication guard-removal controls, no production source mutation."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import tempfile
import characterize_authored_storage as owned
from test_selected_read_controls import NATIVE, TEST

ROOT = Path(__file__).resolve().parents[1]
NAMES = ["testScheduledLateCancellationSuppressesLockedPublication",
         "testScheduledLateDeadlineSuppressesLockedPublication",
         "testScheduledIndependentWriterChangeRejectsPageBeforePublication",
         "testScheduledSnapshotLockExcludesIndependentWriterThroughPublication",
         "testScheduledPublicationRejectsSelectionChurnAndKeepsEditorsBound"]
STORE = "sources/ContextWorkflow/ContextAuthoredWorkStore.swift"
SCHEDULER = "sources/ContextWorkflow/ContextSelectedWorkReadScheduler.swift"


def replacement(path: Path, old: str, new: str) -> None:
    text = path.read_text()
    assert text.count(old) == 1, (path.name, old)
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
    source_hashes = {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in NATIVE + [TEST]}
    records: list[dict[str, object]] = []
    controls = ["intact", "late-cancel-guard-removed", "late-deadline-guard-removed",
                "checkpoint-identity-guard-removed", "persisted-publication-lock-removed", "selection-slot-guard-removed"]
    with tempfile.TemporaryDirectory(prefix="read-publication-controls-") as directory:
        for index, control in enumerate(controls):
            target = Path(directory) / control
            target.mkdir(mode=0o700)
            (target / ".owned-publication-control").write_text("owned disposable publication control v1\n")
            for p in NATIVE + [TEST]:
                copy = target / p; copy.parent.mkdir(parents=True, exist_ok=True); copy.write_bytes((ROOT / p).read_bytes())
            if index == 1:
                replacement(target / SCHEDULER, "if let denial = denial { value = denial }", "if let denial = ignoredFixtureDenial(denial) { value = denial }")
                with (target / SCHEDULER).open("a") as handle:
                    handle.write("\nprivate func ignoredFixtureDenial(_ value: AuthoredScheduledReadOutcome?) -> AuthoredScheduledReadOutcome? { nil }\n")
            if index == 2:
                replacement(target / SCHEDULER, "else if now < admittedAt || now >= deadline { value = .expired }", "else if ignoredFixtureDeadline(now) { value = .expired }")
                with (target / SCHEDULER).open("a") as handle:
                    handle.write("\nprivate func ignoredFixtureDeadline(_ value: UInt64) -> Bool { false }\n")
            if index == 3:
                replacement(target / STORE, "guard digest == page.proof.digest else { throw AuthoredWorkError.staleContext }", "_ = digest // Disposable guard removal only.")
            if index == 4:
                replacement(target / STORE, "try locked { try operation(readUnlocked()) }", "try operation(read())")
                replacement(target / STORE,
                    '        lock.lock(); defer { lock.unlock() }\n        // Reserve the source ledger against independent writers/processes, not just this lock.\n        try execute("BEGIN IMMEDIATE")\n        defer { try? execute("ROLLBACK") }\n        return try operation(readUnlocked())',
                    '        return try operation(read())')
            if index == 5:
                replacement(target / SCHEDULER, "guard self.selection == selection, latest == id, selection.work == page.work else { return false }", "// Disposable selection/latest-request guard removal only.")
            runner = target / "main.swift"
            runner.write_text("import Foundation\nimport XCTest\nlet names = " + json.dumps(NAMES) + "\n"
                + 'let suite = XCTestSuite(name: "Publication sensitivity")\n'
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
            outcomes: dict[str, int] = {}
            for line in log.splitlines():
                if line.startswith("CONTROL_TEST_FAILURES|"):
                    _, name, count = line.split("|")
                    outcomes[next(namepart for namepart in NAMES if namepart in name)] = int(count)
            assert set(outcomes) == set(NAMES) and all(count >= 0 for count in outcomes.values())
            expected = set() if index == 0 else {NAMES[index - 1]}
            assert {name for name, count in outcomes.items() if count > 0} == expected, (control, outcomes, expected)
            records.append({"control": control, "executions": len(NAMES), "test_failures": outcomes,
                            "expected_result_observed": True, "log_sha256": hashlib.sha256(log.encode()).hexdigest()})
            print(control, "failures", sum(outcomes.values()), flush=True)
    assert all(hashlib.sha256((ROOT / p).read_bytes()).hexdigest() == h for p, h in source_hashes.items())
    evidence = {"schema": "aurelian.read-scheduling.sensitivity.v1", "status": "passed", "controls": records,
                "tests": NAMES, "source_sha256": source_hashes, "harness_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                "limits": ["Disposable source-copy and owned-fixture controls; no production guard mutation or release proof."]}
    with output.open("x") as handle: handle.write(json.dumps(evidence, indent=2) + "\n")


if __name__ == "__main__": main()
