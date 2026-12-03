import os,re,subprocess
from pathlib import Path
import pytest
CAND=Path(os.environ.get("TOOLKIT_UNDER_TEST",str(Path(__file__).resolve().parents[1]/"ubuntu-desktop-recovery-v0.3.8-rc6.sh")))
def extract(path):
 out=[]; collecting=False
 for line in path.read_text().splitlines():
  if re.match(r'^\w+\(\)\s*\{',line):
   collecting=True
  if collecting:
   out.append(line)
   if line=='}' or (re.match(r'^\w+\(\)\s*\{',line) and line.rstrip().endswith('}')): collecting=False
 return '\n'.join(out)+'\n'

def run(lib,body,tmp_path):
 pre='''set -u -o pipefail
source "$1"
for f in say info ok warn err crit log_debug log_change log_decision title action_ok; do eval "$f() { :; }"; done
DRY_RUN=0; CHANGE_COUNT=0; DEBUG_LOG=/dev/null; C_RED=; C_RESET=
declare -A BACKUP_MAP=()
BACKUP_DIR="$2/backup"; MANIFEST="$BACKUP_DIR/manifest.tsv"; mkdir -p "$BACKUP_DIR"; touch "$MANIFEST"
'''
 r=subprocess.run(['bash','-c',pre+body,'test',str(lib),str(tmp_path)],capture_output=True,text=True)
 assert r.returncode==0,r.stdout+r.stderr

@pytest.mark.parametrize('mode',['bios','uefi'])
@pytest.mark.parametrize('initial',['present','absent'])
@pytest.mark.parametrize('fault',['install','cfg','verify','capture','snapshot_create'])
def test_guided_repeat_failure_preserves_latest(tmp_path,mode,initial,fault):
 boot=tmp_path/'boot';boot.mkdir();grub=boot/'grub';efi=boot/'efi/EFI/ubuntu'
 if mode=='uefi' or initial=='present':
  grub.mkdir();(grub/'marker').write_text('original');(grub/'grub.cfg').write_text('original')
 if mode=='uefi' and initial=='present':
  efi.mkdir(parents=True);(efi/'grubx64.efi').write_text('original')
 lib=tmp_path/'lib';lib.write_text(extract(CAND).replace('/boot',str(boot)))
 body=f'''err() {{ echo "ERROR $*" >&2; }};warn() {{ echo "WARN $*" >&2; }}
boot_mode_detect() {{ echo {'UEFI' if mode=='uefi' else 'LEGACY-BIOS'}; }}
boot_arch_grub_target() {{ echo x86_64-efi; }};uname() {{ echo x86_64; }}
boot_root_source() {{ echo /dev/lab1; }};boot_boot_source() {{ echo /dev/lab1; }}
boot_parent_disks_for_source() {{ echo /dev/lab; }}
lsblk() {{ if [[ "$2" == TYPE ]];then echo disk;else echo fixture;fi; }}
boot_disk_pttype_of() {{ echo dos; }}
boot_esp_source() {{ echo /dev/lab15; }};boot_esp_is_rw_vfat() {{ return 0; }};boot_esp_has_gpt_type() {{ return 0; }}
boot_esp_selection_safe() {{ return 0; }}; boot_esp_space_ok() {{ return 0; }}; boot_esp_unique_partuuid() {{ echo 11223344-5566-7788-99aa-bbccddeeff00; }}
secure_boot_state() {{ echo disabled; }};boot_ubuntu_nvram_entry_present() {{ return 0; }}
boot_require_writable_directory() {{ return 0; }};boot_backup_space_ok() {{ return 0; }};boot_confirm_phrase() {{ return 0; }};mark_reboot() {{ :; }}
update-grub() {{ :; }};run_cmd() {{ "$@"; }}
COUNT=0;NEXT=latest;FAULT=
grub-install() {{ COUNT=$((COUNT+1));mkdir -p '{grub}' '{efi}';echo "$NEXT" > '{grub}/marker';echo "$NEXT" > '{efi}/grubx64.efi';[[ $FAULT != install ]]; }}
boot_regenerate_grub_cfg() {{ echo "$NEXT" > '{grub}/grub.cfg';[[ $FAULT != cfg ]]; }}
boot_grub_cfg_verify() {{ [[ $FAULT != verify ]]; }}
boot_{mode}_repair_guided || exit 10
NEXT=broken;FAULT={fault}
if [[ $FAULT == capture ]];then
 cp() {{ case "${{@: -1}}" in *'.bios-op.'*|*'.uefi-op.'*) return 9;;*) command cp "$@";;esac; }}
fi
if [[ $FAULT == snapshot_create ]];then
 mktemp() {{ case "$*" in *'.bios-op.'*|*'.uefi-op.'*) return 9;;*) command mktemp "$@";;esac; }}
fi
! boot_{mode}_repair_guided || exit 11
[[ $(cat '{grub}/marker') == latest && $(cat '{grub}/grub.cfg') == latest ]] || exit 12
'''
 if fault in ['capture','snapshot_create']:body+='[[ $COUNT == 1 ]] || exit 14\n'
 if mode=='uefi':body+=f"[[ $(cat '{efi}/grubx64.efi') == latest ]] || exit 13\n"
 hist_grub=mode=='uefi' or initial=='present'
 body+=f"[[ $(cat \"$BACKUP_DIR{grub}/marker\") == original ]]" if hist_grub else f"grep -Fq $'{grub}\\t' \"$MANIFEST\" && grep -q $'\\tabsent$' \"$MANIFEST\""
 run(lib,body,tmp_path)

@pytest.mark.parametrize('fault',['state','restore'])
def test_failed_restore_keeps_snapshot_for_manual_recovery(tmp_path,fault):
 lib=tmp_path/'lib';lib.write_text(extract(CAND))
 body='''stage="$2/operation";mkdir -p "$stage"
a="$2/first";b="$2/second";echo original-a > "$a";echo original-b > "$b"
boot_repair_snapshot_capture "$stage" "$a" "$b" || exit 1
echo changed-a > "$a";echo changed-b > "$b"
CRITICAL="$2/critical";crit() { echo "$*" >> "$CRITICAL"; }
'''
 body+=('echo invalid > "$stage/item1.proof"\n' if fault=='state' else 'restore_path_from_backup() { return 9; }\n')
 body+='''! boot_repair_snapshot_restore "$stage" "$a" "$b" || exit 2
[[ -d "$stage" && $(cat "$stage/item0") == original-a && $(cat "$stage/item1") == original-b && -s "$CRITICAL" ]]
'''
 run(lib,body,tmp_path)

@pytest.mark.parametrize('kind',['directory','file'])
def test_snapshot_rejects_top_level_symlink(tmp_path,kind):
 lib=tmp_path/'lib';lib.write_text(extract(CAND))
 run(lib,'''stage="$2/stage";mkdir "$stage"
real="$2/real";'''+('mkdir "$real";echo unchanged > "$real/item"' if kind=='directory' else 'echo unchanged > "$real"')+'''
ln -s "$real" "$2/link"
! boot_repair_snapshot_capture "$stage" "$2/link" || exit 1
[[ -L "$2/link" && ! -e "$stage/item0" && ! -e "$stage/item0.proof" ]]
''',tmp_path)
