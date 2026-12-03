import os,re,subprocess,shlex
from pathlib import Path
import pytest
CORE=Path(os.environ.get('TOOLKIT_UNDER_TEST',str(Path(__file__).resolve().parents[1]/'ubuntu-desktop-recovery-v0.3.8-rc6.sh')))
def extract():
 out=[];active=False
 for l in CORE.read_text().splitlines():
  if re.match(r'^\w+\(\)\s*\{',l): active=True
  if active:
   out.append(l)
   if l=='}' or (re.match(r'^\w+\(\)\s*\{',l) and l.rstrip().endswith('}')):active=False
 return '\n'.join(out)+'\n'
def run(tmp_path,body,replacements=()):
 s=extract()
 for a,b in replacements:s=s.replace(a,b)
 lib=tmp_path/'functions';lib.write_text(s)
 pre='''set -u -o pipefail
source "$1"
cd "$2" || exit 99
DRY_RUN=0;BASE_REPAIR_DONE=1;APT_REFRESH_DONE=1;APT_ALLOW_REMOVALS=0
CHANGE_COUNT=0;DEBUG_LOG=/dev/null;C_RED=;C_RESET=
declare -A BACKUP_MAP=()
BACKUP_DIR="$2/backup";BACKUP_ROOT="$2";MANIFEST="$BACKUP_DIR/manifest.tsv"
mkdir -p "$BACKUP_DIR";touch "$MANIFEST"
for f in say info warn err crit ok title log_debug log_change;do eval "$f() { echo \\"$f \\$*\\" >>messages; }";done
'''
 p=subprocess.run(['bash','-c',pre+body,'test',str(lib),str(tmp_path)],text=True,capture_output=True,timeout=10)
 assert p.returncode==0,p.stdout+p.stderr+'\n'+((tmp_path/'messages').read_text() if (tmp_path/'messages').exists() else '')

def test_audit_error_is_not_clean(tmp_path):
 run(tmp_path,'dpkg(){ return 2; };dpkg_audit_has_issues || exit 1')
@pytest.mark.parametrize('dry',[0,1])
def test_repair_refuses_unreadable_dpkg_before_mutating(tmp_path,dry):
 run(tmp_path,f'''DRY_RUN={dry};BASE_REPAIR_DONE=0
dpkg(){{ return 2; }};apt-get(){{ return 0; }}
run_cmd(){{ echo changed >>mutations;return 0; }}
package_space_guard(){{ return 0; }};remount_rw_if_needed(){{ return 0; }}
! repair_packages_base 1 || exit 1
[[ ! -e mutations && $BASE_REPAIR_DONE == 0 ]]''')

def test_force_repair_failure_invalidates_prior_success(tmp_path):
 run(tmp_path,'''dpkg(){ return 0; };apt-get(){ return 0; };package_space_guard(){ return 1; }
! repair_packages_base 1 || exit 1
[[ $BASE_REPAIR_DONE == 0 ]]''')

def test_final_audit_error_fails_repair(tmp_path):
 run(tmp_path,'''BASE_REPAIR_DONE=0
dpkg(){ if [[ -e mutations ]];then return 2;fi;echo 'pending configuration'; };apt-get(){ return 0; }
package_space_guard(){ return 0; };remount_rw_if_needed(){ return 0; }
run_cmd(){ echo changed >>mutations;return 0; }
! repair_packages_base 1 || exit 1
[[ -s mutations && $BASE_REPAIR_DONE == 0 ]]''')

def test_guarded_apt_invalidates_cached_repair_on_failure(tmp_path):
 run(tmp_path,'''run_cmd(){ return 100; }
! run_apt_guarded install fixture -y || exit 1
[[ $BASE_REPAIR_DONE == 0 ]]''')

@pytest.mark.parametrize('value',['radeon.modeset=01','myradeon.modeset=0','foo=radeon.modeset=0','radeon.modeset=0x1'])
def test_radeon_keeps_distinct_parameters(tmp_path,value):
 grub=tmp_path/'grub';grub.write_text('GRUB_CMDLINE_LINUX_DEFAULT="quiet '+value+' splash"\n')
 before=grub.read_text()
 run(tmp_path,'remove_radeon_modeset0 || exit 1', [('/etc/default/grub',str(grub))])
 assert grub.read_text()==before

