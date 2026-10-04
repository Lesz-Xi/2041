#!/usr/bin/env python3
"""Owned, paired selected-read characterization; no production stores or application launch."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import tempfile
import characterize_authored_storage as owned
from characterize_qualified_observations import distribution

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
    "tools/selected-work-read-probe/main.swift",
]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--repetitions", type=int, default=2)
    parser.add_argument("--modes", nargs="+", choices=["baseline", "indexed"], default=["baseline", "indexed"])
    args = parser.parse_args()
    if args.repetitions not in [1, 2, 3] or len(set(args.modes)) != len(args.modes):
        parser.error("repetitions must be 1..3; modes must be distinct")
    output = args.output.resolve()
    if output.exists():
        parser.error("output must be new; preserve previous evidence")
    developer = Path(os.environ.get("DEVELOPER_DIR") or owned.execute(["xcode-select", "-p"]).strip())
    sdk = developer / "Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
    workloads: list[dict[str, object]] = []
    with tempfile.TemporaryDirectory(prefix="selected-read-characterization-") as directory:
        scratch = Path(directory)
        binary = scratch / "probe"
        build = [str(developer / "Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"),
                 "-swift-version", "5", "-warnings-as-errors", "-O", "-sdk", str(sdk)]
        build.extend(str(ROOT / p) for p in SOURCES)
        build.extend(["-o", str(binary)])
        owned.execute(build, timeout=120)
        for candidate in ["bundle", "sqlite"]:
            for count in [12, 48, 192]:
                for repetition in range(args.repetitions):
                    fixture = scratch / f"{candidate}-{count}-{repetition}"
                    fixture.mkdir(mode=0o700)
                    (fixture / ".selected-work-read-fixture").write_text("owned selected read fixture v1\n")
                    owned.execute([str(binary), "seed", candidate, str(fixture), str(count)], timeout=120)
                    for mode in args.modes:
                        metrics = json.loads(owned.execute([str(binary), "profile", candidate, str(fixture), mode], timeout=240))
                        assert metrics["integrity"] and metrics["works"] == count
                        warm = distribution(metrics.pop("warmPairMilliseconds"))
                        pages = distribution(metrics.pop("boundedPagePairMilliseconds"))
                        if mode == "indexed":
                            for stage in ["warmStages", "inventoryStages", "boundedPageStages"]:
                                for stats in metrics[stage].values():
                                    assert stats["failures"] == 0
                                    assert stats["calls"].get("decoding", 0) == 0 and stats["calls"].get("validation", 0) == 0
                                    assert stats["cacheHits"] == stats["reads"]
                        workloads.append({"candidate": candidate, "mode": mode, "repetition": repetition,
                                          **metrics, "warm_pair_distribution": warm, "bounded_page_pair_distribution": pages,
                                          "experimental_warm_budget_met": warm["p95_ms"] <= 10 and pages["p95_ms"] <= 10 if count == 192 and mode == "indexed" else None})
                        print(candidate, count, repetition, mode, "warm p95 ms", round(warm["p95_ms"], 3), flush=True)
    evidence = {
        "schema": "aurelian.selected-work-read.characterization.v1", "status": "passed",
        "compiler_optimization": "-O", "sdk": str(sdk), "machine": platform.machine(),
        "os": platform.platform(), "hardware": owned.execute(["sysctl", "-n", "hw.model"]).strip(),
        "workloads": workloads, "projects": 3, "revisions_per_work": 4,
        "warm_pairs": 16, "bounded_page_pairs": 16, "modes_order": args.modes,
        "budget_contract_sha256": hashlib.sha256((ROOT / "docs/evidence/operator-engine-foundations/selected-read-contract.json").read_bytes()).hexdigest(),
        "source_sha256": {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in SOURCES},
        "harness_sha256": {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in [
            "tools/characterize_selected_reads.py", "tools/characterize_authored_storage.py",
            "tools/characterize_qualified_observations.py"]},
        "limits": [
            "Read-only, seeded synthetic workloads shaped like prior 12/48/192-work fixtures, not write-throughput or live admission measurement.",
            "Modes use identical persisted fixtures; each profile opens independent instances. OS page caches are uncontrolled and modes run in recorded order.",
            "Cold pair includes constructors and validation; stage totals cover instrumented work/admission lookups, not constructors or result equality assertions.",
            "Warm pair is work plus admitted alias lookup; bounded page pair retrieves two exact pages of two revisions each; inventory includes every work/alias pair. None is application startup or UI responsiveness.",
            "Experimental 10ms warm budgets are frozen in the contract, not enforced production latency or queue/cancellation guarantees.",
            "Indexed warm runs must perform zero decoding/validation, but still re-read/hash full persisted bytes and retain the native namespace snapshot lock.",
            "No live migration, schema change, UI wiring, full ModernTests, production backup, power-loss or C12 proof.",
        ],
    }
    # Exclusive creation also prevents a concurrent publisher overwriting evidence.
    with output.open("x") as handle:
        handle.write(json.dumps(evidence, indent=2) + "\n")
    print("Passed", len(workloads), "read profiles:", output)


if __name__ == "__main__":
    main()
