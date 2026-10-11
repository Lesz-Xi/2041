#!/usr/bin/env python3
"""Actual compile refusal: native previews/diagnostics cannot become incumbent backup/restore or Codable inputs."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
from test_native_mutation import ROOT


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--compile-manifest', type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    if output.exists(): parser.error('Evidence directory must be new')
    output.mkdir(mode=0o700)
    manifest = json.loads(args.compile_manifest.read_text())
    for path, digest in manifest['source_sha256'].items():
        assert hashlib.sha256((ROOT/path).read_bytes()).hexdigest() == digest
    command = manifest['compile_command'][:-4]
    sources = [Path(value) for value in command if value.endswith('.swift')]
    assert sources and all(path.is_file() and path.is_relative_to(ROOT) for path in sources)
    source_hashes = {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest() for path in sources}
    cases = [
        ('diagnostic-publish', 'func refusal(_ value: NativeManagedBackupDiagnostic, _ repository: ContextCheckpointBackupRepository) throws { _ = try repository.publish(value) }',
         'NativeManagedBackupDiagnostic', 'ContextCheckpointBackupSnapshot'),
        ('preview-publish', 'func refusal(_ value: NativeManagedExportPreview, _ repository: ContextCheckpointBackupRepository) throws { _ = try repository.publish(value) }',
         'NativeManagedExportPreview', 'ContextCheckpointBackupSnapshot'),
        ('diagnostic-restore', 'func refusal(_ value: NativeManagedBackupDiagnostic, _ sources: ContextCheckpointBackupSources) throws { _ = try sources.assessRestore(value, registeredProjectIDs: []) }',
         'NativeManagedBackupDiagnostic', 'ContextCheckpointBackupSnapshot'),
        ('diagnostic-codable', 'func refusal(_ value: NativeManagedBackupDiagnostic) throws { _ = try JSONEncoder().encode(value) }',
         'NativeManagedBackupDiagnostic', 'Encodable'),
        ('preview-codable', 'func refusal(_ value: NativeManagedExportPreview) throws { _ = try JSONEncoder().encode(value) }',
         'NativeManagedExportPreview', 'Encodable'),
    ]
    baseline = output/'baseline'; baseline.mkdir()
    main = baseline/'main.swift'
    main.write_text('import Foundation\nfunc permitted(_ value: NativeManagedBackupDiagnostic, _ preview: NativeManagedExportPreview) { _ = value.inspection; _ = preview.bytes }\nprint("TYPE_GUARD_BASELINE")\n')
    baseline_command = command+[str(main), '-o', str(baseline/'probe')]
    run = subprocess.run(baseline_command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=180)
    (baseline/'compile.log').write_text(run.stdout)
    assert run.returncode == 0, run.stdout[-6000:]
    records = []
    for name, text, source_type, target_type in cases:
        folder = output/name; folder.mkdir()
        main = folder/'main.swift'; main.write_text('import Foundation\n'+text+'\nprint("NOT_AN_EXECUTED_GRANT")\n')
        negative_command = command+[str(main), '-o', str(folder/'probe')]
        run = subprocess.run(negative_command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=180)
        (folder/'compile.log').write_text(run.stdout)
        assert run.returncode != 0 and source_type in run.stdout and target_type in run.stdout, (name, run.stdout[-5000:])
        assert not re.search(r'SDK is not supported|failed to build module|cannot find.*in scope', run.stdout), (name, run.stdout)
        expected = "requires that" if target_type == 'Encodable' else 'cannot convert value of type'
        assert expected in run.stdout, (name, run.stdout)
        records.append({'case': name, 'baseline_compiled': True, 'intended_type_refusal': True,
                        'source_type': source_type, 'target_type': target_type, 'compile_exit': run.returncode,
                        'source_sha256': hashlib.sha256(main.read_bytes()).hexdigest(),
                        'log_sha256': hashlib.sha256(run.stdout.encode()).hexdigest(), 'compile_command': negative_command})
        print(name, 'intended type refusal', flush=True)
    for path, digest in source_hashes.items(): assert hashlib.sha256((ROOT/path).read_bytes()).hexdigest() == digest
    report = {'scope': __doc__, 'source_sha256': source_hashes, 'baseline_compile_command': baseline_command,
              'cases_completed': len(records), 'records': records,
              'limits': ['Compiler/type-surface evidence, not runtime production certification or provider authentication',
                         'No forged-root activation or unmanaged-root conversion']}
    (output/'result.json').write_text(json.dumps(report, indent=2)+'\n')
    print(json.dumps({'cases_completed': len(records), 'output': str(output)}, indent=2))


if __name__ == '__main__': main()
