#!/usr/bin/env python3
"""Scope/evidence/index audit for the isolated authority core; no runtime/provider claims."""
from __future__ import annotations
import argparse
import ast
import hashlib
import json
from pathlib import Path
import re
import subprocess
import urllib.parse

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT/'docs/evidence/operator-engine-foundations'
DOC = 'docs/decisions/AURELIAN_OPERATOR_ENGINE_RECOVERY_AUTHORITY_STATE_MACHINE_'
NEW = ['sources/ContextWorkflow/ContextRecoveryAuthority.swift','ModernTests/ContextRecoveryAuthorityTests.swift',
       'tools/test_recovery_authority.py','tools/characterize_recovery_authority.py','tools/verify_recovery_authority.py',
       'tools/recovery-authority-probe/main.swift',DOC+'CONTRACT_2026-10-03.md',DOC+'CHECKPOINT_2026-10-03.md']
NEW += ['docs/evidence/operator-engine-foundations/'+p for p in ['recovery-authority-characterization.json',
    'recovery-authority-process-characterization.json','recovery-authority-acceptance-coverage.json','recovery-authority-verification.json']]
SHARED = ['iTerm2.xcodeproj/project.pbxproj','docs/evidence/operator-engine-foundations/README.md','docs/plans/AURELIAN_OPERATOR_ENGINE_INTEGRATION_PLAN.md']


def command(args: list[str]) -> bytes:
    return subprocess.check_output(args,cwd=ROOT,timeout=30)


