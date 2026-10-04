#!/usr/bin/env python3
"""Kill only owned fixture writers; never open production stores or launch the app."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import selectors
import signal
import statistics
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
SOURCES = [
    "sources/ContextWorkflow/ContextWorkIDs.swift",
    "sources/ContextWorkflow/ContextAuthoredWork.swift",
    "sources/ContextWorkflow/ContextCheckpointReadMetrics.swift",
    "sources/ContextWorkflow/ContextValidatedCheckpointRead.swift",
    "sources/ContextWorkflow/ContextAuthoredWorkStore.swift",
    "sources/ContextWorkflow/ContextAuthoredWindowSelection.swift",
    "sources/ContextWorkflow/ContextSelectedWorkReadScheduler.swift",
    "sources/ContextWorkflow/ContextAuthoredWorkHost.swift",
    "tools/authored-storage-probe/main.swift",
]
MARKER = "owned isolated authored storage characterization v1\n"


def execute(command: list[str], timeout: float = 30) -> str:
    process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                               text=True, start_new_session=True, cwd=ROOT)
    try:
        stdout, stderr = process.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        process.communicate()
        raise RuntimeError("Owned characterization process exceeded its timeout") from None
    if process.returncode != 0:
        raise RuntimeError(f"Characterization process exited {process.returncode}: {stderr[-2000:]}")
    return stdout


def stop_and_kill(command: list[str]) -> int:
    process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                               text=True, start_new_session=True, cwd=ROOT)
    try:
        if process.stdout is None:
            raise RuntimeError("No fixture readiness pipe")
        with selectors.DefaultSelector() as selector:
            selector.register(process.stdout, selectors.EVENT_READ)
            if not selector.select(timeout=10):
                raise RuntimeError("Writer did not reach the requested publication boundary")
            if process.stdout.readline().strip() != "READY":
                raise RuntimeError("Writer exited before its publication boundary")
        # Signal only the Popen-owned PID, which has announced the exact fixture boundary.
        os.kill(process.pid, signal.SIGKILL)
        process.communicate(timeout=10)
        if process.returncode != -signal.SIGKILL:
            raise RuntimeError("Expected a killed writer, not an ordinary exit")
        return process.returncode
    finally:
        if process.poll() is None:
            os.killpg(process.pid, signal.SIGKILL)
            process.communicate(timeout=10)


def inspect(binary: Path, candidate: str, fixture: Path) -> dict[str, object]:
    return json.loads(execute([str(binary), "inspect", candidate, str(fixture)]))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--repetitions", type=int, default=3)
    args = parser.parse_args()
    if not 1 <= args.repetitions <= 20:
        parser.error("repetitions must be 1..20")
    output = args.output.resolve()
    if output.exists():
        parser.error("output must be a new file; existing evidence is not overwritten")
    developer = Path(os.environ.get("DEVELOPER_DIR", execute(["xcode-select", "-p"]).strip()))
    sdk = developer / "Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
    if not sdk.is_dir():
        raise RuntimeError("Full Xcode macOS SDK required")
    results: list[dict[str, object]] = []
    with tempfile.TemporaryDirectory(prefix="authored-storage-characterization-") as directory:
        owned = Path(directory)
        binary = owned / "storage-probe"
        build = [str(developer / "Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"),
                 "-swift-version", "5", "-warnings-as-errors", "-sdk", str(sdk)]
        build.extend(str(ROOT / source) for source in SOURCES)
        build.extend(["-o", str(binary)])
        execute(build, timeout=90)
        for candidate in ("bundle", "sqlite"):
            for phase in ("beforeCommit", "afterCommit"):
                for repetition in range(args.repetitions):
                    fixture = owned / f"{candidate}-{phase}-{repetition}"
                    fixture.mkdir(mode=0o700)
                    (fixture / ".authored-storage-test-fixture").write_text(MARKER)
                    execute([str(binary), "bootstrap", candidate, str(fixture)])
                    before = inspect(binary, candidate, fixture)
                    if before["version"] != 1 or before["receiptPresent"]:
                        raise RuntimeError("Invalid initial fixture")
                    killed = stop_and_kill([str(binary), "write", candidate, str(fixture), phase])
                    recovered = inspect(binary, candidate, fixture)
                    expected_version = 1 if phase == "beforeCommit" else 2
                    expected_present = phase == "afterCommit"
                    if (recovered["version"] != expected_version
                            or recovered["archived"] != expected_present
                            or recovered["receiptPresent"] != expected_present
                            or recovered["receiptMatchesState"] != expected_present
                            or recovered["preparedFiles"] != 0):
                        raise RuntimeError(f"Recovery violated publication invariants: {candidate}/{phase}")
                    # Reconcile then replay the same request; do not mint a replacement request.
                    execute([str(binary), "replay", candidate, str(fixture)])
                    replayed = inspect(binary, candidate, fixture)
                    execute([str(binary), "replay", candidate, str(fixture)])
                    repeated = inspect(binary, candidate, fixture)
                    if replayed["version"] != 2 or replayed != repeated:
                        raise RuntimeError("Exact request replay duplicated or changed an authored effect")
                    timings = []
                    for _ in range(5):
                        start = time.perf_counter()
                        inspect(binary, candidate, fixture)
                        timings.append((time.perf_counter() - start) * 1000)
                    results.append({"candidate": candidate, "boundary": phase,
                                    "repetition": repetition, "writer_exit": killed,
                                    "recovered": recovered, "replayed": repeated,
                                    "cold_process_inspection_ms_median": statistics.median(timings)})
        # Temporary fixtures and binaries are removed, including leftover prepared files.
    evidence = {
        "schema": "aurelian.authored-storage.process-characterization.v1",
        "status": "passed", "sdk": str(sdk), "repetitions": args.repetitions,
        "source_sha256": {source: hashlib.sha256((ROOT / source).read_bytes()).hexdigest()
                          for source in SOURCES},
        "cases": results,
        "limits": ["SIGKILL/restart, not power-loss durability",
                   "Cold timing includes process startup; not a UI latency or workload budget",
                   "Owned bundle prepared-file orphans removed under writer lock on recovery",
                   "No app launch, production data, migration, external model or human trial"],
    }
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(evidence, indent=2) + "\n")
    print(f"Passed {len(results)} owned process-death/recovery cases; evidence: {output}")


if __name__ == "__main__":
    main()
