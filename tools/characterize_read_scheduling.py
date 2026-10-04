#!/usr/bin/env python3
"""Owned native scheduler saturation and memory characterization; no app/live data."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import tempfile
import characterize_authored_storage as owned
from characterize_selected_reads import SOURCES as SEED_SOURCES
from characterize_qualified_observations import distribution

ROOT = Path(__file__).resolve().parents[1]
PROBE = "tools/selected-read-scheduler-probe/main.swift"
SOURCES = [p for p in SEED_SOURCES if p.startswith("sources/")] + [PROBE]
CONTRACT = "docs/evidence/operator-engine-foundations/read-scheduling-contract.json"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--repetitions", type=int, default=2)
    args = parser.parse_args()
    if args.repetitions not in [1, 2, 3]:
        parser.error("repetitions must be 1..3")
    output = args.output.resolve()
    if output.exists():
        parser.error("output must be new")
    contract = json.loads((ROOT / CONTRACT).read_text())["experimental_owned_workload_budgets"]
    developer = Path(os.environ.get("DEVELOPER_DIR") or owned.execute(["xcode-select", "-p"]).strip())
    sdk = developer / "Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
    workloads: list[dict[str, object]] = []
    with tempfile.TemporaryDirectory(prefix="selected-read-scheduling-") as directory:
        scratch = Path(directory)
        for name, sources in [("seed", SEED_SOURCES), ("probe", SOURCES)]:
            command = [str(developer / "Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"),
                       "-swift-version", "5", "-warnings-as-errors", "-O", "-sdk", str(sdk)]
            command.extend(str(ROOT / p) for p in sources)
            command.extend(["-o", str(scratch / name)])
            owned.execute(command, timeout=120)
        for candidate in ["bundle", "sqlite"]:
            for count in [12, 48, 192]:
                for repetition in range(args.repetitions):
                    fixture = scratch / f"{candidate}-{count}-{repetition}"
                    fixture.mkdir(mode=0o700)
                    (fixture / ".selected-work-read-fixture").write_text("owned selected read fixture v1\n")
                    owned.execute([str(scratch / "seed"), "seed", candidate, str(fixture), str(count)], timeout=120)
                    metrics = json.loads(owned.execute([str(scratch / "probe"), candidate, str(fixture)], timeout=60))
                    assert metrics["integrity"] and metrics["works"] == count
                    admission = distribution(metrics.pop("admissionMilliseconds"))
                    stats = metrics["statistics"]
                    assert stats["maximumOutstanding"] == 8 and stats["published"] == 8 and stats["capacityRejected"] == 8
                    assert stats["queued"] == 0 and stats["active"] == 0
                    assert all(metrics[p] == 0 for p in ["postPressureAuthoredCheckpointBytes", "postPressureNamespaceCheckpointBytes", "postPressureSlotBodyBytes"])
                    delta = max(0, metrics["processPeakResidentBytes"] - metrics["baselineResidentBytes"])
                    budget = (admission["p95_ms"] <= contract["metadata_admission_or_rejection_p95_ms"]
                              and metrics["burstCompletionMilliseconds"] <= contract["eight_published_warm_burst_ms"]
                              and delta <= contract["process_peak_resident_delta_from_pre_store_baseline_bytes"])
                    workloads.append({"candidate": candidate, "repetition": repetition, **metrics,
                                      "admission_distribution": admission, "peak_resident_delta_bytes": delta,
                                      "experimental_budget_met": budget})
                    print(candidate, count, repetition, "admission p95", round(admission["p95_ms"], 3),
                          "burst ms", round(metrics["burstCompletionMilliseconds"], 3), "peak delta MiB", round(delta / 1048576, 2), "budget", budget, flush=True)
    evidence = {"schema": "aurelian.selected-read.scheduling-characterization.v1", "status": "passed-integrity",
                "sdk": str(sdk), "optimization": "-O", "machine": platform.machine(), "os": platform.platform(),
                "hardware": owned.execute(["sysctl", "-n", "hw.model"]).strip(), "workloads": workloads,
                "contract_sha256": hashlib.sha256((ROOT / CONTRACT).read_bytes()).hexdigest(),
                "source_sha256": {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in sorted(set(SOURCES + SEED_SOURCES))},
                "harness_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                "limits": ["Synthetic native window objects, not live sessions, C12, UI or responsiveness proof.",
                           "Resident and getrusage peak RSS are process measurements, not decoded-heap attribution or secure erasure.",
                           "Preparation uses existing synchronous selection APIs outside measured metadata admission; those APIs are not certified main-thread safe.",
                           "Exact owned-cache/slot release is asserted; RSS is observed, not required to fall.",
                           "Cooperative cancellation/deadlines suppress publication, not in-progress syscall/SQLite lock-wait preemption.",
                           "No app wiring, schema change, production backup/retention, migration, model or external execution."]}
    with output.open("x") as handle:
        handle.write(json.dumps(evidence, indent=2) + "\n")
    print("Passed", len(workloads), "owned scheduler profiles:", output)


if __name__ == "__main__":
    main()