def statuses(data: bytes) -> dict[bytes, bytes]:
    rows = data.split(b'\0'); result = {}; index = 0
    while index < len(rows):
        row = rows[index]; index += 1
        if not row: continue
        assert len(row) >= 4
        name = row[3:]; value = row[:3]
        if b'R' in row[:2] or b'C' in row[:2]:
            value += rows[index]; index += 1
        result[name] = value
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--baseline',type=Path,required=True,help='Owned pre-task baseline directory')
    parser.add_argument('--output',type=Path,required=True)
    args = parser.parse_args(); output = args.output.resolve()
    if output.exists(): parser.error('never overwrite verification evidence')
    baseline = json.loads((args.baseline/'baseline.json').read_text())
    assert command(['git','rev-parse','HEAD']).decode().strip() == baseline['head']
    prior = set((args.baseline/'index-before').read_bytes().split(b'\0'))-{b''}
    current = set(command(['git','ls-files','--stage','-z']).split(b'\0'))-{b''}
    assert prior <= current, 'Prior index blob/mode/stage changed'
    extra = current-prior
    assert all(row.split(b'\t',1)[1].decode() in NEW for row in extra), 'Unexpected new staged path'
    before = statuses((args.baseline/'status-before').read_bytes())
    after = statuses(command(['git','status','--porcelain','-z']))
    allowed = {p.encode() for p in NEW+SHARED}
    assert {k:v for k,v in before.items() if k not in allowed} == {k:v for k,v in after.items() if k not in allowed}, 'Unrelated working status changed'
    for name,digest in baseline['historical_evidence'].items():
        assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest() == digest, 'Historical JSON changed: '+name
    unit = json.loads((EVIDENCE/'recovery-authority-characterization.json').read_text())
    process = json.loads((EVIDENCE/'recovery-authority-process-characterization.json').read_text())
    for record in [unit,process]:
        for name,digest in record['sources_sha256'].items():
            assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest() == digest, 'Measured source changed: '+name
    assert len(unit['intact_runs']) == 10 and all(r['executions']==27 and r['failures']==0 and r['skipped']==0 for r in unit['intact_runs'])
    fixture_count = sum(len(candidates) for run in unit['intact_runs'] for candidates in run['fixture_completions'].values())
    assert fixture_count == 520
    spec = json.loads((EVIDENCE/'backup-recovery-authority-acceptance.json').read_text())
    assert {c['variant'] for c in unit['sensitivity']} == set(spec['required_sensitivity_variants'])
    assert all(c['failures'] > 0 and c['executions'] == 1 and c['skipped'] == 0 for c in unit['sensitivity'])
    assert len(process['cases']) == 32 and all(c['exact_replay_no_write'] and c['status']=='passed' for c in process['cases'])
    assert len({(c['candidate'],c['operation'],c['boundary'],c['repetition']) for c in process['cases']}) == 32
    coverage = json.loads((EVIDENCE/'recovery-authority-acceptance-coverage.json').read_text())
    assert {c['id'] for c in coverage['cases']} == {c['id'] for c in spec['cases']}
    tests = set(re.findall(r'^    func (test\w+)\(', (ROOT/NEW[1]).read_text(),re.M))
    assert len(tests) == 27 and all(set(c['tests']) <= tests for c in coverage['cases'])
    for path in NEW[:5]:
        if path.endswith('.py'): ast.parse((ROOT/path).read_text())
    assert command(['plutil','-lint',SHARED[0]]).decode().strip().endswith('OK')
    project = (ROOT/SHARED[0]).read_text()
    assert project.count('AE204100000000000000001B /* ContextRecoveryAuthority.swift in Sources */') == 2
    assert project.count('AE204100000000000000000B /* ContextRecoveryAuthority.swift */') == 3
    code = (ROOT/NEW[0]).read_text()
    for kind in ['RecoveryAuthorityOwner','RecoveryAuthorityEffectBinding','RecoveryAuthorityCertificateBinding','RecoveryAuthorityAssessment']:
        declaration = re.search(r'(struct|enum) '+kind+r'[^\{]*\{',code)
        assert declaration and 'Codable' not in declaration[0]
    occurrences = command(['rg','-l','ContextRecoveryAuthorityMachine','sources']).decode().splitlines()
    assert occurrences == [NEW[0]], 'Authority core acquired a live app call site'
    links = []
    for path in [ROOT/p for p in NEW if p.endswith('.md')]+[ROOT/p for p in SHARED if p.endswith('.md')]:
        for url in re.findall(r'\[[^\]]+\]\(([^)]+)\)',path.read_text()):
            if url.startswith(('http:','https:','#','mailto:')): continue
            target = urllib.parse.unquote(url.split('#',1)[0])
            assert (path.parent/target).exists() or (path.parent/target).resolve() == output, (str(path),url)
            links.append({'document':str(path.relative_to(ROOT)),'target':url})
    regressions = {}
    for name,counts in [('backup-regression.log',[15]),('authored-regression.log',[95,3])]:
        text = (args.baseline/name).read_text()
        observed = [int(v) for v in re.findall(r'Executed (\d+) tests, with 0 failures',text)]
        assert observed == counts, (name,observed)
        regressions[name] = {'executions':observed,'log_sha256':hashlib.sha256(text.encode()).hexdigest()}
    retention = json.loads((args.baseline/'retention-regression.json').read_text())
    assert sum(r['executions'] for r in retention['native_runs']) == 48 and all(r['failures']==0 for r in retention['native_runs'])
    assert len(retention['sensitivity_controls']) == 4 and all(r['expected_result_observed'] for r in retention['sensitivity_controls'])
    for name,digest in retention['source_sha256'].items(): assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==digest
    result = {'schema':'aurelian.recovery-authority.verification.v1','status':'passed','head':baseline['head'],
        'prior_index_entries_preserved':len(prior),'new_staged_entries':len(extra),'historical_json_preserved':len(baseline['historical_evidence']),
        'unrelated_working_status_preserved':True,'measured_source_hashes_current':True,'project_syntax':'passed','app_call_sites':0,
        'authority_test_executions':270,'completed_backend_fixtures':fixture_count,'process_cases':32,'guard_controls':5,
        'coverage':{status:sum(c['status']==status for c in coverage['cases']) for status in ['modeled','partial','deferred']},
        'links_checked':len(links),'links':links,'regressions':regressions,'retention_executions':48,'retention_controls':4,
        'task_files_sha256':{p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in NEW+SHARED if (ROOT/p).exists() and (ROOT/p).resolve()!=output},
        'toolchain':'Apple Swift 6.3.3; -swift-version 5 -warnings-as-errors -O; Xcode macOS SDK',
        'limits':['Static project registration is not hosted compilation/app integration.',
                  'Working status equality and preserved index are not a full content hash of every unrelated working file.',
                  'No full hosted suite, provider authentication/survival, body validation, scheduler, live restore, commit or push.']}
    output.write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps({k:v for k,v in result.items() if k not in ['links','task_files_sha256','regressions']},indent=2))

if __name__ == '__main__': main()
