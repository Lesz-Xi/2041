#!/usr/bin/env python3
"""Owned native namespace crash/restart + comparable fixture growth; no app/live data."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import statistics
import tempfile
import characterize_authored_storage as owned

ROOT = Path(__file__).resolve().parents[1]
SOURCES = [
    "sources/ContextWorkflow/ContextWorkIDs.swift",
    "sources/ContextWorkflow/ContextWorkModels.swift",
    "sources/ContextWorkflow/ContextWorkflowEvent.swift",
    "sources/ContextWorkflow/ContextAuthoredWork.swift",
    "sources/ContextWorkflow/ContextCheckpointReadMetrics.swift",
    "sources/ContextWorkflow/ContextValidatedCheckpointRead.swift",
    "sources/ContextWorkflow/ContextAuthoredWorkStore.swift",
    "sources/ContextWorkflow/ContextAuthoredWindowSelection.swift",
    "sources/ContextWorkflow/ContextSelectedWorkReadScheduler.swift",
    "sources/ContextWorkflow/ContextAuthoredWorkHost.swift",
    "sources/ContextWorkflow/ContextObservationAdmission.swift",
    "sources/ContextWorkflow/ContextDurableObservationAdmission.swift",
    "tools/qualified-observation-probe/main.swift",
]
MARKER = "owned qualified observation fixture v1\n"


def fixture_at(path: Path) -> Path:
    path.mkdir(mode=0o700)
    (path / ".qualified-observation-fixture").write_text(MARKER)
    return path


def distribution(samples: list[float]) -> dict[str, float | int]:
    ordered = sorted(samples)
    return {"n": len(samples), "p50_ms": statistics.median(samples),
            "p95_ms": ordered[min(len(ordered)-1, (len(ordered)*95+99)//100-1)],
            "maximum_ms": ordered[-1]}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--workload-repetitions", type=int, default=2)
    args = parser.parse_args()
    if not 1 <= args.workload_repetitions <= 3:
        parser.error("workload repetitions must be 1..3")
    output = args.output.resolve()
    if output.exists(): parser.error("output must be new; do not overwrite evidence")
    developer = Path(os.environ.get("DEVELOPER_DIR", owned.execute(["xcode-select", "-p"]).strip()))
    sdk = developer / "Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
    crashes: list[dict[str, object]] = []
    workloads: list[dict[str, object]] = []
    with tempfile.TemporaryDirectory(prefix="qualified-observation-characterization-") as directory:
        temporary = Path(directory); binary = temporary / "probe"
        build = [str(developer / "Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"),
                 "-swift-version", "5", "-warnings-as-errors", "-O", "-sdk", str(sdk)]
        build.extend(str(ROOT / source) for source in SOURCES)
        build.extend(["-o", str(binary)])
        owned.execute(build, timeout=120)
        for candidate in ["bundle", "sqlite"]:
            for phase in ["beforeCommit", "afterCommit"]:
                for repetition in range(3):
                    fixture = fixture_at(temporary / f"crash-{candidate}-{phase}-{repetition}")
                    owned.execute([str(binary), "bootstrap", candidate, str(fixture)])
                    killed = owned.stop_and_kill([str(binary), "write", candidate, str(fixture), phase])
                    inspect = lambda: json.loads(owned.execute([str(binary), "inspect", candidate, str(fixture)]))
                    recovered = inspect()
                    expected = 1 if phase == "afterCommit" else 0
                    assert recovered["targetPresent"] == expected and recovered["events"] == 1+expected
                    assert recovered["authoredVersion"] == 2 and recovered["sourceMembershipAndOriginalBytes"] == 1
                    owned.execute([str(binary), "replay", candidate, str(fixture)])
                    once = inspect()
                    owned.execute([str(binary), "replay", candidate, str(fixture)])
                    twice = inspect()
                    assert once == twice and once["events"] == 2 and once["targetPresent"] == 1
                    crashes.append({"candidate": candidate, "phase": phase, "repetition": repetition,
                                    "writer_exit": killed, "recovered": recovered,
                                    "exact_replay": twice, "status": "passed"})
            for profile in ["small", "medium", "large"]:
                for repetition in range(args.workload_repetitions):
                    fixture = fixture_at(temporary / f"workload-{candidate}-{profile}-{repetition}")
                    metrics = json.loads(owned.execute([str(binary), "workload", candidate, str(fixture), profile], timeout=240))
                    assert metrics["restoredHeadsAndReceipts"] and metrics["restoredScopeAndBytes"]
                    samples = metrics.pop("authoredWriteMilliseconds")
                    native_samples = metrics.pop("namespaceWriteMilliseconds")
                    workloads.append({"candidate": candidate, "repetition": repetition, **metrics,
                                      "authored_write_distribution": distribution(samples),
                                      "namespace_write_distribution": distribution(native_samples),
                                      "status": "passed"})
                    print(candidate, profile, repetition, "p95 authored ms", round(distribution(samples)["p95_ms"], 3), flush=True)
    evidence = {"schema": "aurelian.native-observation.characterization.v1", "status": "passed",
                "sdk": str(sdk), "compiler_optimization": "-O", "crash_cases": crashes,
                "workloads": workloads, "profiles": {"small": 12, "medium": 48, "large": 192},
                "revisions_per_work": 4, "projects_per_workload": 3,
                "source_sha256": {p: hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in SOURCES},
                "harness_sha256": {str(Path(__file__).relative_to(ROOT)): hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                                   "tools/characterize_authored_storage.py": hashlib.sha256((ROOT/"tools/characterize_authored_storage.py").read_bytes()).hexdigest()},
                "limits": ["Synthetic sequential workload; no active sessions, UI responsiveness, concurrent queue capacity or user benefit proof.",
                           "Operation distributions include growing-ledger create/associate/revise or register/capture work; not homogeneous steady-state service latency.",
                           "File-size sum is measured before owned rebuild, not peak allocation/RSS, filesystem block usage or write amplification.",
                           "Reopen/rebuild totals include full integrity inspection, not pure startup time; restore uses owned native snapshots into NEW fixtures, not external archive admission.",
                           "SIGKILL/restart is not power-loss/torn-write proof. Observation and authored ledgers are distinct transactions; association receipts do not prove task correctness.",
                           "Whole-ledger candidates remain bounded prototypes. No indexed-schema backend selection, live migration or app enablement is performed."]}
    output.write_text(json.dumps(evidence, indent=2)+"\n")
    print(f"Passed {len(crashes)} namespace crash cases and {len(workloads)} workload/owned-rebuild profiles: {output}")


if __name__ == "__main__": main()