@pytest.mark.parametrize('cmdline',['quiet radeon.modeset=0 splash','radeon.modeset=0 quiet','quiet radeon.modeset=0','radeon.modeset=0 radeon.modeset=0 quiet'])
def test_radeon_removes_only_complete_token(tmp_path,cmdline):
 grub=tmp_path/'grub';grub.write_text('GRUB_CMDLINE_LINUX_DEFAULT="'+cmdline+'"\n# radeon.modeset=0\n')
 run(tmp_path,'remove_radeon_modeset0 || exit 1',[('/etc/default/grub',str(grub))])
 p=subprocess.run(['bash','-c','source "$1"; printf "%s" "$GRUB_CMDLINE_LINUX_DEFAULT"','test',str(grub)],text=True,capture_output=True)
 assert p.returncode==0
 assert p.stdout.split()==[x for x in cmdline.split() if x!='radeon.modeset=0']
 assert '# radeon.modeset=0' in grub.read_text()

def test_backup_space_measurement_failure_returns_error(tmp_path):
 run(tmp_path,'''echo original >input
du(){ return 1; };df(){ printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\\nlab 100000 0 99999999 0%% /\\n'; }
if boot_backup_space_ok input;then exit 1;fi
echo reached >reached
[[ -e reached ]]''')

@pytest.mark.parametrize('rc,output,expected',[(0,'',False),(0,'incomplete',True),(2,'',True),(2,'cannot read database',True)])
def test_audit_exit_and_output_matrix(tmp_path,rc,output,expected):
 run(tmp_path,f'''dpkg(){{ printf '%s' {shlex.quote(output)};return {rc}; }}
{'dpkg_audit_has_issues' if expected else '! dpkg_audit_has_issues'} || exit 1''')

@pytest.mark.parametrize('rc,output',[(0,'incomplete'),(2,''),(2,'cannot read database')])
def test_package_diagnostics_report_failure(tmp_path,rc,output):
 run(tmp_path,f'''dpkg(){{ printf '%s' {shlex.quote(output)};return {rc}; }};apt-get(){{ return 0; }}
! packages_diagnostic_compact || exit 1
! grep -q 'ok dpkg --audit: nessuna anomalia' messages''')

@pytest.mark.parametrize('value',['radeon.modeset=01','myradeon.modeset=0','foo=radeon.modeset=0','radeon.modeset=0x1'])
def test_radeon_false_candidates_not_recommended(tmp_path,value):
 run(tmp_path,f'''forced_gpu_settings(){{ printf '%s\\n' {shlex.quote('/etc/default/grub:1:GRUB_CMDLINE_LINUX="quiet '+value+' splash"')}; }}
[[ -z $(repairable_radeon_settings) ]]''')

@pytest.mark.parametrize('dry',[0,1])
def test_dry_guard_keeps_cache_but_real_invalidates(tmp_path,dry):
 run(tmp_path,f'''DRY_RUN={dry};run_cmd(){{ return 0; }}
run_apt_guarded install fixture || exit 1
[[ $BASE_REPAIR_DONE == {1 if dry else 0} ]]''')

