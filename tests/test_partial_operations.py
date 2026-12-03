import os
from pathlib import Path
import re
import subprocess

import pytest


ROOT = Path(__file__).resolve().parents[1]
SCRIPT = Path(os.environ.get(
    "TOOLKIT_UNDER_TEST", ROOT / "ubuntu-desktop-recovery-v0.3.8-rc6.sh"
))
FIXTURE = r'''
cd "$1"
DRY_RUN=0 DEBUG_MODE=0 TRANSIENT_STORAGE=0
SCRIPT_VERSION=test SESSION_ID=test START_EPOCH=0 TTY_DEVICE=
C_RED= C_RESET=
REBOOT_REQUIRED=0 RELOGIN_REQUIRED=0
CHANGE_COUNT=0 WARN_COUNT=0 ERROR_COUNT=0 CRITICAL_COUNT=0
DIAG_WARN_COUNT=0 DIAG_ERROR_COUNT=0 DIAG_CRITICAL_COUNT=0
OP_SUCCESS_COUNT=0 OP_CANCEL_COUNT=0 OP_FAILURE_COUNT=0 OP_PARTIAL_COUNT=0
OP_FAILURE_CHANGED_COUNT=0 OP_FAILURE_UNCERTAIN_COUNT=0 EXIT_PARTIAL_SIGNAL=0
LOG_FILE="$PWD/recovery.log" DEBUG_LOG="$PWD/debug.log"
CHANGES_LOG="$PWD/changes.log" SUMMARY_FILE="$PWD/summary.txt" BACKUP_DIR="$PWD/backup"
REQUEST_EXIT=0 REQUEST_MAIN=0
say() { printf '%s\n' "$*"; }
info() { say "$*"; }
err() { ERROR_COUNT=$((ERROR_COUNT+1)); say "$*"; }
warn() { WARN_COUNT=$((WARN_COUNT+1)); say "$*"; }
log_debug() { printf '%s\n' "$*" >>"$DEBUG_LOG"; }
ok() { say "$*"; }
title() { :; }
show_header() { :; }
ui_say() { :; }
pause_nav() { REQUEST_EXIT=1; return 99; }
confirm() { return 1; }
mutate() { printf 'applied\n' >> modified; CHANGE_COUNT=$((CHANGE_COUNT+1)); }
cancel_after_write() { mutate && action_cancel; }
fail_after_write() { mutate && return 17; }
fail() { return 23; }
choose_plan() { printf -v "$2" '%s' 2; }
record_return() { local result=0; track_action "$@" || result=$?; echo "action_rc=$result"; }
'''


def run_case(tmp_path, body):
    source = SCRIPT.read_text()
    functions = re.findall(r"^\w+\(\)\s*\{(?:[^\n]*\}$|.*?^\}$)", source,
                           re.MULTILINE | re.DOTALL)
    traps = "\n".join(line for line in source.splitlines() if line.startswith("trap "))
    case = tmp_path / "case.sh"
    case.write_text("\n".join(functions) + "\n" + FIXTURE + traps + "\n" + body + "\nexit 0\n")
    result = subprocess.run(
        ["bash", "-u", "-o", "pipefail", str(case), str(tmp_path)],
        capture_output=True, text=True, timeout=30
    )
    summary = tmp_path / "summary.txt"
    assert summary.exists(), result.stdout + result.stderr
    fields = dict(line.split(": ", 1) for line in summary.read_text().splitlines() if ": " in line)
    return result, fields


