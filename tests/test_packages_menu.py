import os,re,subprocess
from pathlib import Path
import pytest
CORE=Path(os.environ.get('TOOLKIT_UNDER_TEST',str(Path(__file__).resolve().parents[1]/'ubuntu-desktop-recovery-v0.3.8-rc5.sh')))
def extract():
 out=[];active=False
 for line in CORE.read_text().splitlines():
  if re.match(r'^\w+\(\)\s*\{',line):active=True
  if active:
   out.append(line)
   if line=='}' or (re.match(r'^\w+\(\)\s*\{',line) and line.rstrip().endswith('}')):active=False
 return '\n'.join(out)+'\n'
def run(tmp_path,setup,body):
 lib=tmp_path/'functions';lib.write_text(extract())
 pre='''set -u -o pipefail
source "$1"
cd "$2" || exit 1
for f in say info warn err title log_debug; do eval "$f() { :; }"; done
ok(){ echo OK >>calls; }
DRY_RUN=0;APT_REFRESH_DONE=0;BASE_REPAIR_DONE=1;APT_ALLOW_REMOVALS=1
UPGRADED=0;UPDATE_RC=0;UPGRADE_RC=0;DECLINE=0;SPACE_RC=0;MOUNT_RC=0
AUDIT_BAD=0;AUDIT_RC=0;DEPS_BAD=0;DEPS_RC=0;PLAN_BAD=0;PLAN_RC=0;EMPTY=0;POST_BAD=0
: >calls
confirm(){ echo confirm >>calls; (( ! DECLINE )); }
package_space_guard(){ echo space >>calls; return "$SPACE_RC"; }
remount_rw_if_needed(){ echo remount >>calls; return "$MOUNT_RC"; }
mark_reboot(){ echo reboot >>calls; }
run_cmd(){ echo "run $*" >>calls; (( DRY_RUN )) && return 0; return "$UPDATE_RC"; }
run_interactive(){ echo "interactive $*" >>calls;UPGRADED=1;return "$UPGRADE_RC"; }
dpkg(){ (( AUDIT_BAD || (UPGRADED && POST_BAD) )) && echo broken;return "$AUDIT_RC"; }
apt-get(){
 echo "apt $*" >>calls
 if [[ " $* " == *' -f '* ]];then (( DEPS_BAD )) && echo 'Inst fix [1] (2 local)';return "$DEPS_RC";fi
 (( PLAN_BAD )) && echo 'Remv desktop [1]'
 (( EMPTY )) || echo 'Inst fixture [1] (2 local)'
 return "$PLAN_RC"
}
'''
 r=subprocess.run(['bash','-c',pre+setup+'\n'+body,'test',str(lib),str(tmp_path)],text=True,capture_output=True)
 assert r.returncode==0,r.stdout+r.stderr
@pytest.mark.parametrize('setup',['DRY_RUN=1',''])
def test_preview_never_mutates(tmp_path,setup):
 run(tmp_path,setup,'packages_upgrade_conservative 1 || exit 1; ! grep -Eq "^(interactive|remount|space|confirm)" calls')
def test_upgrade_forbids_removals_even_if_global_allows(tmp_path):
 run(tmp_path,'','packages_upgrade_conservative || exit 1; grep -qx "interactive apt-get --no-remove upgrade -y" calls; test "$BASE_REPAIR_DONE" = 0')
@pytest.mark.parametrize('setup',['PLAN_BAD=1','PLAN_RC=100','AUDIT_BAD=1','AUDIT_RC=17','DEPS_BAD=1','DEPS_RC=100','SPACE_RC=1','MOUNT_RC=1'])
def test_unsafe_or_unhealthy_does_not_upgrade(tmp_path,setup):
 run(tmp_path,setup,'packages_upgrade_conservative; rc=$?; test "$rc" != 0 && ! grep -q "^interactive" calls')
def test_decline_preserves_state(tmp_path):
 run(tmp_path,'DECLINE=1','packages_upgrade_conservative; [[ $? == 125 ]] || exit 1; ! grep -Eq "^(interactive|space|remount)" calls; test "$BASE_REPAIR_DONE" = 1')
@pytest.mark.parametrize('setup',['EMPTY=1','DRY_RUN=1'])
def test_empty_or_dry_no_actual_upgrade(tmp_path,setup):
 run(tmp_path,setup,'packages_upgrade_conservative || exit 1; ! grep -q "^interactive" calls')
@pytest.mark.parametrize('setup',['UPGRADE_RC=42','POST_BAD=1'])
def test_failure_not_reported_success(tmp_path,setup):
 run(tmp_path,setup,'packages_upgrade_conservative; rc=$?; test "$rc" != 0; ! grep -qx OK calls')
def test_strict_refresh_failed_blocks_workflow_and_invalidates_cache(tmp_path):
 run(tmp_path,'UPDATE_RC=100;APT_REFRESH_DONE=1','packages_update_and_upgrade; rc=$?; test "$rc" != 0; test "$APT_REFRESH_DONE" = 0; grep -qx "run apt-get -o APT::Update::Error-Mode=any update" calls; ! grep -q "^apt " calls')
def test_dry_refresh_does_not_claim_fresh_indices(tmp_path):
 run(tmp_path,'DRY_RUN=1','packages_refresh_indices || exit 1; test "$APT_REFRESH_DONE" = 0; ! grep -q "^remount" calls')
def test_successful_refresh_marks_cache(tmp_path):
 run(tmp_path,'','packages_refresh_indices || exit 1; test "$APT_REFRESH_DONE" = 1')