MENUS=['ubuntu_menu','pam_menu','display_manager_menu','gpu_menu','boot_fstab_menu','xfce_menu','session_menu','backup_rollback_menu','advanced_diagnostics','logs_menu','bootloader_menu','packages_menu']
@pytest.mark.parametrize('menu',MENUS)
@pytest.mark.parametrize('choice,expected',[('b',0),('m',0),('0',99)])
def test_submenu_navigation_does_not_run_mutators(tmp_path,menu,choice,expected):
 run(tmp_path,f'''REQUEST_MAIN=0;REQUEST_EXIT=0;TARGET_USER=labuser;TARGET_HOME="$2";SESSION_ID=test
LOG_FILE=/dev/null;CHANGES_LOG=/dev/null;SUMMARY_FILE=/dev/null;PERSISTENT_BACKUP_ROOT="$2";MANAGED_LIGHTDM="$2/lightdm"
for f in ui_say ui_title nav_footer current_dm lightdm_effective_value backup_session_label;do eval "$f() {{ :; }}";done
read_choice(){{ printf -v "$2" '%s' {choice}; }}
run_cmd(){{ echo mutation >>mutations;return 99; }}
run_interactive(){{ echo mutation >>mutations;return 99; }}
{menu};rc=$?
[[ $rc == {expected} && ! -e mutations ]] || exit 1
[[ $REQUEST_MAIN == {1 if choice=='m' else 0} && $REQUEST_EXIT == {1 if choice=='0' else 0} ]]''')

def analyzer_setup():
 return '''declare -A STATE=() STATE_REASON=();RECOMMEND_ACTIONS=()
DIAG_WARN_COUNT=0;DIAG_ERROR_COUNT=0;TARGET_USER=labuser
for f in ubuntu_core_missing desktop_flavor_hint active_pam_anomalies commented_pam_anomalies repairable_radeon_settings manual_gpu_settings external_fstab_without_nofail external_fstab_diagnostics lightdm_effective_value;do eval "$f() { :; }";done
for f in pkg_installed ubuntu_session_exists dm_is_healthy root_directory_health;do eval "$f() { return 0; }";done
for f in dm_sources_mismatch uuidd_namespace_issue logrotate_cloud_init_duplicate_issue;do eval "$f() { return 1; }";done
detect_recovery_mode(){ IN_RECOVERY=0; };ubuntu_dock_path(){ echo dock; };current_dm(){ echo lightdm; };dm_runtime_state(){ echo active; }
su(){ return 0; };passwd(){ echo 'labuser P'; };journalctl(){ :; }
systemctl(){ case "$1" in get-default) echo graphical.target;;is-failed) echo inactive;;esac;return 0; }
'''

@pytest.mark.parametrize('rc,output,status',[(0,'','OK'),(0,'incomplete','ERROR'),(2,'','ERROR'),(2,'database unreadable','ERROR')])
def test_dashboard_dpkg_state(tmp_path,rc,output,status):
 run(tmp_path,analyzer_setup()+f'''dpkg(){{ printf '%s' {shlex.quote(output)};return {rc}; }}
analyze_system 0
[[ ${{STATE[packages]}} == {status} ]] || exit 1
if [[ {rc} != 0 ]];then [[ " ${{RECOMMEND_ACTIONS[*]}} " != *' packages '* ]] || exit 2;fi
''')

def test_unknown_free_space_not_reported_sufficient(tmp_path):
 run(tmp_path,analyzer_setup()+'''dpkg(){ return 0; };df(){ return 1; }
analyze_system 0
[[ ${STATE[disk]} == WARN ]]''')

@pytest.mark.parametrize('line,should_disable',[
 ('options radeon si_support=10',False),
 ('options radeon cik_support=11',False),
 ('options radeon modeset=1 # si_support=1',False),
 ('# options radeon si_support=1',False),
 ('options radeon si_support=1 # active option',True),
 ('options radeon cik_support=1',True),
])
def test_radeon_module_options_require_exact_active_value(tmp_path,line,should_disable):
 conf=tmp_path/'modprobe';conf.mkdir();file=conf/'test.conf';file.write_text(line+'\n')
 body=f'''forced_gpu_settings(){{ printf '%s\\n' {shlex.quote(str(file)+':1:'+line)}; }}
found="$(repairable_radeon_settings)"
[[ {'-n' if should_disable else '-z'} "$found" ]] || exit 1
comment_radeon_options || exit 2
'''
 run(tmp_path,body,[('/etc/modprobe.d',str(conf)),('/etc/modprobe\\.d',re.escape(str(conf)))])
 assert file.read_text()==('# DISABLED-UBUNTU-RECOVERY ' if should_disable else '')+line+'\n'
