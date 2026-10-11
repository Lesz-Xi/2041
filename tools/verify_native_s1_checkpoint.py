#!/usr/bin/env python3
"""Rehydrate S1/retained proof and preservation; never app, independent-review or release acceptance."""
from __future__ import annotations
import argparse
import ast
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess

ROOT=Path(__file__).resolve().parents[1]
PRIMARY=Path('/Users/lesz/Developer/Aurelian_v2')
PREFIX='docs/evidence/operator-engine-foundations/'
SOURCE='sources/ContextWorkflow/ContextNativeMutationCoordinator.swift'
TEST='ModernTests/ContextNativeMutationCoordinatorTests.swift'
DOC='docs/decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_S1_CHECKPOINT.md'
REPORT=PREFIX+'native-s1-verification.json'
COVERAGE=PREFIX+'native-s1-mc-coverage-delta.json'

def sha(path: Path) -> str: return hashlib.sha256(path.read_bytes()).hexdigest()
def git(root: Path,*args: str) -> bytes:
    return subprocess.check_output(['git','-C',str(root),*args],env={**os.environ,'GIT_OPTIONAL_LOCKS':'0'},timeout=45)
def state(root: Path,expected: dict) -> None:
    assert git(root,'rev-parse','HEAD').decode().strip()==expected['head']
    assert git(root,'branch','--show-current').decode().strip()==expected['branch']
    index=Path(git(root,'rev-parse','--path-format=absolute','--git-path','index').decode().strip())
    assert sha(index)==expected['index_sha256']
    assert git(root,'status','--porcelain=v1','-z').hex()==expected['status']
    for path,digest in expected['dirty_tracked_sha256'].items():
        assert (sha(root/path) if (root/path).exists() else None)==digest,(root,path)