@pytest.mark.parametrize(("body", "state", "code", "counters", "writes"), [
    ('record_return "prova" action_cancel', "CANCELLED", 0, (0, 1, 0, 0, 0, 0), 0),
    ('record_return "prova" cancel_after_write', "PARTIAL", 1, (0, 0, 0, 1, 0, 0), 1),
    ('record_return "prova" fail_after_write', "FAILED", 1, (0, 0, 1, 0, 1, 0), 1),
    ('record_return "prova" fail', "FAILED", 1, (0, 0, 1, 0, 0, 0), 0),
    ('''record_return "prima" mutate
record_return "seconda" action_cancel''', "SUCCESS", 0, (1, 1, 0, 0, 0, 0), 1),
    ('''DRY_RUN=1
simulate() { run_cmd dpkg --configure -a && action_cancel; }
dpkg() { mutate; }
record_return "simulazione" simulate''', "CANCELLED", 0, (0, 1, 0, 0, 0, 0), 0),
    ('''dpkg() { printf 'applied\n' >>modified; return 125; }
record_return "mutatore" run_cmd dpkg --configure -a''', "FAILED", 1, (0, 0, 1, 0, 0, 1), 1),
    ('''fail_with_error() { mutate; err "errore precedente"; action_cancel; }
record_return "errore prima del rifiuto" fail_with_error''', "FAILED", 1, (0, 0, 1, 0, 1, 0), 1),
    ('''dpkg() { [[ -e retried ]] || return 100; printf 'applied\n' >>modified; }
retry_then_cancel() {
  if ! run_cmd dpkg --configure -a; then
    touch retried
    run_cmd dpkg --configure -a || return 23
  fi
  action_cancel
}
record_return "ripristino riuscito prima del rifiuto" retry_then_cancel''', "PARTIAL", 1, (0, 0, 0, 1, 0, 0), 1),
    ('''interrupted() { mutate; WAITING_FOR_INPUT=1; kill -INT "$BASHPID"; }
record_return "interrotto" interrupted''', "PARTIAL", 130, (0, 0, 0, 1, 0, 0), 1),
    ('''interrupted() { WAITING_FOR_INPUT=1; kill -INT "$BASHPID"; }
record_return "interrotto" interrupted''', "CANCELLED", 0, (0, 1, 0, 0, 0, 0), 0),
    ('''interrupted() { mutate; kill -TERM "$BASHPID"; }
record_return "interrotto" interrupted''', "PARTIAL", 143, (0, 0, 0, 1, 0, 0), 1),
    ('''interrupted() { kill -TERM "$BASHPID"; }
record_return "interrotto" interrupted''', "FAILED", 143, (0, 0, 1, 0, 0, 0), 0),
])
def test_action_and_session_outcomes(tmp_path, body, state, code, counters, writes):
    result, summary = run_case(tmp_path, body)
    assert result.returncode == code, result.stdout + result.stderr
    assert summary["Stato"] == f"{state} (exit={code})"
    assert f"Esito sessione: {state} (exit={code})" in result.stdout
    keys = ("SUCCESS", "CANCELLED", "FAILED", "PARTIAL",
            "FAILED con modifiche registrate", "FAILED con possibili modifiche da verificare")
    assert tuple(int(summary[key]) for key in keys) == counters
    touched = tmp_path / "modified"
    assert len(touched.read_text().splitlines()) == writes if writes else not touched.exists()
    if counters[4] or counters[5]:
        assert "Esecuzione incompleta:" in result.stdout
    if counters[1] and "kill " not in body:
        assert "action_rc=125" in result.stdout


@pytest.mark.parametrize(("dry_run", "status", "code", "changes"),
                         [(0, "PARTIAL", 1, 1), (1, "CANCELLED", 0, 0)])
def test_recommended_plan_through_main_menu(tmp_path, dry_run, status, code, changes):
    body = f"DRY_RUN={dry_run}\n" + r'''
analyze_system() { RECOMMEND_ACTIONS=(packages pam boot); }
confirm() { [[ "$1" == "Eseguire il piano consigliato?" ]]; }
repair_packages_base() { run_cmd dpkg --configure -a; }
dpkg() { printf 'applied\n' >>modified; }
repair_pam_login() { confirm "PAM?" "N" || { action_cancel; return $?; }; }
ensure_graphical_target() { touch unexpected; }
read_choice() { choose_plan "$@"; }
main_menu
'''
    result, summary = run_case(tmp_path, body)
    assert result.returncode == code, result.stdout + result.stderr
    assert summary["Stato"] == f"{status} (exit={code})"
    assert summary[status] == "1"
    assert summary["SUCCESS"] == "0"
    assert summary["Modifiche registrate"] == str(changes)
    assert f"{status}: Piano consigliato" in result.stdout
    assert "Piano consigliato completato." not in result.stdout
    assert f"status={status}" in (tmp_path / "debug.log").read_text()
    assert "stopped_at=pam exit=125" in (tmp_path / "debug.log").read_text()
    assert (tmp_path / "modified").exists() is bool(changes)
    assert not (tmp_path / "unexpected").exists()


@pytest.mark.parametrize(("audit", "mode", "status"), [
    ("", "real", "CANCELLED"),
    ("pending", "real", "PARTIAL"),
    ("pending", "failed-configure", "FAILED"),
    ("", "failed-simulation", "FAILED"),
])
def test_apt_refusal_and_foreign_exit_125(tmp_path, audit, mode, status):
    body = f"AUDIT='{audit}'\nMODE={mode}\n" + r'''
BASE_REPAIR_DONE=0 APT_ALLOW_REMOVALS=0
package_space_guard() { return 0; }
remount_rw_if_needed() { return 0; }
dpkg() {
  if [[ "$1" == --audit ]]; then printf '%s' "$AUDIT"; return 0; fi
  printf 'applied\n' >>modified
  [[ "$MODE" != failed-configure ]]
}
apt-get() {
  [[ "$1" == -s ]] || return 93
  if [[ "$MODE" == failed-simulation ]]; then return 125; fi
  echo 'Remv udr-lab [1.0]'
}
[[ "$MODE" != failed-simulation ]] || DRY_RUN=1
record_return "riparazione" repair_packages_base 1
'''
    result, summary = run_case(tmp_path, body)
    code = int(status != "CANCELLED")
    assert result.returncode == code, result.stdout + result.stderr
    assert summary[status] == "1"
    assert summary["Stato"] == f"{status} (exit={code})"
    assert (tmp_path / "modified").exists() is bool(audit)
