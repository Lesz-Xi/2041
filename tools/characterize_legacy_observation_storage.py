#!/usr/bin/env python3
"""Owned JSONL/manifest vs native observation controls; never app/live stores."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import statistics
import tempfile
import characterize_authored_storage as owned

ROOT = Path(__file__).resolve().parents[1]
LEGACY = "sources/ContextWorkflow/ContextWorkStore.swift"
HELPER = "tools/legacy-observation-storage-probe/main.swift"
SOURCES = [
    "sources/ContextWorkflow/ContextWorkIDs.swift",
    "sources/ContextWorkflow/ContextWorkModels.swift",
    "sources/ContextWorkflow/ContextWorkflowEvent.swift",
    "sources/ContextWorkflow/ContextWorkValidation.swift", LEGACY,
    "sources/ContextWorkflow/ContextAuthoredWork.swift",
    "sources/ContextWorkflow/ContextCheckpointReadMetrics.swift",
    "sources/ContextWorkflow/ContextValidatedCheckpointRead.swift",
    "sources/ContextWorkflow/ContextAuthoredWorkStore.swift",
    "sources/ContextWorkflow/ContextAuthoredWindowSelection.swift",
    "sources/ContextWorkflow/ContextSelectedWorkReadScheduler.swift",
    "sources/ContextWorkflow/ContextAuthoredWorkHost.swift",
    "sources/ContextWorkflow/ContextObservationAdmission.swift",
    "sources/ContextWorkflow/ContextDurableObservationAdmission.swift", HELPER,
]
MARKER_NAME = ".legacy-observation-storage-fixture"
MARKER = "owned legacy observation storage comparison v1\n"


def require(condition: bool, message: str) -> None:
    if not condition:
        raise RuntimeError(message)


def fixture_at(path: Path) -> Path:
    path.mkdir(mode=0o700)
    (path / MARKER_NAME).write_text(MARKER)
    return path.resolve()


def distribution(samples: list[float]) -> dict[str, float | int]:
    ordered = sorted(samples)
    require(bool(ordered), "Empty measured operation distribution")
    return {"n": len(samples), "p50_ms": statistics.median(samples),
            "p95_ms": ordered[min(len(ordered)-1, (len(ordered)*95+99)//100-1)],
            "maximum_ms": ordered[-1]}


def build_probe(developer: Path, sdk: Path, binary: Path,
                legacy_source: Path | None = None, hooks: bool = True) -> None:
    command = [str(developer / "Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"),
               "-swift-version", "5", "-warnings-as-errors", "-O", "-sdk", str(sdk)]
    if hooks:
        command.extend(["-D", "CONTEXT_LEGACY_STORAGE_PROBE"])
    command.extend(str(legacy_source if source == LEGACY and legacy_source else ROOT/source) for source in SOURCES)
    command.extend(["-o", str(binary)])
    owned.execute(command, timeout=150)


def store_tests(developer: Path, sdk: Path, temporary: Path) -> dict[str, object]:
    # Compile the actual first test class, not a parallel reimplementation of the tests.
    source = (ROOT/"ModernTests/ContextWorkStoreTests.swift").read_text()
    test_class = source[source.index("final class ContextWorkStoreTests:"):source.index("final class SourceObservationAdapterTests:")]
    count = len(re.findall(r"^    func test\w+\(", test_class, re.M))
    require(count == 9, "Unexpected legacy store regression discovery count")
    tests = temporary/"StoreTests.swift"
    tests.write_text("import Foundation\nimport XCTest\n" + test_class)
    main = temporary/"main.swift"
    main.write_text('import Foundation\nimport XCTest\n'
        'extension FileManager { func applicationSupportDirectory() -> String? {\n'
        'return URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("unused-app-support").path\n} }\n'
        f'let suite = ContextWorkStoreTests.defaultTestSuite\nguard suite.testCaseCount == {count} else {{ exit(1) }}\n'
        f'suite.run()\nguard let result = suite.testRun, result.executionCount == {count}, result.hasSucceeded else {{ exit(1) }}\n'
        'print("LEGACY_STORE_TESTS_PASSED")\n')
    platform = developer/"Platforms/MacOSX.platform"
    frameworks = platform/"Developer/Library/Frameworks"
    binary = temporary/"store-tests"
    command = [str(developer/"Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"),
               "-swift-version", "5", "-warnings-as-errors", "-sdk", str(sdk),
               "-F", str(frameworks), "-I", str(platform/"Developer/usr/lib"),
               "-L", str(platform/"Developer/usr/lib"), "-lXCTestSwiftSupport"]
    for path in [frameworks, platform/"Developer/usr/lib", platform/"Developer/Library/PrivateFrameworks"]:
        command.extend(["-Xlinker", "-rpath", "-Xlinker", str(path)])
    command.extend(str(ROOT/p) for p in SOURCES[:5])
    command.extend([str(tests), str(main), "-o", str(binary)])
    owned.execute(command, timeout=90)
    log = owned.execute([str(binary)], timeout=90)
    require("LEGACY_STORE_TESTS_PASSED" in log, "Legacy store regression run incomplete")
    (temporary/"store-tests.log").write_text(log)
    return {"count": count, "failures": 0, "hooks_defined": False,
            "source": "ModernTests/ContextWorkStoreTests.swift", "scope": "actual first test class, standalone, not app-hosted"}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--workload-repetitions", type=int, default=2)
    parser.add_argument("--fault-repetitions", type=int, default=3)
    args = parser.parse_args()
    if not 1 <= args.workload_repetitions <= 3 or not 1 <= args.fault_repetitions <= 5:
        parser.error("workload repetitions must be 1..3; fault repetitions 1..5")
    output = args.output.resolve()
    if output.exists() or not output.parent.is_dir():
        parser.error("output must be new with an existing parent directory")
    developer = Path(os.environ.get("DEVELOPER_DIR", owned.execute(["xcode-select", "-p"]).strip()))
    sdk = developer/"Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
    crashes: list[dict[str, object]] = []
    failures: list[dict[str, object]] = []
    controls: list[dict[str, object]] = []
    workloads: list[dict[str, object]] = []
    measured_files = SOURCES + ["ModernTests/ContextWorkStoreTests.swift",
        str(Path(__file__).relative_to(ROOT)), "tools/characterize_authored_storage.py"]
    before_hashes = {p: hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in measured_files}
    with tempfile.TemporaryDirectory(prefix="legacy-observation-comparison-") as directory:
        temporary = Path(directory).resolve()
        tests = store_tests(developer, sdk, temporary)
        print("9 macro-off legacy store tests passed", flush=True)
        binary = temporary/"probe"
        build_probe(developer, sdk, binary)
        call = lambda binary, action, candidate, root, *extra: json.loads(owned.execute(
            [str(binary), action, candidate, str(root), *extra], timeout=360))
        for candidate in ["legacy", "bundle", "sqlite"]:
            phases = ["beforeJSONL", "afterJSONL", "afterManifest"] if candidate == "legacy" else ["beforeCommit", "afterCommit"]
            for phase in phases:
                for repetition in range(args.fault_repetitions):
                    fixture = fixture_at(temporary/f"crash-{candidate}-{phase}-{repetition}")
                    call(binary, "bootstrap", candidate, fixture)
                    killed = owned.stop_and_kill([str(binary), "write", candidate, str(fixture), phase])
                    recovered = call(binary, "inspect", candidate, fixture)
                    expected_events = int(phase in ["afterJSONL", "afterManifest", "afterCommit"])
                    expected_visible = int(phase in ["afterManifest", "afterCommit"])
                    require(recovered == {"priorPreserved": 1, "targetEvents": expected_events, "targetVisible": expected_visible},
                            f"Unexpected {candidate}/{phase} recovery")
                    call(binary, "replay", candidate, fixture)
                    replayed = call(binary, "inspect", candidate, fixture)
                    call(binary, "replay", candidate, fixture)
                    repeated = call(binary, "inspect", candidate, fixture)
                    require(replayed == repeated == {"priorPreserved": 1, "targetEvents": 1, "targetVisible": 1}, "Replay changed or duplicated an effect")
                    crashes.append({"candidate": candidate, "phase": phase, "repetition": repetition,
                                    "writer_exit": killed, "recovered": recovered, "replayed": repeated, "status": "passed"})
            print(candidate, "process-boundary cases passed", flush=True)
        for phase in ["beforeJSONL", "afterJSONL", "afterManifest"]:
            fixture = fixture_at(temporary/f"throw-{phase}")
            call(binary, "bootstrap", "legacy", fixture)
            measured = call(binary, "failure", "legacy", fixture, phase)
            expected_events = int(phase != "beforeJSONL")
            expected_visible = int(phase == "afterManifest")
            require(measured["cacheAfterThrow"] == {"priorPreserved": 1, "targetEvents": 1, "targetVisible": expected_visible}, "Wrong failed-call cache")
            require(measured["diskAfterThrow"] == {"priorPreserved": 1, "targetEvents": expected_events, "targetVisible": expected_visible}, "Wrong failed-call disk")
            require(measured["diskAfterRetry"] == {"priorPreserved": 1, "targetEvents": 1, "targetVisible": 1}
                    and measured["retry"] == {"newEventsReported": 0, "notifications": 0}, "Wrong same-instance retry/notification")
            require(measured["notificationPositiveControl"] == {"newEventsReported": 1, "notifications": 1},
                    "The notification observer was not proven live")
            failures.append({"phase": phase, **measured, "status": "passed"})
            # Sensitivity: remove only this hook call in a disposable source, retaining the API.
            source = (ROOT/LEGACY).read_text()
            token = f"            try probeFault?(.{phase})"
            require(source.count(token) == 1, "Boundary hook is not uniquely removable")
            changed = temporary/f"Legacy-{phase}.swift"
            changed.write_text(source.replace(token, "            // Disposable negative control: boundary hook removed."))
            variant = temporary/f"probe-no-{phase}"
            build_probe(developer, sdk, variant, changed)
            control_root = fixture_at(temporary/f"control-{phase}")
            call(variant, "bootstrap", "legacy", control_root)
            # A removed hook exits normally; it cannot announce READY/SIGSTOP.
            result = call(variant, "write", "legacy", control_root, phase)
            require(result == {"completedWithoutStop": True}, "Removed hook did not bypass its stop")
            require(call(variant, "inspect", "legacy", control_root)["targetVisible"] == 1, "Control failed to write target")
            controls.append({"removed_hook": phase, "announced_ready": False, "normal_exit": True,
                             "variant_source_sha256": hashlib.sha256(changed.read_bytes()).hexdigest(), "status": "passed"})
        print("3 failure/retry and 3 hook-removal controls passed", flush=True)
        macro_off = temporary/"probe-macro-off"
        build_probe(developer, sdk, macro_off, hooks=False)
        root = fixture_at(temporary/"macro-off")
        call(macro_off, "bootstrap", "legacy", root)
        call(macro_off, "replay", "legacy", root)
        require(call(macro_off, "inspect", "legacy", root)["targetVisible"] == 1, "Macro-off baseline failed")
        for profile in ["small", "medium", "large"]:
            fingerprints: set[str] = set()
            for repetition in range(args.workload_repetitions):
                # Deliberately sequential; do not overlap benchmarks with other owned tests.
                for candidate in ["legacy", "bundle", "sqlite"]:
                    root = fixture_at(temporary/f"workload-{candidate}-{profile}-{repetition}")
                    metrics = call(binary, "workload", candidate, root, profile)
                    fingerprints.add(metrics["inputSHA256"])
                    require(metrics["independentlyReopenedEventsMatch"], "Reopened event mismatch")
                    if candidate != "legacy":
                        require(metrics["nativeOriginalBytesMatch"], "Native original-byte mismatch")
                    writes = metrics.pop("appendMilliseconds")
                    warm = metrics.pop("warmHistoryMilliseconds")
                    registrations = metrics.pop("registrationMilliseconds")
                    require(len(writes) == metrics["works"] * 4 and len(warm) == 20, "Wrong operation sample count")
                    require(len(registrations) == (0 if candidate == "legacy" else 3), "Wrong registration count")
                    workloads.append({"candidate": candidate, "profile": profile, "repetition": repetition, **metrics,
                        "append_distribution": distribution(writes), "warm_history_distribution": distribution(warm),
                        "registration_distribution": distribution(registrations) if registrations else None, "status": "passed"})
                    print(candidate, profile, repetition, "append p95 ms", round(distribution(writes)["p95_ms"], 3), flush=True)
            require(len(fingerprints) == 1, "Candidate inputs differ")
    hashes = {p: hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in SOURCES + ["ModernTests/ContextWorkStoreTests.swift"]}
    harnesses = [str(Path(__file__).relative_to(ROOT)), "tools/characterize_authored_storage.py"]
    after_hashes = {p: hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in measured_files}
    require(before_hashes == after_hashes, "Measured source/harness changed during this run")
    evidence = {"schema": "aurelian.legacy-observation-storage.characterization.v1", "status": "passed",
        "sdk": str(sdk), "compiler_optimization": "-O", "legacy_hook_define": "CONTEXT_LEGACY_STORAGE_PROBE",
        "store_tests": tests, "macro_off_probe": "passed", "source_unchanged_during_run": True, "crash_cases": crashes,
        "throwing_cases": failures, "hook_removal_controls": controls, "workloads": workloads,
        "profiles": {"small": 12, "medium": 48, "large": 192}, "projects": 3,
        "events_per_work": 4, "synthetic_label_bytes": 1024, "source_sha256": hashes,
        "harness_sha256": {p: hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in harnesses},
        "limits": [
            "Matched deterministic event inputs, not equivalent persistence/admission/integrity contracts or authored-write comparisons.",
            "Legacy per-work cache has no native freshness/namespace/integrity guarantee; native envelopes are validated whole-ledger reads, not optimized admission queries.",
            "Native registration is separate: three namespaces per workload, not one per work. No registration-free production latency claim.",
            "Sequential growing-ledger synthetic writes; two fresh runs are not statistical superiority, sustained contention, live sessions or UI responsiveness proof.",
            "Reopen inventory includes fresh objects plus all selected-history/visibility verification, not OS process startup, a cold page cache or pure application startup.",
            "Native inventory performs two ledger checks per work; legacy uses per-work JSONL plus cached manifest. This exposes current APIs, not a codec-only benchmark.",
            "File-size sum includes present native journal/auxiliary files; not peak allocation/RSS, blocks, fsync traffic or write amplification.",
            "SIGKILL at owned hooks is not power-loss/torn-write proof. Throwing afterManifest represents lost acknowledgment, not a real filesystem failure.",
            "Hook APIs/calls are compile-time absent from ordinary builds. No app wiring, semantic legacy repair, backup policy, retention/migration, commit or push.",
            "Nine actual legacy store tests ran standalone; no claim to a hosted/full ModernTests or release regression run."]}
    # Exclusive create protects evidence even if another process populated the path mid-run.
    with output.open("x") as stream:
        stream.write(json.dumps(evidence, indent=2) + "\n")
    print(f"Passed {len(crashes)} crash cases, 3 throwing cases, 3 sensitivity controls and {len(workloads)} workloads: {output}")


if __name__ == "__main__":
    main()