def main() -> None:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--evidence-root',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    args=parser.parse_args(); evidence=args.evidence_root.resolve(); output=args.output.resolve()
    assert ROOT.resolve()==evidence/'checkout'
    if output.exists(): parser.error('Output must be new; preserve earlier attempts')
    artifacts={}
    def retain(path: Path) -> None: artifacts[str(path.relative_to(evidence))]=sha(path)
    def load(name: str,source_root: Path=ROOT) -> dict:
        path=evidence/name;data=json.loads(path.read_text());retain(path)
        for key in ['source_sha256','sources_sha256']:
            for source,digest in data.get(key,{}).items(): assert sha(source_root/source)==digest,(name,source)
        for log,digest in data.get('logs_sha256',{}).items():
            assert sha(path.parent/log)==digest,(name,log);retain(path.parent/log)
        # Keep generated runners/baseline probes inspectable alongside their command and logs.
        for support in path.parent.glob('*.swift'): retain(support)
        return data
    baseline=json.loads((evidence/'baseline.json').read_text());retain(evidence/'baseline.json')
    assert git(ROOT,'rev-parse','HEAD').decode().strip()==baseline['base']
    assert git(ROOT,'branch','--show-current').decode().strip()==baseline['branch']
    state(PRIMARY,json.loads((evidence/'primary-before.json').read_text()));retain(evidence/'primary-before.json')
    prior=Path(baseline['prior_worktree']);state(prior,baseline['prior_state'])
    historical={}
    changed={TEST,PREFIX+'README.md','docs/plans/AURELIAN_OPERATOR_ENGINE_TODO.md','docs/plans/AURELIAN_OPERATOR_ENGINE_INTEGRATION_PLAN.md'}
    for path,digest in baseline['inherited_sha256'].items():
        assert sha(prior/path)==digest,('Prior source changed',path)
        assert hashlib.sha256(git(ROOT,'show',baseline['tree']+':'+path)).hexdigest()==digest
        if path not in changed:
            assert sha(ROOT/path)==digest,('Historical/source path changed',path);historical[path]=digest
    for path in [PREFIX+'backup-recovery-authority-acceptance.json',PREFIX+'recovery-authority-acceptance-coverage.json']:
        assert (ROOT/path).read_bytes()==git(ROOT,'show',baseline['base']+':'+path);historical[path]=sha(ROOT/path)
    assert sha(ROOT/SOURCE)==baseline['inherited_sha256'][SOURCE]
    native=load('s1-full-native/result.json')
    assert native['baseline_compile_exit']==native['compile_exit']==native['run_exit']==0
    assert native['executions']==49 and native['failures']==native['skipped']==0
    completed=[tuple(value) for value in native['fixture_completions']]
    assert len(completed)==len(set(completed))==94
    names=set(re.findall(r'^    func (test\w+)\(', (ROOT/TEST).read_text(),re.M)); assert len(names)==49
    pure={'testFrozenAPIRequiresNativeCoordinator','testMainThreadDenied'}
    assert {(test.split()[-1].rstrip(']'),candidate) for test,candidate in completed}=={(name,candidate) for name in names-pure for candidate in ['bundle','sqlite']}
    repeated=load('s1-repeat/result.json')
    assert repeated['repetitions']==len(repeated['runs'])==10
    assert repeated['executions']==490 and repeated['fixture_completions']==940
    assert repeated['compile_manifest_sha256']==sha(evidence/'s1-full-native/result.json')
    assert repeated['binary_sha256']==sha(evidence/'s1-full-native/tests')
    assert repeated['harness_sha256']==sha(evidence/'run_s1_repeat.py');retain(evidence/'run_s1_repeat.py')
    for row in repeated['runs']:
        assert row['executions']==49 and row['fixture_completions']==94 and row['failures']==row['skipped']==0
        stdout=(evidence/'s1-repeat'/f'{row["index"]:02d}-stdout.log').read_text()
        assert 'EXECUTIONS=49 FAILURES=0 SKIPPED=0' in stdout
        markers=re.findall(r'^MUTATION_FIXTURE_COMPLETE\|([^|\r\n]+)\|(bundle|sqlite)$',stdout,re.M)
        assert set(markers)==set(completed) and len(markers)==94
        for candidate in ['bundle','sqlite']:
            for phase in ['afterIntent','afterReservation','beforeDeletion','afterDeletion']:
                assert stdout.count(f'S1_BOUNDARY|{candidate}|{phase}|denied=true|deleted={str(phase=="afterDeletion").lower()}')==1
            for marker in ['S1_EFFECT_COMPLETED','S1_AUTHORITY_REFUSAL_NO_EFFECT','S1_LOST_ACK_DENIAL_NO_EFFECT']:
                assert stdout.count(marker+'|'+candidate)==1
    s1=load('s1-control-first/result.json');assert s1['status']=='passed' and s1['canonical_source_unchanged']
    assert s1['compiled'] and s1['specific_before_effect_assertion_failures']==2 and s1['actual_effect_completed_on_both_candidates']
    assert sha(evidence/'s1-control-first/intact/result.json')==s1['intact_report_sha256']
    clone=evidence/'s1-control-first/S1-late-authority-publication/checkout'
    assert sha(clone/SOURCE)==s1['variant_source_sha256'];retain(clone/SOURCE)
    negative_name='s1-control-first/S1-late-authority-publication/evidence/result.json'
    assert sha(evidence/negative_name)==s1['negative_report_sha256']
    intact=load('s1-control-first/intact/result.json');negative=load(negative_name,clone)
    assert intact['executions']==negative['executions']==1 and intact['run_exit']==intact['failures']==0
    assert negative['compile_exit']==0 and negative['run_exit']==1 and negative['failures']==s1['negative_assertion_failures']>0
    assert intact['skipped']==negative['skipped']==0
    assert sorted(candidate for _,candidate in negative['fixture_completions'])==['bundle','sqlite']
    stderr=(evidence/negative_name).parent/'stderr.log';assert stderr.read_text().count('S1_DURABLE_DENIAL_BEFORE_EFFECT')==2
    for label,value in [('intact',True),('S1-late-authority-publication/evidence',False)]:
        stdout=(evidence/'s1-control-first'/label/'stdout.log').read_text()
        for candidate in ['bundle','sqlite']:
            assert f'S1_BOUNDARY|{candidate}|beforeDeletion|denied={str(value).lower()}|deleted=false' in stdout
            assert f'S1_EFFECT_COMPLETED|{candidate}' in stdout
            assert f'S1_BOUNDARY|{candidate}|afterDeletion|denied=true|deleted=true' in stdout
    groups={'S1'};variant_count=1
    for folder,count in [('s1-retained-mutation-controls',4),('s1-retained-publication-controls',4),('s1-retained-export-controls',5)]:
        data=load(folder+'/result.json');assert data['controls_completed']==len(data['records'])==count
        for record in data['records']:
            assert record['compiled'] and record['intended_assertion_failed']
            assert sorted(candidate for _,candidate in record['fixture_completions'])==['bundle','sqlite']
            control=evidence/folder/record['control']; variant=control/'checkout'
            assert sha(variant/SOURCE)==record['variant_source_sha256'];retain(variant/SOURCE)
            assert sha(control/'evidence/result.json')==record['evidence_sha256']
            nested=load(str((control/'evidence/result.json').relative_to(evidence)),variant)
            assert nested['compile_exit']==0 and nested['run_exit']==1 and nested['executions']==1 and nested['skipped']==0
            assert nested['intended_failed_test']==record['test'] and nested['failures']==record['failures']>0
            assert nested['fixture_completions']==record['fixture_completions']
            if record['control'].startswith('S'): groups.add(record['control'].split('-')[0])
        variant_count+=count
    assert groups=={'S1','S2','S3','S4','S5','S6'} and variant_count==14
    types=load('s1-type-guards/result.json');assert types['cases_completed']==len(types['records'])==5
    for record in types['records']:
        assert record['baseline_compiled'] and record['intended_type_refusal'] and record['compile_exit']!=0
        folder=evidence/'s1-type-guards'/record['case']
        assert sha(folder/'main.swift')==record['source_sha256'] and sha(folder/'compile.log')==record['log_sha256']
        diagnostic=(folder/'compile.log').read_text()
        assert record['source_type'] in diagnostic and record['target_type'] in diagnostic
        assert ('requires that' if record['target_type']=='Encodable' else 'cannot convert value of type') in diagnostic
        assert not re.search(r'SDK is not supported|failed to build module|cannot find.*in scope',diagnostic)
        retain(folder/'main.swift');retain(folder/'compile.log')
    assert not (evidence/'s1-type-guards/baseline/compile.log').read_text().strip()
    retain(evidence/'s1-type-guards/baseline/compile.log')
    death=load('s1-death-regression/result.json');assert death['process_death_cases_completed']==len(death['records'])==10 and not death['app_or_power_loss_claim']
    for record in death['records']:
        assert record['death_signal']=='SIGKILL' and record['reopen_and_replay_completed']
        log=evidence/'s1-death-regression'/f'{record["candidate"]}-{record["boundary"]}.log'
        assert sha(log)==record['log_sha256'];retain(log)
    for path in ['s1-death-regression/compile.log','s1-death-regression/manifest.json','s1-death-regression/probe-source.swift','s1-death-regression-driver.log','s1-death-regression-corrected-driver.log']:
        retain(evidence/path)
    assert 'required: --compile-manifest' in (evidence/'s1-death-regression-driver.log').read_text()
    authority=load('regressions/authority.json');retention=load('regressions/retention.json');scheduler=load('regressions/scheduling.json')
    assert len(authority['intact_runs'])==1 and authority['intact_runs'][0]['executions']==27
    assert authority['intact_runs'][0]['failures']==authority['intact_runs'][0]['skipped']==0
    assert sha(evidence/'regressions/authority-intact-0.log')==authority['intact_runs'][0]['log_sha256'];retain(evidence/'regressions/authority-intact-0.log')
    assert retention['status']=='passed' and retention['source_unchanged_during_run'] and len(retention['native_runs'])==1
    assert retention['native_runs'][0]['executions']==16 and retention['native_runs'][0]['failures']==0
    assert scheduler['status']=='passed' and len(scheduler['controls'])==6 and all(row['expected_result_observed'] for row in scheduler['controls'])
    assert scheduler['harness_sha256']==sha(ROOT/'tools/test_read_scheduling_controls.py')
    for path,counts in [('regressions/authored-identity.log',[('95','0'),('3','0')]),('regressions/backup.log',[('15','0')])]:
        assert re.findall(r'Executed (\d+) tests?, with (\d+) failures',(evidence/path).read_text())==counts;retain(evidence/path)
    node=evidence/'s1-source-node.log'
    for key,count in [('tests',24),('pass',24),('fail',0),('skipped',0),('cancelled',0)]:assert re.search(r'^# '+key+' '+str(count)+'$',node.read_text(),re.M)
    retain(node)
    coverage=json.loads((ROOT/COVERAGE).read_text())
    assert [row['id'] for row in coverage['cases']]==[f'MC{number:02d}' for number in range(1,29)]
    assert all(not row['complete_contract_acceptance'] and row['remaining_obligation'] for row in coverage['cases'])
    assert set(coverage['sensitivity_groups_demonstrated'])==groups and coverage['compiling_variants']==14
    assert not coverage['m11_m14_closed'] and not coverage['sensitivity_is_full_contract_acceptance']
    for row in coverage['cases']: assert set(row['tests'])<=names
    for path,digest in coverage['source_sha256'].items():assert sha(ROOT/path)==digest
    retain(evidence/'build_s1_coverage.py');ast.parse((evidence/'build_s1_coverage.py').read_text())
    docs=[DOC,PREFIX+'README.md','docs/plans/AURELIAN_OPERATOR_ENGINE_TODO.md','docs/plans/AURELIAN_OPERATOR_ENGINE_INTEGRATION_PLAN.md']
    for path in docs:
        for link in re.findall(r'\]\(([^)]+)\)',(ROOT/path).read_text()):
            target=link.split('#')[0]
            if not target or '://' in target:continue
            resolved=(ROOT/path).parent/target
            assert resolved.exists() or resolved.resolve()==(ROOT/REPORT).resolve(),(path,link)
    todo=(ROOT/'docs/plans/AURELIAN_OPERATOR_ENGINE_TODO.md').read_text()
    ids=re.findall(r'^(?:-|\|) \[[ x]\] ([A-Z]+\d+)(?: —| \|)',todo,re.M)
    assert len(ids)==len(set(ids))==195
    for letter,count in [('R',48),('T',18)]:assert sorted(value for value in ids if re.fullmatch(letter+r'\d+',value))==[f'{letter}{number:02d}' for number in range(1,count+1)]
    assert all(re.search(r'^- \[ \] M'+f'{number:02d}'+r' —',todo,re.M) for number in range(8,16))
    assert len(re.findall(r'^\| G-[A-Z]+ \| \[ \]',todo,re.M))==6
    for path in ['tools/test_native_s1_control.py','tools/verify_native_s1_checkpoint.py']:ast.parse((ROOT/path).read_text())
    git(ROOT,'diff','--check');git(ROOT,'diff','--cached','--check')
    subprocess.check_output(['plutil','-lint',str(ROOT/'iTerm2.xcodeproj/project.pbxproj')],timeout=45)
    source_hashes={**native['source_sha256'],**historical,**authority['sources_sha256'],**retention['source_sha256'],**scheduler['source_sha256']}
    for path in ['tools/test_authored_work.sh','tools/test_checkpoint_backup.sh','sources/Aurelian/iTermAurelianProjectsModel.m','ModernTests/iTermAurelianProjectIdentityTests.m','ModernTests/ContextCheckpointBackupTests.swift']:
        source_hashes[path]=sha(ROOT/path)
    for path in docs+[COVERAGE,'tools/test_native_s1_control.py','tools/verify_native_s1_checkpoint.py','tools/native_backup_lock_probe.py']:
        source_hashes[path]=sha(ROOT/path)
    report={'schema':'aurelian.native-s1.verification.v1','scope':__doc__,'status':'passed','evidence_root':str(evidence),
        'base':baseline['base'],'inherited_tree':baseline['tree'],'branch':baseline['branch'],
        'primary_and_prior_preserved':True,'canonical_native_implementation_unchanged':True,
        'historical_sources_reports_and_contract_preserved':True,'source_sha256':source_hashes,'artifacts_sha256':artifacts,
        'observed':{'native_tests':49,'repetitions':10,'executions':490,'failures':0,'skipped':0,'backend_completions':940,
                    'sensitivity_groups':sorted(groups),'compiling_variants':14,'type_refusals':5,'existing_sigkill_cases':10,
                    'authored':95,'identity':3,'backup':15,'retention':16,'authority':27,'node_source_tests':24,
                    'todo_ids':195,'release_gates_still_open':6,'mc_coverage_delta_rows':28},
        'complete_coordinator_acceptance':False,'independent_approval':False,'full_native_app_or_hosted_ci':False,
        'limits':['Scoped owned-fixture self-review, not phase/release acceptance, power loss or app recovery',
                  'No native API/implementation, production data, provider, app enablement, commit or push change',
                  'MC23 mutation lifecycle/abort and eligible backup/certification require separate reviewed selection',
                  'Incumbent retention/scheduler runners discard individual native raw logs; their summary/source hashes are retained, not fabricated raw-log proof',
                  'Local source/log hashes do not authenticate hostile privileged writers or guarantee durable archives']}
    output.write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps({'status':'passed','source_hashes':len(source_hashes),'rehydrated_artifacts':len(artifacts),'observed':report['observed'],'output':str(output)},indent=2))

if __name__=='__main__':main()
