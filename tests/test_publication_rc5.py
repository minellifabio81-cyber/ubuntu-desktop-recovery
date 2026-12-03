import os
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = Path(os.environ.get(
    "TOOLKIT_UNDER_TEST", ROOT / "ubuntu-desktop-recovery-v0.3.8-rc5.sh"
))


def run_case(tmp_path, body):
    # Source function definitions only. All paths and mutations stay in tmp_path.
    lines = SCRIPT.read_text().splitlines()
    functions = []
    active = False
    for line in lines:
        begins = re.match(r"^\w+\(\)\s*\{", line)
        if begins:
            active = True
        if active:
            functions.append(line)
            if line == "}" or (begins and line.endswith("}")):
                active = False
    fixture = r'''
cd "$1"
TARGET_HOME="$1/custom home"; TARGET_USER="$(id -un)"; TARGET_GROUP="$(id -gn)"
LOG_DIR="$1/log"; SESSION_DIR="$LOG_DIR/session"; SESSION_ID=test
BACKUP_ROOT="$1/backups"; PERSISTENT_BACKUP_ROOT="$BACKUP_ROOT"
BACKUP_DIR="$BACKUP_ROOT/session"
MANIFEST="$BACKUP_DIR/manifest.tsv"; BACKUP_META="$BACKUP_DIR/session.meta"
DRY_RUN=0; CHANGE_COUNT=0
declare -A BACKUP_MAP=()
mkdir -p "$TARGET_HOME" "$SESSION_DIR" "$BACKUP_DIR"
touch "$MANIFEST"
echo mode=real > "$BACKUP_META"
for f in info ok warn title log_change log_debug log_decision say err crit; do
  eval "$f() { :; }"
done
confirm() { return 0; }
mark_relogin() { touch relogin; }
runuser() {
  [[ "$1" == -u && "$2" == "$TARGET_USER" && "$3" == -g && "$4" == "$TARGET_GROUP" && "$5" == -- ]] || return 55
  touch user-operation
  shift 5
  "$@"
}
'''
    script = tmp_path / "case.sh"
    script.write_text("\n".join(functions) + "\n" + fixture + body)
    result = subprocess.run(
        ["bash", "-u", "-o", "pipefail", str(script), str(tmp_path)],
        capture_output=True, text=True, timeout=30
    )
    assert result.returncode == 0, result.stdout + result.stderr


def test_reports_written_as_user_and_private(tmp_path):
    run_case(tmp_path, r'''
echo diagnostic > "$SESSION_DIR/recovery.log"
# Privileged changes to a published path would be unacceptable.
chown() { return 73; }
export_report_bundle || exit 1
[[ -f user-operation ]] || exit 2
out="$TARGET_HOME/ubuntu-recovery-report-test.tar.gz"
[[ $(stat -c '%a' "$out") == 640 ]] && tar -xOzf "$out" ./logs/recovery.log | grep -Fx diagnostic
''')


def test_sealed_backup_for_custom_home(tmp_path):
    run_case(tmp_path, r'''
path="$TARGET_HOME/.dmrc"
printf 'original\n' > "$path"
backup_file "$path" || exit 1
printf 'modified\n' > "$path"
rollback_manifest_dir "$BACKUP_DIR" || exit 2
grep -Fx original "$path" && test -f relogin
''')


def test_home_restore_refuses_redirected_parent(tmp_path):
    run_case(tmp_path, r'''
mkdir -p "$TARGET_HOME/.cache/sessions" "$1/other/sessions"
path="$TARGET_HOME/.cache/sessions"
echo original > "$path/item"
backup_file "$path" || exit 1
mv "$TARGET_HOME/.cache" "$TARGET_HOME/cache-old"
ln -s "$1/other" "$TARGET_HOME/.cache"
echo protected > "$1/other/sessions/item"
! rollback_manifest_dir "$BACKUP_DIR" || exit 2
grep -Fx protected "$1/other/sessions/item"
''')


def test_user_rollback_verified_contents(tmp_path):
    run_case(tmp_path, r'''
path="$TARGET_HOME/.dmrc"
printf 'original\n' > "$path"; chmod 0600 "$path"
backup_file "$path" || exit 1
digest="$(backup_entry_digest "$BACKUP_DIR" "$path" "$BACKUP_DIR$path" present)" || exit 2
printf 'modified\n' > "$path"
restore_user_session_path "$path" "$BACKUP_DIR$path" present "$digest" || exit 3
[[ -f user-operation && $(stat -c %a "$path") == 600 ]] || exit 4
grep -Fx original "$path"
''')


def test_user_rollback_rejects_bad_copy(tmp_path):
    run_case(tmp_path, r'''
path="$TARGET_HOME/.dmrc"
printf 'original\n' > "$path"
backup_file "$path" || exit 1
digest="$(backup_entry_digest "$BACKUP_DIR" "$path" "$BACKUP_DIR$path" present)" || exit 2
printf 'invalid\n' > "$BACKUP_DIR$path"
printf 'current\n' > "$path"
! restore_user_session_path "$path" "$BACKUP_DIR$path" present "$digest" || exit 3
grep -Fx current "$path"
''')


def test_user_rollback_removes_path_recorded_as_absent(tmp_path):
    run_case(tmp_path, r'''
path="$TARGET_HOME/.dmrc"
backup_file "$path" || exit 1
printf 'modified\n' > "$path"
restore_user_session_path "$path" "$BACKUP_DIR$path" absent - || exit 2
[[ -f user-operation && ! -e "$path" ]]
''')
