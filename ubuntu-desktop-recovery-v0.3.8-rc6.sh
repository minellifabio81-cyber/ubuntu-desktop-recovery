#!/usr/bin/env bash
# Ubuntu Desktop Recovery Toolkit v0.3.8-rc5
# Diagnosi e ripristino intelligente di Ubuntu/GNOME + Ubuntu Dock,
# PAM/login, display manager, GPU/black screen, fstab, fallback XFCE e bootloader/GRUB/initramfs.
#
# Progettato per essere utilizzabile sia dal desktop sia dalla root shell di recovery.
# NON esegue mai apt autoremove.
# v0.3.8-rc5: esportazione nella home con privilegi utente e rollback coerente per home personalizzate.
# v0.3.8-rc4: esiti distinti, input limitati, PARTUUID univoci e backup verificati con SHA-256.
# v0.3.8-rc3: selezione decimale, identità ESP nel rollback e verifiche di rilascio.
# v0.3.8-rc2: protezioni GRUB/EFI, APT rigoroso, exit status, integrita backup, spazio.
# v0.3.7-rc2: verifica errori dpkg, invalidazione cache riparazione, token Radeon esatti e spazio non verificabile.
# v0.3.7-rc1: menu 14 per indici, aggiornamento conservativo e riparazione pacchetti.
# v0.3.6: snapshot operativi anche per le riparazioni GRUB guidate BIOS/UEFI; storico separato.
# v0.3.5: snapshot per operazione: un errore conserva lo stato valido più recente senza sovrascrivere il backup storico.
# v0.3.5: rigenerazioni da GPU/menu 6 e rollback moduli protette da snapshot/verifica/ripristino initramfs.
# v0.3.5: selezione Debconf allineata al DM corrente prima del cambio interattivo; nessuna scrittura in DRY-RUN.
# v0.3.5: analisi componenti coerente: metapacchetto e centro di controllo opzionali.
# v0.2.1: fix falsi positivi GPU su file .disabled/.backup.
# v0.2.3: correzione lightdm --show-config: su alcune versioni l'output effettivo arriva su stderr; parser e diagnostica ora acquisiscono stdout+stderr.


set -u
set -o pipefail


SCRIPT_VERSION="0.3.8-rc6"
# v0.2.4: input post-operazione validato; B/INVIO=indietro, M=menu principale, 0=uscita.
# v0.2.5: hotfix rollback con set -u: inizializzazione sicura di dir/manifest.
# v0.2.6: rollback sicuro su manifest vuoto/dry-run e messaggi snapshot/rollback coerenti.
# v0.2.7: revisione consolidata: log filtrati, idempotenza, offline, rollback etichettato, summary live e log viewer sicuro.
# v0.2.8: TTY diretto, fstab con presenza UUID, fallback XFCE non aggressivo e filtri journal rifiniti.
# v0.2.9: log viewer sanitizzato da sequenze terminale; clear fuori dal recovery.log; test anti-auto-contaminazione.
# v0.2.10: UI menu sincrona su TTY (allineamento stabile) e debug sintetico senza xtrace grezzo.
# v0.2.11: revisione real-mode/portabilità: riparazioni idempotenti, backup atomici,
# rollback validato, fstab prudente, GPU hardware-aware, boot log classificato,
# recovery con root ro, APT on-demand e controlli preflight.
# v0.2.12: correzioni regressioni/portabilità: versione script isolata da os-release,
# DM/greeter multi-PC più prudente, APT/rollback/manifest più difensivi, fstab timeout non duplicato,
# GPU multi-controller prudente, errori boot recuperati e GNOME search-provider classificati.
# v0.2.13: revisione regressioni/real-mode: rollback symlink-safe e trigger update-grub corretto,
# storico backup distingue manifest vuoti/DRY-RUN, summary separa warning operativi/diagnostici,
# pluralizzazione fstab, flavor Ubuntu alternativi non trasformati in GNOME per errore,
# fallback XFCE compatibile con sessione xfce-wayland e pulizia Radeon solo su righe attive.
# v0.2.14: hardening REAL-mode: retry corretto della riparazione dpkg/apt dopo fallimenti,
# run_interactive robusto senza controlling TTY, guardia spazio disco per APT, home utente validata,
# APT --no-remove quando la simulazione non autorizza rimozioni e tar reso opzionale.
# v0.2.15: hardening portabilità: gate Ubuntu esatto prima di remount/log persistenti,
# fstab auto-fix limitato a sorgenti block-device locali (mai NFS/CIFS/bind/pseudo),
# PAM no_magic_root ristretto a pam_faillock e permessi root delle directory log/backup irrigiditi.
# v0.2.16: hardening finale REAL-mode: rollback two-phase con ripristino del target su errore,
# scritture atomiche fail-closed sulla preservazione mode/UID/GID, inventario multi-GPU AMD completo,
# storage DRY-RUN temporaneo privato via mktemp e nuovi controlli ownership di / + uuidd NAMESPACE.
# v0.3.0: modulo Bootloader/GRUB/initramfs: fotografia boot integrata, diagnosi UEFI/Legacy,
# verifica kernel/initramfs e grub.cfg, rigenerazioni con backup/rollback e riparazioni GRUB guidate
# fail-closed. Nessuna riparazione bootloader viene avviata automaticamente dal motore consigliato.
# v0.3.3: errori AccountsService/GDM e pacchetti Ubuntu/XFCE propagati al chiamante;
# fallback blkid low-level senza udev; consolidamento rc2 dopo verifiche isolate di boot e recovery.
# v0.3.3-rc2: rollback cloud-init esatto, selezione rollback senza collisioni di prefisso,
# riconoscimento logrotate con file log esistenti, rifiuto backup sovrapposti e staging fstab verificato. Candidato di test, non rilascio stabile.
# v0.3.3-rc1: verifica systemd Result/ExecMainCode numerico e pulizia dei warning statici minori.
# v0.3.2: logrotate richiede service failed, correzione ShellCheck e snapshot DRY-RUN senza export.
# v0.3.1: revisione post-test reale: output GRUB/EFI sintetico a schermo con dettagli grezzi solo nel debug,
# fotografia boot esportata anche in copia leggibile dall'utente e diagnosi/riparazione fail-closed del caso
# cloud-init/logrotate duplicato soltanto quando dpkg marca il vecchio conffile obsolete e i file coincidono.
DRY_RUN=0
DEBUG_MODE=0
TARGET_USER_HINT="${TARGET_USER_HINT:-}"


usage() {
  cat <<'EOF'
Ubuntu Desktop Recovery Toolkit v0.3.8-rc5


Uso:
  ubuntu-recovery [--dry-run] [--debug] [--user NOME]


Opzioni:
  --dry-run       Simula tutte le modifiche. Le diagnosi in sola lettura vengono eseguite.
  --debug         Aggiunge tracing Bash dettagliato al debug log.
  --user NOME     Forza l'utente desktop da analizzare/riparare.
  -h, --help      Mostra questo aiuto.


Lo script non esegue mai apt autoremove.
EOF
}


ARGS=("$@")
i=0
while (( i < ${#ARGS[@]} )); do
  case "${ARGS[$i]}" in
    --dry-run) DRY_RUN=1 ;;
    --debug) DEBUG_MODE=1 ;;
    --user)
      ((i++))
      if (( i >= ${#ARGS[@]} )); then echo "Errore: --user richiede un nome." >&2; exit 2; fi
      TARGET_USER_HINT="${ARGS[$i]}"
      ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Opzione sconosciuta: ${ARGS[$i]}" >&2; usage; exit 2 ;;
  esac
  ((i++))
done


if [[ $EUID -ne 0 ]]; then
  command -v sudo >/dev/null 2>&1 || { echo "Errore: servono privilegi root e sudo non è disponibile." >&2; exit 1; }
  exec sudo TARGET_USER_HINT="${TARGET_USER_HINT:-${USER:-}}" bash "$0" "${ARGS[@]}"
fi


umask 022


# Safety gate molto precoce: il toolkit modifica configurazioni specifiche Ubuntu.
# Le distro derivate (Mint/Pop!_OS ecc.) possono avere package/session/DM diversi;
# blocchiamo PRIMA di remount rw e della creazione di log/backup persistenti.
BOOTSTRAP_OS_ID=""
if [[ -r /etc/os-release ]]; then
  while IFS='=' read -r _k _v; do
    [[ "$_k" == "ID" ]] || continue
    _v="${_v#\"}"; _v="${_v%\"}"; _v="${_v#\'}"; _v="${_v%\'}"
    BOOTSTRAP_OS_ID="$_v"
    break
  done < /etc/os-release
fi
if [[ "$BOOTSTRAP_OS_ID" != "ubuntu" ]]; then
  printf '%s\n' "ERRORE: sistema non Ubuntu (ID=${BOOTSTRAP_OS_ID:-?}). Il toolkit non esegue riparazioni su distro derivate/non Ubuntu." >&2
  exit 1
fi


SESSION_ID="$(date +%Y%m%d-%H%M%S)-$$"
START_EPOCH="$(date +%s)"
PERSISTENT_LOG_DIR="/var/log/ubuntu-desktop-recovery"
PERSISTENT_BACKUP_ROOT="/var/backups/ubuntu-desktop-recovery"
LOG_DIR="$PERSISTENT_LOG_DIR"
BACKUP_ROOT="$PERSISTENT_BACKUP_ROOT"
TRANSIENT_STORAGE=0
TRANSIENT_BASE=""


# Fallback DRY-RUN sotto /tmp: usa una root privata e imprevedibile creata da
# mktemp, invece di un percorso fisso pre-creabile da altri utenti. Gli artefatti
# restano consultabili fino alla pulizia di /tmp ma non sono world-accessible.
enable_transient_storage() {
  [[ -n "$TRANSIENT_BASE" && -d "$TRANSIENT_BASE" ]] && return 0
  TRANSIENT_BASE="$(mktemp -d -p /tmp ubuntu-desktop-recovery.XXXXXXXX 2>/dev/null)" || return 1
  chmod 0700 "$TRANSIENT_BASE" 2>/dev/null || { rm -rf -- "$TRANSIENT_BASE"; TRANSIENT_BASE=""; return 1; }
  LOG_DIR="$TRANSIENT_BASE/log"
  BACKUP_ROOT="$TRANSIENT_BASE/backup"
  TRANSIENT_STORAGE=1
  mkdir -p "$LOG_DIR" "$BACKUP_ROOT" || { rm -rf -- "$TRANSIENT_BASE"; TRANSIENT_BASE=""; return 1; }
}


# In recovery la root può essere montata read-only. In modalità reale proviamo il
# remount PRIMA di creare log/backup; in DRY-RUN non modifichiamo il mount e, se
# /var non è scrivibile, usiamo una directory privata in /tmp.
root_is_ro_bootstrap() {
  findmnt -no OPTIONS / 2>/dev/null | tr ',' '\n' | grep -qx 'ro'
}
if root_is_ro_bootstrap; then
  if (( DRY_RUN )); then
    enable_transient_storage || { echo "Impossibile creare storage temporaneo privato per il DRY-RUN." >&2; exit 1; }
  else
    if ! mount -o remount,rw / 2>/dev/null; then
      printf '%s\n' "ERRORE: filesystem / in sola lettura e remount rw fallito. Nessuna modifica reale è sicura." >&2
      printf '%s\n' "Avvia con --dry-run per sola diagnosi oppure rimonta / in rw manualmente." >&2
      exit 1
    fi
  fi
fi


# Se /var resta non scrivibile (overlay/chroot/recovery particolare), il DRY-RUN
# degrada nello storage privato in /tmp. In modalità reale invece ci fermiamo:
# un rollback affidabile richiede backup persistenti prima di toccare il sistema.
if ! mkdir -p "$LOG_DIR" "$BACKUP_ROOT" 2>/dev/null; then
  if (( DRY_RUN )); then
    enable_transient_storage || { echo "Impossibile creare directory temporanee private di lavoro." >&2; exit 1; }
  else
    echo "ERRORE: impossibile creare log/backup persistenti in /var. Operazioni reali bloccate." >&2
    exit 1
  fi
fi
# Le root contengono nomi/sessioni di recovery: non lasciarle world-listable.
for _udrt_dir in "$LOG_DIR" "$BACKUP_ROOT"; do
  [[ -d "$_udrt_dir" && ! -L "$_udrt_dir" && "$(stat -c '%u:%g' -- "$_udrt_dir" 2>/dev/null)" == '0:0' ]] || {
    echo "ERRORE: directory log/backup non sicura (deve essere reale e root:root): $_udrt_dir" >&2
    exit 1
  }
  chmod 0750 "$_udrt_dir" || exit 1
done
unset _udrt_dir


SESSION_DIR="$LOG_DIR/$SESSION_ID"
BACKUP_DIR="$BACKUP_ROOT/$SESSION_ID"
LOG_FILE="$SESSION_DIR/recovery.log"
DEBUG_LOG="$SESSION_DIR/debug.log"
CHANGES_LOG="$SESSION_DIR/changes.log"
SUMMARY_FILE="$SESSION_DIR/summary.txt"
MANIFEST="$BACKUP_DIR/manifest.tsv"
BACKUP_META="$BACKUP_DIR/session.meta"
MANAGED_LIGHTDM="/etc/lightdm/lightdm.conf.d/99-ubuntu-recovery.conf"


mkdir -p "$SESSION_DIR" "$BACKUP_DIR" || { echo "Impossibile creare directory sessione." >&2; exit 1; }
touch "$LOG_FILE" "$DEBUG_LOG" "$CHANGES_LOG" "$SUMMARY_FILE" "$MANIFEST" "$BACKUP_META" || { echo "Impossibile inizializzare i file di sessione." >&2; exit 1; }
printf 'version=%s\nmode=%s\nsession=%s\nstorage=%s\n' "$SCRIPT_VERSION" "$([[ $DRY_RUN -eq 1 ]] && echo dry-run || echo real)" "$SESSION_ID" "$([[ $TRANSIENT_STORAGE -eq 1 ]] && echo transient || echo persistent)" > "$BACKUP_META" || { echo "Impossibile scrivere i metadati sessione." >&2; exit 1; }
chmod 0750 "$SESSION_DIR" "$BACKUP_DIR" 2>/dev/null || true
chmod 0640 "$LOG_FILE" "$DEBUG_LOG" "$CHANGES_LOG" "$SUMMARY_FILE" "$MANIFEST" "$BACKUP_META" 2>/dev/null || true


COLOR=0
[[ -t 1 ]] && COLOR=1


# Conserva i descrittori originali della console come fallback. Per input/output
# interattivo si preferisce /dev/tty, che resta indipendente dal tee del logging.
exec {CONSOLE_FD}>&1
exec {CONSOLE_ERR_FD}>&2
TTY_DEVICE=""
if [[ -r /dev/tty && -w /dev/tty ]] && { : </dev/tty >/dev/tty; } 2>/dev/null; then
  TTY_DEVICE="/dev/tty"
fi


# Tutto il normale output dello script viene conservato anche nel log leggibile.
exec > >(tee -a "$LOG_FILE") 2> >(tee -a "$LOG_FILE" "$DEBUG_LOG" >&2)


if (( DEBUG_MODE )); then
  exec {XTRACE_FD}>>"$DEBUG_LOG"
  export BASH_XTRACEFD=$XTRACE_FD
  PS4='+ ${BASH_SOURCE##*/}:${LINENO}:${FUNCNAME[0]:-MAIN}: '
  set -x
fi


if (( COLOR )); then
  C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'; C_CYAN=$'\033[36m'; C_BOLD=$'\033[1m'; C_RESET=$'\033[0m'
else
  C_RED=""; C_GREEN=""; C_YELLOW=""; C_CYAN=""; C_BOLD=""; C_RESET=""
fi


say()   { printf '%s\n' "$*"; }
info()  { say "${C_CYAN}[INFO]${C_RESET} $*"; }
ok()    { say "${C_GREEN}[ OK ]${C_RESET} $*"; }
warn()  { say "${C_YELLOW}[ATTENZIONE]${C_RESET} $*"; WARN_COUNT=$((WARN_COUNT+1)); }
err()   { say "${C_RED}[ERRORE]${C_RESET} $*"; ERROR_COUNT=$((ERROR_COUNT+1)); }
crit()  { say "${C_RED}${C_BOLD}[CRITICO]${C_RESET} $*"; CRITICAL_COUNT=$((CRITICAL_COUNT+1)); }
# Gli avvisi/errori puramente diagnostici restano distinti dagli avvisi
# operativi dello script (scelte annullate, operazioni fallite, ecc.).
diag_warn() { say "${C_YELLOW}[ATTENZIONE]${C_RESET} $*"; DIAG_WARN_COUNT=$((DIAG_WARN_COUNT+1)); }
diag_err()  { say "${C_RED}[ERRORE]${C_RESET} $*"; DIAG_ERROR_COUNT=$((DIAG_ERROR_COUNT+1)); }
title() { say; say "${C_BOLD}=== $* ===${C_RESET}"; }


log_debug() { printf '[%s] %s\n' "$(date '+%F %T.%3N')" "$*" >> "$DEBUG_LOG"; }
log_change(){ printf '[%s] %s\n' "$(date '+%F %T')" "$*" | tee -a "$CHANGES_LOG" >/dev/null; }
log_decision() {
  local tag="[DECISION]"
  (( DRY_RUN )) && tag="[DRY-RUN][DECISION]"
  printf '[%s] %s %s\n' "$(date '+%F %T')" "$tag" "$*" | tee -a "$DEBUG_LOG"
}


action_ok() {
  local real_msg="$1" dry_msg="${2:-Operazione simulata; nessuna modifica applicata.}"
  if (( DRY_RUN )); then
    info "[DRY-RUN] $dry_msg"
  else
    ok "$real_msg"
  fi
}


# Registra un fallimento operativo anche quando il menu prosegue normalmente.
# Il codice interno 125 distingue una rinuncia volontaria da un errore.
action_cancel() {
  # Stato interno: run_cmd/run_interactive non propagano questo codice
  # quando proviene da un programma esterno.
  return 125
}


track_action() {
  # Bash rende queste variabili locali visibili anche al gestore dei segnali.
  local action_label="$1" action_start_changes="$CHANGE_COUNT"
  local action_errors_before=$((ERROR_COUNT + CRITICAL_COUNT))
  local action_mutator_running=0 action_mutator_failed=0 rc=0
  shift
  "$@" || rc=$?
  record_action_result "$rc"
}


record_action_result() {
  local rc="$1" changes=0 status
  if (( ! DRY_RUN )); then changes=$((CHANGE_COUNT - action_start_changes)); fi
  if (( ERROR_COUNT + CRITICAL_COUNT > action_errors_before )); then
    (( rc == 0 || rc == 125 )) && rc=1
  fi
  case "$rc" in
    0)
      status=SUCCESS
      OP_SUCCESS_COUNT=$((OP_SUCCESS_COUNT+1))
      info "SUCCESS: $action_label."
      ;;
    125)
      if (( changes > 0 )); then
        status=PARTIAL
        OP_PARTIAL_COUNT=$((OP_PARTIAL_COUNT+1))
        warn "PARTIAL: $action_label incompleto. Interrotto dopo $changes modifiche registrate nell'operazione."
        rc=1
      else
        status=CANCELLED
        OP_CANCEL_COUNT=$((OP_CANCEL_COUNT+1))
        info "CANCELLED: $action_label (annullato prima di modificare il sistema)."
      fi
      ;;
    *)
      status=FAILED
      OP_FAILURE_COUNT=$((OP_FAILURE_COUNT+1))
      err "FAILED: $action_label (exit=$rc)."
      if (( changes > 0 )); then
        OP_FAILURE_CHANGED_COUNT=$((OP_FAILURE_CHANGED_COUNT+1))
        warn "Esecuzione incompleta: $action_label ha registrato $changes modifiche prima dell'errore."
      elif (( ! DRY_RUN && (action_mutator_failed || action_mutator_running) )); then
        OP_FAILURE_UNCERTAIN_COUNT=$((OP_FAILURE_UNCERTAIN_COUNT+1))
        warn "Esecuzione incompleta: possibili modifiche di $action_label da verificare nei log e sul sistema."
      fi
      ;;
  esac
  log_debug "[ACTION] status=$status exit=$rc changes=$changes $action_label"
  return "$rc"
}


confirmed_action() {
  local prompt="$1" default="$2"
  shift 2
  confirm "$prompt" "$default" || { action_cancel; return $?; }
  "$@"
}


mark_reboot() {
  REBOOT_REQUIRED=1
  (( DRY_RUN )) && info "[DRY-RUN] In esecuzione reale, questa operazione richiederebbe/consiglierebbe un riavvio."
  return 0
}


mark_relogin() {
  RELOGIN_REQUIRED=1
  (( DRY_RUN )) && info "[DRY-RUN] In esecuzione reale sarebbe necessario uscire e rientrare nella sessione grafica."
  return 0
}


console_printf() {
  if [[ -n "$TTY_DEVICE" ]]; then
    printf '%s\n' "$*" >"$TTY_DEVICE"
  else
    printf '%s\n' "$*" >&$CONSOLE_FD
  fi
}


# Output dell'interfaccia interattiva: scritto direttamente sul terminale e
# registrato in recovery.log in modo sincrono. In questo modo il prompt non può
# superare l'ultima voce del menu a causa del tee asincrono.
ui_say() {
  local text="${*:-}"
  if [[ -n "$TTY_DEVICE" ]]; then
    printf '%s\n' "$text" >"$TTY_DEVICE"
  else
    printf '%s\n' "$text" >&$CONSOLE_FD
  fi
  printf '%s\n' "$text" | sanitize_log_stream >> "$LOG_FILE"
}


ui_title() {
  ui_say
  ui_say "${C_BOLD}=== $* ===${C_RESET}"
}


# I log possono contenere sequenze ANSI/VT100 generate dal terminale (per esempio
# clear -> ESC[H ESC[2J ESC[3J) e codici colore. Riprodurle su /dev/tty può
# cancellare lo schermo e dare l'impressione che la voce 12->1 non funzioni.
# Prima della visualizzazione eliminiamo CSI e, come cintura di sicurezza, gli
# altri caratteri di controllo tranne TAB/LF. Il file originale NON viene toccato.
sanitize_log_stream() {
  LC_ALL=C sed -E $'s/\x1B\\[[0-?]*[ -\\/]*[@-~]//g' \
    | LC_ALL=C tr -d '\000-\010\013-\037\177'
}


clear_console() {
  # Il clear deve andare solo alla console reale, mai nel flusso catturato da tee.
  if [[ -n "$TTY_DEVICE" ]]; then
    printf '\033[H\033[2J' >"$TTY_DEVICE"
  else
    printf '\033[H\033[2J' >&$CONSOLE_FD
  fi
}


show_file_tail_direct() {
  local file="$1" lines="$2"
  [[ -r "$file" ]] || { warn "File non leggibile: $file"; return 1; }
  console_printf "=== RECOVERY.LOG: ultime $lines righe (visualizzazione sanitizzata) ==="
  if [[ -n "$TTY_DEVICE" ]]; then
    tail -n "$lines" "$file" | sanitize_log_stream >"$TTY_DEVICE"
  else
    tail -n "$lines" "$file" | sanitize_log_stream >&$CONSOLE_FD
  fi
  console_printf "=== FINE RECOVERY.LOG ==="
}


show_file_direct() {
  local file="$1"
  [[ -r "$file" ]] || { warn "File non leggibile: $file"; return 1; }
  if [[ -n "$TTY_DEVICE" ]]; then
    sanitize_log_stream <"$file" >"$TTY_DEVICE"
  else
    sanitize_log_stream <"$file" >&$CONSOLE_FD
  fi
}


show_debug_filtered_direct() {
  local lines="${1:-160}" tmp had_xtrace=0
  [[ $- == *x* ]] && had_xtrace=1
  (( had_xtrace )) && set +x
  tmp="$(mktemp)"
  # La vista sintetica mostra solo le righe strutturate emesse dal toolkit.
  # Lo xtrace Bash grezzo inizia con '+'/'++' e resta disponibile nel file completo.
  grep -E '^\[[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{3})?\]' "$DEBUG_LOG" 2>/dev/null > "$tmp" || true
  if [[ ! -s "$tmp" ]]; then
    console_printf '(nessuna riga sintetica; il debug completo resta nel file indicato)'
  elif [[ -n "$TTY_DEVICE" ]]; then
    tail -n "$lines" "$tmp" >"$TTY_DEVICE"
  else
    tail -n "$lines" "$tmp" >&$CONSOLE_FD
  fi
  rm -f "$tmp"
  (( had_xtrace )) && set -x
  return 0
}


file_exact_content() {
  local path="$1" content="$2" tmp rc
  [[ -f "$path" ]] || return 1
  tmp="$(mktemp)"
  printf '%s\n' "$content" > "$tmp"
  cmp -s "$path" "$tmp"; rc=$?
  rm -f "$tmp"
  return "$rc"
}


dmrc_session() {
  local file="$TARGET_HOME/.dmrc"
  local parse='/^[[:space:]]*Session[[:space:]]*=/{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit}'
  [[ -f "$file" && ! -L "$file" ]] || return 1
  if (( EUID == 0 )); then
    runuser -u "$TARGET_USER" -- awk -F= "$parse" "$file"
  else
    awk -F= "$parse" "$file"
  fi
}


WARN_COUNT=0
ERROR_COUNT=0
OP_FAILURE_COUNT=0
OP_CANCEL_COUNT=0
OP_SUCCESS_COUNT=0
OP_PARTIAL_COUNT=0
OP_FAILURE_CHANGED_COUNT=0
OP_FAILURE_UNCERTAIN_COUNT=0
EXIT_PARTIAL_SIGNAL=0
DIAG_WARN_COUNT=0
DIAG_ERROR_COUNT=0
DIAG_CRITICAL_COUNT=0
CRITICAL_COUNT=0
CHANGE_COUNT=0
REBOOT_REQUIRED=0
BASE_REPAIR_DONE=0
APT_REFRESH_DONE=0
APT_ALLOW_REMOVALS=0
APT_PLAN_HAS_CHANGES=0
LOW_SPACE_APT_APPROVED=0
LOW_SPACE_APT_DENIED=0
RELOGIN_REQUIRED=0
REQUEST_EXIT=0
REQUEST_MAIN=0
TARGET_USER=""
TARGET_HOME=""
TARGET_GROUP=""
IN_RECOVERY=0


# shellcheck disable=SC2034
declare -A BACKUP_MAP=()
declare -A STATE=()
declare -A STATE_REASON=()
RECOMMEND_ACTIONS=()


quote_cmd() {
  local out="" q a
  for a in "$@"; do printf -v q '%q' "$a"; out+="$q "; done
  printf '%s' "$out"
}


command_changes_system() {
  local cmd="${1:-}" sub="${2:-}" joined=" $* "
  case "$cmd" in
    apt-get|dpkg|passwd|faillock|update-grub|update-initramfs|grub-install|efibootmgr) return 0 ;;
    systemctl)
      case "$sub" in restart|start|stop|enable|disable|mask|unmask|set-default|daemon-reload|reset-failed) return 0 ;; esac
      ;;
    mount)
      [[ "$joined" == *" remount"* || "$joined" == *"remount,"* || "$joined" == *",remount"* ]] && return 0
      ;;
  esac
  return 1
}


run_cmd() {
  local cmd rc start end duration mutates=0
  cmd="$(quote_cmd "$@")"
  log_debug "[COMMAND] $cmd"
  if (( DRY_RUN )); then
    say "[DRY-RUN] $cmd"
    log_debug "[RESULT] simulated=true exit=0 duration_ms=0 command=$cmd"
    return 0
  fi
  if command_changes_system "$@"; then mutates=1; fi
  start="$(date +%s%3N)"
  [[ -z "${action_label:-}" ]] || action_mutator_running=$mutates
  "$@" > >(tee -a "$DEBUG_LOG") 2> >(tee -a "$DEBUG_LOG" >&2)
  rc=$?
  if (( rc == 0 && mutates )); then CHANGE_COUNT=$((CHANGE_COUNT+1)); fi
  if [[ -n "${action_label:-}" ]]; then
    if (( rc != 0 && mutates )); then action_mutator_failed=1; fi
    action_mutator_running=0
  fi
  end="$(date +%s%3N)"
  duration=$((end-start))
  log_debug "[RESULT] exit=$rc duration_ms=$duration command=$cmd"
  if (( rc == 0 && mutates )); then
    log_change "COMMAND OK: $cmd"
  elif (( rc != 0 )); then
    say "${C_RED}[COMANDO FALLITO]${C_RESET} exit=$rc: $cmd"
  fi
  (( rc == 125 )) && rc=1
  return "$rc"
}


run_interactive() {
  local cmd rc start end duration had_xtrace=0
  cmd="$(quote_cmd "$@")"
  log_debug "[INTERACTIVE COMMAND] $cmd"
  if (( DRY_RUN )); then
    say "[DRY-RUN][INTERATTIVO] $cmd"
    log_debug "[INTERACTIVE RESULT] simulated=true exit=0 duration_ms=0 command=$cmd"
    return 0
  fi
  [[ $- == *x* ]] && had_xtrace=1
  (( had_xtrace )) && set +x
  start="$(date +%s%3N)"
  [[ -z "${action_label:-}" ]] || action_mutator_running=1
  if [[ -n "$TTY_DEVICE" ]]; then
    "$@" <"$TTY_DEVICE" >"$TTY_DEVICE" 2>"$TTY_DEVICE"
    rc=$?
  else
    # Nessun controlling TTY realmente utilizzabile: usa stdin/stdout correnti.
    # È importante per SSH senza -t, harness, pipe e alcune recovery shell.
    "$@"
    rc=$?
  fi
  if (( rc == 0 )); then CHANGE_COUNT=$((CHANGE_COUNT+1)); fi
  if [[ -n "${action_label:-}" ]]; then
    if (( rc != 0 )); then action_mutator_failed=1; fi
    action_mutator_running=0
  fi
  end="$(date +%s%3N)"
  duration=$((end-start))
  (( had_xtrace )) && set -x
  log_debug "[INTERACTIVE RESULT] exit=$rc duration_ms=$duration command=$cmd"
  if (( rc == 0 )); then
    log_change "INTERACTIVE COMMAND OK: $cmd (input TTY non registrato)"
  fi
  (( rc == 125 )) && rc=1
  return "$rc"
}


read_choice() {
  local prompt="$1" var="$2" kind="${3:-choice}" value="" safe stored had_xtrace=0
  [[ $- == *x* ]] && had_xtrace=1
  (( had_xtrace )) && set +x
  local input_eof=0
  WAITING_FOR_INPUT=1
  if [[ -n "$TTY_DEVICE" ]]; then
    printf '%s' "$prompt" >"$TTY_DEVICE"
    IFS= read -r value <"$TTY_DEVICE" || input_eof=1
  else
    printf '%s' "$prompt" >&$CONSOLE_ERR_FD
    IFS= read -r value || input_eof=1
  fi
  WAITING_FOR_INPUT=0
  if (( input_eof )); then
    # EOF non deve trasformarsi in un loop infinito di "scelta non valida".
    # Nei prompt normali equivale a uscita sicura; per username fallirà poi la validazione.
    REQUEST_EXIT=1
    [[ "$kind" == "username" ]] && value="__EOF__" || value="0"
    log_debug "[INPUT EOF] $prompt"
  fi


  stored="$value"
  case "$kind" in
    username)
      if [[ "$value" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then safe="$value"
      else safe="[REDACTED_INPUT len=${#value}]"; stored="__INVALID_REDACTED__"; fi
      ;;
    token)
      # Token tecnico non sensibile usato per conferme forti (es. RIPARA-UEFI).
      # Mantiene la protezione del log contro input arbitrari/caratteri di controllo.
      if [[ "$value" =~ ^[A-Za-z0-9._-]{1,64}$ ]]; then safe="$value"
      else safe="[REDACTED_INPUT len=${#value}]"; stored="__INVALID_REDACTED__"; fi
      ;;
    *)
      if [[ -z "$value" || "$value" =~ ^[0123456789]{1,3}$ || "$value" =~ ^[bBmMsSnN]$ || "${value,,}" == "si" || "${value,,}" == "sì" ]]; then safe="$value"
      else safe="[REDACTED_INPUT len=${#value}]"; stored="__INVALID_REDACTED__"; fi
      ;;
  esac
  printf -v "$var" '%s' "$stored"
  log_debug "[USER CHOICE] $prompt => $safe"
  (( had_xtrace )) && set -x
  return 0
}




confirm() {
  local prompt="${1:-Continuare?}" default="${2:-N}" ans suffix='[s/N]'
  [[ "$default" == S ]] && suffix='[S/n]'
  while true; do
    read_choice "$prompt $suffix: " ans
    (( ${REQUEST_EXIT:-0} )) && return 1
    case "${ans,,}" in
      s|si|sì) return 0 ;;
      n) return 1 ;;
      "") [[ "$default" == S ]]; return $? ;;
      *) info "Rispondi s oppure n." ;;
    esac
  done
}


decimal_choice() {
  local digits="$1" limit="$2" number
  [[ "$digits" =~ ^[0123456789]{1,3}$ ]] || return 1
  number=$((10#$digits))
  (( number > 0 && number <= limit )) || return 1
  printf '%s\n' "$number"
}


pause_nav() {
  local c
  while true; do
    ui_say
    ui_say "INVIO/B) Torna al menu precedente"
    ui_say "M) Menu principale"
    ui_say "0) Esci"
    read_choice "Scelta: " c
    case "${c,,}" in
      ""|b) return 90 ;;
      m) REQUEST_MAIN=1; return 91 ;;
      0) REQUEST_EXIT=1; return 99 ;;
      *) warn "Scelta non valida. Usa INVIO/B, M oppure 0." ;;
    esac
  done
}


nav_footer() {
  ui_say
  ui_say "B) Torna al menu precedente"
  ui_say "M) Menu principale"
  ui_say "0) Esci"
}


nav_choice() {
  local c="${1,,}"
  case "$c" in
    b) return 90 ;;
    m) REQUEST_MAIN=1; return 91 ;;
    0) REQUEST_EXIT=1; return 99 ;;
  esac
  return 0
}


remount_rw_if_needed() {
  if findmnt -no OPTIONS / 2>/dev/null | tr ',' '\n' | grep -qx 'ro'; then
    warn "Filesystem root in sola lettura. È necessario il remount in lettura/scrittura."
    run_cmd mount -o remount,rw / || return 1
    (( DRY_RUN )) && info "[DRY-RUN] Il filesystem / verrebbe rimontato rw."
  fi
}


network_ok() {
  getent ahosts archive.ubuntu.com >/dev/null 2>&1 || getent ahosts ubuntu.com >/dev/null 2>&1
}


pkg_installed() {
  dpkg-query -W -f='${db:Status-Status}\n' "$1" 2>/dev/null | grep -qx installed
}


pkg_available() {
  apt-cache show "$1" >/dev/null 2>&1
}


root_free_kb() {
  df -Pk / 2>/dev/null | awk 'NR==2 {print $4}'
}


package_space_guard() {
  local free
  free="$(root_free_kb 2>/dev/null || true)"
  [[ "$free" =~ ^[0-9]+$ ]] || { warn "Spazio libero su / non determinabile: operazione APT non eseguita automaticamente."; return 1; }
  if (( free < 2097152 )); then
    warn "Meno di 2 GiB liberi su /: installazioni/riparazioni APT possono esaurire il filesystem."
    if (( DRY_RUN )); then
      info "[DRY-RUN] In esecuzione reale APT richiederebbe una conferma esplicita prima di procedere con spazio critico."
      return 0
    fi
    (( LOW_SPACE_APT_APPROVED )) && return 0
    if (( LOW_SPACE_APT_DENIED )); then
      info "APT resta bloccato in questa sessione per la precedente scelta su spazio disco critico."
      action_cancel; return $?
    fi
    if confirm "Continuare comunque con operazioni APT con meno di 2 GiB liberi?" "N"; then
      LOW_SPACE_APT_APPROVED=1
      warn "Proseguo con APT nonostante lo spazio critico su scelta esplicita dell'utente."
      return 0
    fi
    LOW_SPACE_APT_DENIED=1
    info "Operazione APT annullata su scelta dell'utente."
    action_cancel; return $?
  fi
  return 0
}


apt_index_refresh_strict() {
  run_cmd apt-get -o APT::Update::Error-Mode=any update
}


refresh_apt_indices_if_needed() {
  if (( APT_REFRESH_DONE )); then return 0; fi
  if ! network_ok; then return 1; fi
  if (( DRY_RUN )); then
    info "[DRY-RUN] Repository refresh necessario per cercare pacchetti mancanti; apt-get update non viene eseguito in simulazione."
    return 1
  fi
  info "Aggiorno gli indici APT solo perché serve un pacchetto non presente negli indici correnti."
  if apt_index_refresh_strict; then APT_REFRESH_DONE=1; return 0; fi
  return 1
}


apt_guard_removals() {
  local tmp rc
  APT_ALLOW_REMOVALS=0
  APT_PLAN_HAS_CHANGES=0
  tmp="$(mktemp)" || { err "Impossibile creare file temporaneo per la simulazione APT."; return 1; }
  LC_ALL=C apt-get -s "$@" >"$tmp" 2>&1; rc=$?
  if (( rc != 0 )); then
    warn "Simulazione APT fallita (exit=$rc): non eseguo l'operazione reale alla cieca."
    tail -n 20 "$tmp"; rm -f -- "$tmp"; return 1
  fi
  if grep -Eq '^(Inst|Conf|Remv)[[:space:]]' "$tmp"; then APT_PLAN_HAS_CHANGES=1; fi
  if grep -Eq '^Remv[[:space:]]' "$tmp"; then
    warn "APT propone rimozioni come effetto collaterale:"
    grep -E '^Remv[[:space:]]' "$tmp" | head -40
    if (( DRY_RUN )); then
      info "[DRY-RUN] In esecuzione reale queste rimozioni richiederebbero conferma esplicita."
    elif ! confirm "Consentire queste rimozioni?" "N"; then
      rm -f -- "$tmp"; info "Rimozioni APT rifiutate."; action_cancel; return $?
    else
      APT_ALLOW_REMOVALS=1
    fi
  fi
  rm -f -- "$tmp"
  return 0
}


run_apt_guarded() {
  (( DRY_RUN )) || BASE_REPAIR_DONE=0
  # Se la simulazione non ha autorizzato rimozioni, --no-remove protegge anche
  # da un piano che cambi tra simulazione ed esecuzione reale.
  if (( APT_ALLOW_REMOVALS )); then
    run_cmd apt-get "$@"
  else
    run_cmd apt-get --no-remove "$@"
  fi
}


ensure_pkg_reinstall() {
  local p="$1"
  if ! pkg_installed "$p"; then
    ensure_pkg_present "$p"
    return $?
  fi
  package_space_guard || return $?
  if ! pkg_available "$p"; then
    refresh_apt_indices_if_needed || { warn "Impossibile reperire $p per la reinstallazione."; return 1; }
  fi
  apt_guard_removals install --reinstall "$p" || return $?
  (( ! DRY_RUN )) && warn "La reinstallazione APT non è completamente annullabile dal rollback file del toolkit."
  if network_ok; then
    run_apt_guarded install -y --reinstall "$p"
  else
    run_apt_guarded install -y --reinstall --no-download "$p" || { warn "Reinstallazione offline non disponibile in cache: $p"; return 1; }
  fi
}


ensure_pkg() {
  # Compatibilità interna: da v0.2.11 non reinstalla più automaticamente.
  ensure_pkg_present "$1"
}




ensure_pkg_present() {
  local p="$1"
  if pkg_installed "$p"; then
    info "$p già installato: nessuna reinstallazione necessaria."
    return 0
  fi
  package_space_guard || return $?
  if ! pkg_available "$p"; then
    if ! refresh_apt_indices_if_needed || ! pkg_available "$p"; then
      warn "Pacchetto mancante e non disponibile negli indici/cache correnti: $p"
      return 1
    fi
  fi
  apt_guard_removals install "$p" || return $?
  (( ! DRY_RUN )) && warn "L'installazione APT non è completamente annullabile dal rollback file del toolkit."
  if network_ok; then
    run_apt_guarded install -y "$p"
  else
    info "Rete/DNS non disponibile: provo la cache locale per installare $p."
    run_apt_guarded install -y --no-download "$p" || { warn "Installazione offline non disponibile in cache: $p"; return 1; }
  fi
}




normalize_dm_name() {
  local dm="${1:-}"
  dm="${dm##*/}"; dm="${dm%.service}"
  case "$dm" in
    gdm) printf '%s\n' gdm3 ;;
    ""|default-display-manager) return 1 ;;
    *) printf '%s\n' "$dm" ;;
  esac
}


dm_from_file() {
  local raw=""
  [[ -r /etc/X11/default-display-manager ]] || return 1
  raw="$(cat /etc/X11/default-display-manager 2>/dev/null || true)"
  normalize_dm_name "$raw"
}


dm_from_service_link() {
  local link=""
  link="$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null || true)"
  [[ -n "$link" ]] || return 1
  normalize_dm_name "$link"
}


dm_sources_mismatch() {
  local f s
  f="$(dm_from_file 2>/dev/null || true)"
  s="$(dm_from_service_link 2>/dev/null || true)"
  [[ -n "$f" && -n "$s" && "$f" != "$s" ]]
}


current_dm() {
  local dm=""
  # Il link systemd rappresenta ciò che display-manager.service avvierà davvero.
  # Il file /etc/X11/default-display-manager resta una seconda fonte e viene
  # confrontato separatamente per individuare configurazioni incoerenti.
  dm="$(dm_from_service_link 2>/dev/null || true)"
  [[ -n "$dm" ]] || dm="$(dm_from_file 2>/dev/null || true)"
  [[ -n "$dm" ]] && printf '%s\n' "$dm" || printf '%s\n' sconosciuto
}




session_exists() {
  local s="$1"
  [[ -e "/usr/share/wayland-sessions/$s.desktop" || -e "/usr/share/xsessions/$s.desktop" ]]
}


any_graphical_session_exists() {
  compgen -G '/usr/share/xsessions/*.desktop' >/dev/null 2>&1 || compgen -G '/usr/share/wayland-sessions/*.desktop' >/dev/null 2>&1
}


ubuntu_session_exists() { session_exists ubuntu; }
xfce_session_name() {
  if session_exists xfce; then printf '%s\n' xfce
  elif session_exists xfce-wayland; then printf '%s\n' xfce-wayland
  else return 1
  fi
}
xfce_session_exists() { xfce_session_name >/dev/null 2>&1; }


ubuntu_dock_path() {
  local p
  for p in \
    /usr/share/gnome-shell/extensions/ubuntu-dock@ubuntu.com \
    "$TARGET_HOME/.local/share/gnome-shell/extensions/ubuntu-dock@ubuntu.com"; do
    [[ -d "$p" ]] && { printf '%s\n' "$p"; return 0; }
  done
  return 1
}


lightdm_effective_value() {
  local key="$1"
  command -v lightdm >/dev/null 2>&1 || return 1
  # lightdm --show-config antepone una lettera sorgente, ad es.:
  # "H  autologin-user=fabio". Usiamo sed e prendiamo l'ultima occorrenza
  # effettiva, ignorando intestazioni e commenti.
  lightdm --show-config 2>&1 |
    sed -n -E "s/^[[:space:]]*[A-Z][[:space:]]+${key}=(.*)$/\1/p" |
    tail -n 1
}


lightdm_has_any_greeter() {
  compgen -G '/usr/share/xgreeters/*.desktop' >/dev/null 2>&1
}


active_pam_anomalies() {
  grep -RniE 'pam_faillock[^#]*(no_magic_root|(^|[[:space:]])reset([[:space:]]|$))' \
    /etc/pam.d 2>/dev/null | \
    grep -Ev '^[^:]+:[0-9]+:[[:space:]]*#' || true
}


commented_pam_anomalies() {
  grep -RniE 'pam_faillock[^#]*(no_magic_root|(^|[[:space:]])reset([[:space:]]|$))' \
    /etc/pam.d 2>/dev/null | \
    grep -E '^[^:]+:[0-9]+:[[:space:]]*#' || true
}


forced_gpu_settings() {
  # Analizza solo configurazioni attive. I file .disabled/.backup/.bak non
  # vengono caricati da modprobe e non devono causare falsi positivi.
  local f
  {
    [[ -f /etc/default/grub ]] && grep -HniE \
      'nomodeset|radeon\.modeset=0|amdgpu\.modeset=0|i915\.modeset=0' /etc/default/grub 2>/dev/null || true


    shopt -s nullglob
    for f in /etc/default/grub.d/*.cfg /etc/default/grub.d/*.conf; do
      grep -HniE 'nomodeset|radeon\.modeset=0|amdgpu\.modeset=0|i915\.modeset=0' "$f" 2>/dev/null || true
    done


    [[ -f /etc/modules ]] && grep -HniE \
      '^[[:space:]]*(radeon|amdgpu)[[:space:]]*$' /etc/modules 2>/dev/null || true


    for f in /etc/modules-load.d/*.conf; do
      grep -HniE '^[[:space:]]*(radeon|amdgpu)[[:space:]]*$' "$f" 2>/dev/null || true
    done


    for f in /etc/modprobe.d/*.conf; do
      grep -HniE '^[[:space:]]*options[[:space:]]+radeon([[:space:]]|$)' "$f" 2>/dev/null || true
    done
    shopt -u nullglob
  } | grep -Ev '^[^:]+:[0-9]+:[[:space:]]*#' || true
}


repairable_radeon_settings() {
  forced_gpu_settings | grep -Ei "(^|[[:space:]\"'])radeon\.modeset=0([[:space:]\"']|$)|/etc/(modules|modules-load\.d/[^:]+):[0-9]+:[[:space:]]*radeon[[:space:]]*$|/etc/modprobe\.d/[^:]+:[0-9]+:[[:space:]]*options[[:space:]]+radeon[^#]*[[:space:]](si_support=1|cik_support=1)([[:space:]]|$)" || true
}


manual_gpu_settings() {
  forced_gpu_settings |
    grep -Ei 'nomodeset|amdgpu\.modeset=0|i915\.modeset=0|/etc/(modules|modules-load\.d/[^:]+):[0-9]+:[[:space:]]*amdgpu[[:space:]]*$|/etc/modprobe\.d/[^:]+:[0-9]+:[[:space:]]*options[[:space:]]+radeon' |
    grep -Evi 'options[[:space:]]+radeon[^#]*[[:space:]](si_support=1|cik_support=1)([[:space:]]|$)' || true
}




external_fstab_without_nofail() {
  awk 'BEGIN{IGNORECASE=1}
       /^[[:space:]]*#/ || NF<4 {next}
       ($2 ~ "^/media/" || $2 ~ "^/run/media/" || $2 ~ "^/mnt/") && $4 !~ /(^|,)nofail(,|$)/ {print NR ":" $0}' /etc/fstab 2>/dev/null || true
}




fstab_source_present() {
  local src="$1" key value
  case "$src" in
    UUID=*)
      value="${src#UUID=}"; value="${value%\"}"; value="${value#\"}"
      [[ -e "/dev/disk/by-uuid/$value" ]]
      ;;
    /dev/disk/by-uuid/*|/dev/disk/by-label/*|/dev/disk/by-partuuid/*|/dev/disk/by-partlabel/*) [[ -e "$src" ]] ;;
    LABEL=*)
      value="${src#LABEL=}"; value="${value%\"}"; value="${value#\"}"
      [[ -n "$(blkid -L "$value" 2>/dev/null || true)" ]]
      ;;
    PARTUUID=*)
      value="${src#PARTUUID=}"; value="${value%\"}"; value="${value#\"}"
      blkid -t "PARTUUID=$value" -o device 2>/dev/null | grep -q .
      ;;
    PARTLABEL=*)
      value="${src#PARTLABEL=}"; value="${value%\"}"; value="${value#\"}"
      blkid -t "PARTLABEL=$value" -o device 2>/dev/null | grep -q .
      ;;
    /dev/*) [[ -e "$src" ]] ;;
    *) return 2 ;;
  esac
}


external_fstab_diagnostics() {
  local line src mnt fstype opts _dump _pass rc absent_safe=0 timeout
  while IFS=$'\t' read -r line src mnt fstype opts _dump _pass; do
    [[ -n "$src" ]] || continue
    if [[ ",$opts," != *,nofail,* ]]; then
      if fstab_mount_is_auto_safe "$mnt"; then diag_err "riga $line $mnt: mount sotto /media senza nofail ($src)"
      else diag_warn "riga $line $mnt: voce sotto /mnt senza nofail; revisione manuale (potrebbe essere disco interno) ($src)"; fi
      continue
    fi
    timeout="$(fstab_timeout_option "$opts" 2>/dev/null || true)"
    fstab_source_present "$src"; rc=$?
    if (( rc == 0 )); then
      say "[ OK ] riga $line $mnt: dispositivo presente, configurazione protetta da nofail"
    elif (( rc == 2 )); then
      say "[INFO] riga $line $mnt: sorgente non verificabile automaticamente, ma nofail è presente ($src)"
    elif [[ ",$opts," == *,noauto,* ]]; then
      say "[INFO] riga $line $mnt: dispositivo non presente; noauto+nofail evitano impatto sul boot"
    else
      if [[ -n "$timeout" ]]; then
        diag_warn "riga $line $mnt: dispositivo non presente; nofail + timeout $timeout proteggono il boot ($src)"
      else
        diag_warn "riga $line $mnt: dispositivo non presente; nofail evita il blocco definitivo ma può restare un'attesa al boot (timeout non esplicito) ($src)"
      fi
      absent_safe=$((absent_safe+1))
    fi
  done < <(awk 'BEGIN{OFS="\t"} /^[[:space:]]*#/ || NF<4 {next} ($2 ~ "^/media/" || $2 ~ "^/run/media/" || $2 ~ "^/mnt/") {print NR,$1,$2,$3,$4,$5,$6}' /etc/fstab 2>/dev/null)
  FSTAB_DIAG_ABSENT_SAFE=$absent_safe
  return 0
}




detect_recovery_mode() {
  local d
  d="$(systemctl get-default 2>/dev/null || true)"
  if [[ "$d" == "friendly-recovery.target" ]] || grep -qwE 'recovery|single' /proc/cmdline 2>/dev/null; then
    IN_RECOVERY=1
  else
    IN_RECOVERY=0
  fi
}


detect_user() {
  local candidate="" n u index
  if [[ -n "$TARGET_USER_HINT" ]]; then
    if [[ ! "$TARGET_USER_HINT" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || ! id -- "$TARGET_USER_HINT" >/dev/null 2>&1; then
      err "Utente desktop richiesto non valido."
      exit 1
    fi
    candidate="$TARGET_USER_HINT"
  elif [[ -n "${SUDO_USER:-}" && "${SUDO_USER:-}" != "root" ]] && id "$SUDO_USER" >/dev/null 2>&1; then
    candidate="$SUDO_USER"
  fi


  if [[ -z "$candidate" ]]; then
    mapfile -t USERS < <(awk -F: '$3>=1000 && $3<60000 && $6 ~ "^/home/" && $7 !~ /(nologin|false)$/ {print $1}' /etc/passwd)
    if ((${#USERS[@]} == 1)); then
      candidate="${USERS[0]}"
    elif ((${#USERS[@]} > 1)); then
      ui_say "Utenti desktop rilevati:"
      n=1
      for u in "${USERS[@]}"; do ui_say "  $n) $u"; ((n++)); done
      read_choice "Numero utente: " n
      if index="$(decimal_choice "$n" "${#USERS[@]}")"; then candidate="${USERS[index-1]}"; fi
    fi
  fi


  if (( REQUEST_EXIT )); then OP_CANCEL_COUNT=$((OP_CANCEL_COUNT+1)); exit 0; fi
  [[ -n "$candidate" ]] || read_choice "Nome utente da analizzare/riparare: " candidate username
  if (( REQUEST_EXIT )); then OP_CANCEL_COUNT=$((OP_CANCEL_COUNT+1)); exit 0; fi
  local uid
  uid="$(id -u -- "$candidate" 2>/dev/null)" || uid=
  if [[ ! "$uid" =~ ^[1-9][0-9]*$ ]]; then
    err "Utente '$candidate' non valido."
    exit 1
  fi
  TARGET_USER="$candidate"
  TARGET_HOME="$(getent passwd "$TARGET_USER" 2>/dev/null | cut -d: -f6)"
  TARGET_GROUP="$(id -gn "$TARGET_USER" 2>/dev/null || true)"
  if [[ -z "$TARGET_HOME" || "$TARGET_HOME" != /* || "$TARGET_HOME" == "/" ]]; then
    crit "Home non valida/non determinabile per '$TARGET_USER': '${TARGET_HOME:-vuota}'. Interrompo per evitare scritture in percorsi errati."
    exit 1
  fi
  if [[ ! -d "$TARGET_HOME" ]]; then
    crit "Home di '$TARGET_USER' non disponibile come directory: $TARGET_HOME. Montala/rendila disponibile prima di usare il toolkit."
    exit 1
  fi
  [[ -n "$TARGET_GROUP" ]] || { crit "Gruppo primario non determinabile per '$TARGET_USER'."; exit 1; }
  log_debug "Target user=$TARGET_USER home=$TARGET_HOME group=$TARGET_GROUP"
}


# Hash di un albero senza dereferenziare link. I record NUL separano i nomi
# anche in presenza di spazi e newline. Il profilo EFI omette i metadati che
# FAT ricava dal mount; nome, tipo, struttura e byte restano verificati.
backup_tree_digest() {
  local root="$1" profile="${2:-posix}" node relative kind metadata value result
  [[ -e "$root" || -L "$root" ]] || return 1
  result="$(
    set -o pipefail
    find -P "$root" -print0 | LC_ALL=C sort -z |
      while IFS= read -r -d '' node; do
        relative="${node#"$root"}"
        metadata=
        case "$profile" in
          posix) metadata="$(stat -c '%f:%u:%g' -- "$node")" || exit 1 ;;
          efi) ;;
          *) exit 1 ;;
        esac
        if [[ -L "$node" ]]; then
          [[ "$profile" != efi ]] || exit 1
          kind="link"
          value="$(readlink -z -- "$node" | sha256sum)" || exit 1
        elif [[ -f "$node" ]]; then
          kind="file"
          value="$(sha256sum < "$node")" || exit 1
        elif [[ -d "$node" ]]; then
          kind="directory"
          value=
        else
          exit 1
        fi
        printf '%s\0%s\0%s\0%s\0' "$relative" "$kind" "$metadata" "${value%% *}" || exit 1
      done | sha256sum
  )" || return 1
  printf '%s\n' "${result%% *}"
}


backup_profile() {
  case "$1" in
    /boot/efi/EFI/ubuntu|/boot/efi/EFI/ubuntu/*) printf 'efi\n' ;;
    *) printf 'posix\n' ;;
  esac
}


backup_receipt_path() {
  local key
  key="$(printf '%s' "$2" | sha256sum)" || return 1
  printf '%s/.integrity/%s\n' "$1" "${key%% *}"
}


backup_manifest_digest() {
  local manifest="$1" dir manifest_hash receipts_hash digest
  dir="${manifest%/*}"
  [[ -f "$manifest" && ! -L "$manifest" && -d "$dir/.integrity" && ! -L "$dir/.integrity" ]] || return 1
  manifest_hash="$(sha256sum < "$manifest")" || return 1
  receipts_hash="$(backup_tree_digest "$dir/.integrity")" || return 1
  digest="$(printf '%s\0%s\0' "${manifest_hash%% *}" "$receipts_hash" | sha256sum)" || return 1
  printf '%s\n' "${digest%% *}"
}


backup_manifest_valid() {
  local manifest="$1" recorded actual
  [[ -f "$manifest" && ! -L "$manifest" && -f "$manifest.sha256" && ! -L "$manifest.sha256" ]] || return 1
  recorded="$(cat -- "$manifest.sha256")" || return 1
  actual="$(backup_manifest_digest "$manifest")" || return 1
  [[ "$recorded" =~ ^[0-9a-f]{64}$ && "$recorded" == "${actual%% *}" ]]
}


backup_entry_digest() {
  local dir="$1" path="$2" copy="$3" state="$4"
  local receipt recorded_path recorded_state digest identity extra profile current
  receipt="$(backup_receipt_path "$dir" "$path")" || return 1
  [[ -d "$dir/.integrity" && ! -L "$dir/.integrity" && -f "$receipt" && ! -L "$receipt" ]] || return 1
  IFS=$'\t' read -r recorded_path recorded_state digest identity extra < "$receipt" || return 1
  [[ "$recorded_path" == "$path" && "$recorded_state" == "$state" && -z "$extra" ]] || return 1
  profile="$(backup_profile "$path")"
  if [[ "$profile" == efi ]]; then
    boot_esp_backup_matches "$dir" || return 1
    current="$(cat -- "$dir/esp.partuuid")" || return 1
    [[ "$identity" == "$current" ]] || return 1
  else
    [[ "$identity" == - ]] || return 1
  fi
  case "$state" in
    absent)
      [[ "$digest" == - && ! -e "$copy" && ! -L "$copy" ]] || return 1 ;;
    present)
      [[ "$digest" =~ ^[0-9a-f]{64}$ ]] || return 1
      [[ "$(realpath -m -- "$(dirname -- "$copy")")" == "$(realpath -ms -- "$(dirname -- "$copy")")" ]] || return 1
      current="$(backup_tree_digest "$copy" "$profile")" || return 1
      [[ "$current" == "$digest" ]] || return 1 ;;
    *) return 1 ;;
  esac
  printf '%s\n' "$digest"
}


backup_verify_copy() {
  local original="$1" copy="$2" profile="$3" expected actual
  expected="$(backup_tree_digest "$original" "$profile")" || return 1
  actual="$(backup_tree_digest "$copy" "$profile")" || return 1
  [[ "$expected" == "$actual" ]] || return 1
  printf '%s\n' "$expected"
}


backup_file() {
  local src="$1" dst state created_copy=0 saved stage
  local profile digest=- identity=- receipt="" seal
  [[ "$src" == /* && "$src" != *$'\t'* && "$src" != *$'\n'* &&
     "$src" != *'/../'* && "$src" != */.. && "$src" != *'/./'* && "$src" != */. ]] || return 1
  dst="$BACKUP_DIR$src"
  if (( ! DRY_RUN )); then
    [[ -f "$MANIFEST" && ! -L "$MANIFEST" ]] || { err "Manifest non utilizzabile per il backup."; return 1; }
    if [[ -s "$MANIFEST" || -e "$MANIFEST.sha256" || -L "$MANIFEST.sha256" ]]; then
      backup_manifest_valid "$MANIFEST" || { err "Integrità del manifest non verificata."; return 1; }
    fi
    if [[ -n "${BACKUP_MAP[$src]+x}" ]]; then
      state=present
      [[ "${BACKUP_MAP[$src]}" == __ABSENT__ ]] && state=absent
      backup_entry_digest "$BACKUP_DIR" "$src" "$dst" "$state" >/dev/null ||
        { err "Il backup precedente di $src non supera la verifica."; return 1; }
      return 0
    fi
    profile="$(backup_profile "$src")"
    if [[ "$profile" == efi ]]; then
      boot_esp_backup_matches "$BACKUP_DIR" || return 1
      identity="$(cat -- "$BACKUP_DIR/esp.partuuid")" || return 1
    fi
    receipt="$(backup_receipt_path "$BACKUP_DIR" "$src")" || return 1
    [[ ! -L "$BACKUP_DIR/.integrity" && ! -e "$receipt" && ! -L "$receipt" ]] || return 1
    mkdir -p -- "$BACKUP_DIR/.integrity" || return 1
  elif [[ -n "${BACKUP_MAP[$src]+x}" ]]; then
    return 0
  fi
  # Non mescolare snapshot di un albero e dei suoi discendenti: cp -a su una
  # directory backup già creata anniderebbe la copia, invalidando il rollback.
  # Ferma l'operazione prima di qualsiasi scrittura; una nuova sessione permette
  # di acquisire uno snapshot coerente con la granularità richiesta.
  for saved in "${!BACKUP_MAP[@]}"; do
    if [[ "${src%/}" == "${saved%/}/"* || "${saved%/}" == "${src%/}/"* ]]; then
      err "Backup sovrapposti ($src e $saved): operazione annullata per preservare lo snapshot originale. Avvia una nuova sessione per questa operazione."
      return 1
    fi
  done
  if [[ -e "$src" || -L "$src" ]]; then
    state="present"
    if (( DRY_RUN )); then
      info "Backup previsto: $src -> $dst"
    else
      mkdir -p "$(dirname "$dst")" || { err "Impossibile creare directory backup per $src"; return 1; }
      if [[ -e "$dst" || -L "$dst" ]]; then
        err "Destinazione backup già esistente senza registrazione: $dst. Avvia una nuova sessione."
        return 1
      fi
      stage="$(mktemp -d "$(dirname "$dst")/.ubuntu-recovery-backup.XXXXXX")" || return 1
      if ! cp -a -- "$src" "$stage/item"; then
        rm -rf -- "$stage" || warn "Copia parziale conservata in $stage; non registrata nel manifest."
        err "Backup FALLITO: $src -> $dst. Modifica annullata."
        return 1
      fi
      if ! digest="$(backup_verify_copy "$src" "$stage/item" "$profile")"; then
        rm -rf -- "$stage"
        err "Contenuti del backup di $src diversi o non verificabili."
        return 1
      fi
      if ! mv -T -- "$stage/item" "$dst"; then
        rm -rf -- "$stage" || warn "Staging backup non eliminato: $stage"
        err "Pubblicazione backup fallita: $dst. Modifica annullata."
        return 1
      fi
      rmdir -- "$stage" 2>/dev/null || warn "Directory staging backup non eliminata: $stage"
      created_copy=1
    fi
  else
    state="absent"
  fi


  # Il manifest è la fonte di verità del rollback: non consideriamo acquisito
  # un backup finché la relativa voce non è stata registrata con successo.
  if (( ! DRY_RUN )) && ! printf '%s\t%s\t%s\t%s\n' "$src" "$state" "$digest" "$identity" > "$receipt"; then
    (( created_copy )) && rm -rf -- "$dst"
    err "Scrittura della prova di integrità fallita."
    return 1
  fi
  if ! printf '%s\t%s\t%s\n' "$src" "$dst" "$state" >> "$MANIFEST"; then
    (( created_copy )) && rm -rf -- "$dst" 2>/dev/null || true
    [[ -z "$receipt" ]] || rm -f -- "$receipt"
    err "Impossibile aggiornare manifest backup; eventuale copia appena creata è stata rimossa."
    return 1
  fi


  if (( ! DRY_RUN )); then
    [[ ! -L "$MANIFEST.sha256" ]] || return 1
    seal="$(backup_manifest_digest "$MANIFEST")" || return 1
    if ! printf '%s\n' "${seal%% *}" > "$MANIFEST.sha256"; then
      err "Scrittura del sigillo del manifest fallita. Backup lasciato per ispezione."
      return 1
    fi
  fi

  if [[ "$state" == "present" ]]; then
    BACKUP_MAP["$src"]="$dst"
    (( DRY_RUN )) || log_debug "[BACKUP] $src -> $dst"
  else
    BACKUP_MAP["$src"]="__ABSENT__"
    log_debug "[BACKUP] $src non esisteva"
  fi
}




backup_glob() {
  local pattern="$1" f rc=0
  shopt -s nullglob
  for f in $pattern; do backup_file "$f" || rc=1; done
  shopt -u nullglob
  return "$rc"
}




show_file_diff() {
  local path old
  path="$1"
  old="${BACKUP_MAP[$path]:-}"
  say "--- DIFF: $path ---"
  if [[ "$old" == "__ABSENT__" ]]; then
    diff -u /dev/null "$path" 2>/dev/null || true
  elif [[ -n "$old" && -e "$old" ]]; then
    diff -u "$old" "$path" 2>/dev/null || true
  else
    say "(diff non disponibile)"
  fi
  say "--- FINE DIFF ---"
}


safe_replace_existing_file() {
  local path="$1" source="$2" stage parent want_meta got_meta
  [[ -L "$path" ]] && { err "Rifiuto modifica automatica di symlink: $path"; return 1; }
  [[ -f "$path" ]] || { err "File regolare atteso ma non trovato: $path"; return 1; }
  parent="$(dirname "$path")"
  stage="$(mktemp "$parent/.ubuntu-recovery-write.XXXXXX")" || return 1


  # Preserva prima tutti gli attributi possibili. Se cp non riesce, il fallback
  # minimo (mode/UID/GID) deve riuscire interamente: mai proseguire in silenzio
  # con un file avente proprietario o permessi diversi dall'originale.
  if ! cp --attributes-only --preserve=all -- "$path" "$stage" 2>/dev/null; then
    if ! chmod --reference="$path" "$stage" 2>/dev/null || ! chown --reference="$path" "$stage" 2>/dev/null; then
      rm -f -- "$stage"
      err "Impossibile preservare mode/UID/GID durante la scrittura sicura: $path"
      return 1
    fi
  fi
  want_meta="$(stat -c '%a:%u:%g' -- "$path" 2>/dev/null)" || { rm -f -- "$stage"; return 1; }
  got_meta="$(stat -c '%a:%u:%g' -- "$stage" 2>/dev/null)" || { rm -f -- "$stage"; return 1; }
  if [[ "$got_meta" != "$want_meta" ]]; then
    rm -f -- "$stage"
    err "Verifica attributi fallita durante la scrittura sicura: $path (attesi $want_meta, ottenuti $got_meta)"
    return 1
  fi
  if ! cat "$source" > "$stage"; then rm -f -- "$stage"; return 1; fi
  if ! mv -f -- "$stage" "$path"; then rm -f -- "$stage"; return 1; fi
  return 0
}


# Il processo che crea e pubblica il file nella home usa i permessi dell'utente.
publish_user_file() {
  local path="$1" mode="$2"
  runuser -u "$TARGET_USER" -g "$TARGET_GROUP" -- bash -c '
    set -e
    path="$1"; mode="$2"
    umask 077
    stage="$(mktemp -- "${path%/*}/.ubuntu-recovery-write.XXXXXX")"
    cleanup() { rm -f -- "$stage"; }
    trap cleanup EXIT
    cat > "$stage"
    chmod "$mode" "$stage"
    mv -T -- "$stage" "$path"
  ' ubuntu-recovery "$path" "$mode"
}


write_text_file() {
  local path="$1" mode="$2" owner="$3" content="$4" tmp stage parent
  [[ -L "$path" ]] && { err "Rifiuto scrittura automatica su symlink: $path"; return 1; }
  if [[ -n "${TARGET_HOME:-}" && "$path" == "$TARGET_HOME/.dmrc" ]]; then
    home_session_parent_safe "$path" || { err "Percorso home tramite symlink: modifica della sessione bloccata."; return 1; }
  fi
  backup_file "$path" || return 1
  if (( DRY_RUN )); then
    say "[DRY-RUN][FILE] Scriverei $path (mode=$mode owner=$owner):"; printf '%s\n' "$content"
    log_debug "[DRY-RUN FILE] path=$path mode=$mode owner=$owner content=$(printf %q "$content")"; return 0
  fi
  if [[ -n "${TARGET_HOME:-}" && "$path" == "$TARGET_HOME/.dmrc" ]]; then
    if ! printf '%s\n' "$content" | publish_user_file "$path" "$mode"; then
      err "Scrittura della preferenza di sessione fallita: $path"
      return 1
    fi
    CHANGE_COUNT=$((CHANGE_COUNT+1)); log_change "FILE WRITE: $path mode=$mode owner=$owner"
    return 0
  fi
  tmp="$(mktemp)" || return 1; printf '%s\n' "$content" > "$tmp" || { rm -f "$tmp"; return 1; }
  parent="$(dirname "$path")"; mkdir -p "$parent" || { rm -f "$tmp"; return 1; }
  stage="$(mktemp "$parent/.ubuntu-recovery-write.XXXXXX")" || { rm -f "$tmp"; return 1; }
  if ! install -m "$mode" -o "${owner%%:*}" -g "${owner##*:}" "$tmp" "$stage"; then rm -f "$tmp" "$stage"; err "Preparazione scrittura fallita: $path"; return 1; fi
  rm -f "$tmp"
  if ! mv -f -- "$stage" "$path"; then rm -f "$stage"; err "Scrittura atomica fallita: $path"; return 1; fi
  CHANGE_COUNT=$((CHANGE_COUNT+1)); log_change "FILE WRITE: $path mode=$mode owner=$owner"; show_file_diff "$path" | tee -a "$DEBUG_LOG" >/dev/null
}






modify_file_with_awk() {
  local path="$1" program="$2" tmp
  [[ -e "$path" ]] || { warn "File non trovato: $path"; return 1; }
  [[ -L "$path" ]] && { err "Rifiuto modifica automatica di symlink: $path"; return 1; }
  backup_file "$path" || return 1
  tmp="$(mktemp)" || return 1
  awk "$program" "$path" > "$tmp" || { rm -f "$tmp"; return 1; }
  if cmp -s "$path" "$tmp"; then rm -f "$tmp"; info "Nessuna modifica necessaria: $path"; return 0; fi
  if (( DRY_RUN )); then say "[DRY-RUN][DIFF] $path"; diff -u "$path" "$tmp" || true; rm -f "$tmp"; return 0; fi
  if ! safe_replace_existing_file "$path" "$tmp"; then rm -f "$tmp"; err "Modifica atomica fallita: $path"; return 1; fi
  rm -f "$tmp"; CHANGE_COUNT=$((CHANGE_COUNT+1)); log_change "FILE MODIFY: $path"; show_file_diff "$path" | tee -a "$DEBUG_LOG" >/dev/null
}






set_state() {
  local key="$1" status="$2" reason="$3"
  STATE["$key"]="$status"
  STATE_REASON["$key"]="$reason"
}


add_recommend() {
  local action="$1" x
  for x in "${RECOMMEND_ACTIONS[@]:-}"; do [[ "$x" == "$action" ]] && return 0; done
  RECOMMEND_ACTIONS+=("$action")
}


status_label() {
  case "$1" in
    OK) printf '%s[OK]%s' "$C_GREEN" "$C_RESET" ;;
    WARN) printf '%s[ATTENZIONE]%s' "$C_YELLOW" "$C_RESET" ;;
    ERROR) printf '%s[ERRORE]%s' "$C_RED" "$C_RESET" ;;
    CRITICAL) printf '%s[CRITICO]%s' "$C_RED$C_BOLD" "$C_RESET" ;;
    INFO) printf '%s[INFO]%s' "$C_CYAN" "$C_RESET" ;;
    *) printf '[?]' ;;
  esac
}


os_release_value() {
  local key="$1" raw
  [[ -r /etc/os-release ]] || return 1
  raw="$(sed -n -E "s/^${key}=//p" /etc/os-release | head -n 1)"
  [[ -n "$raw" ]] || return 1
  raw="${raw#\"}"; raw="${raw%\"}"
  raw="${raw#\'}"; raw="${raw%\'}"
  printf '%s\n' "$raw"
}


os_preflight() {
  local id="" like="" missing=() c
  id="$(os_release_value ID 2>/dev/null || true)"
  like="$(os_release_value ID_LIKE 2>/dev/null || true)"
  for c in bash awk sed grep dpkg dpkg-query apt-get apt-cache systemctl findmnt mount cp mv rm install mktemp readlink blkid find tac getent diff cmp tee tail sort cut paste basename dirname chmod chown stat sha256sum realpath; do
    command -v "$c" >/dev/null 2>&1 || missing+=("$c")
  done
  if ((${#missing[@]})); then crit "Comandi essenziali mancanti: ${missing[*]}. Operazioni di riparazione non sicure."; return 1; fi
  if [[ "$id" != "ubuntu" ]]; then
    crit "Sistema non Ubuntu (ID=${id:-?}, ID_LIKE=${like:-?}). Le distro derivate non sono abilitate alle riparazioni automatiche del toolkit."
    return 1
  fi
  command -v lspci >/dev/null 2>&1 || info "lspci non disponibile: diagnosi GPU hardware-aware limitata."
  [[ -d /run/systemd/system ]] || warn "systemd non sembra pienamente operativo: diagnosi runtime potenzialmente incomplete."
  (( TRANSIENT_STORAGE )) && warn "Log/backup DRY-RUN in /tmp perché /var non è scrivibile; verranno persi al reboot."
  return 0
}






dpkg_audit_has_issues() {
  local audit rc
  audit="$(LC_ALL=C dpkg --audit 2>&1)"; rc=$?
  (( rc != 0 )) || [[ -n "$audit" ]]
}


dm_runtime_state() { systemctl is-active display-manager 2>/dev/null || true; }


dm_is_healthy() {
  local dm="$1" state
  state="$(dm_runtime_state)"
  case "$dm" in
    lightdm) pkg_installed lightdm || return 1 ;;
    gdm3|gdm) pkg_installed gdm3 || return 1 ;;
    *) return 1 ;;
  esac
  (( IN_RECOVERY )) && return 0
  [[ "$state" == "active" ]]
}


ubuntu_core_missing() {
  local p
  for p in ubuntu-session gnome-shell; do pkg_installed "$p" || printf '%s\n' "$p"; done
}


ubuntu_optional_missing() {
  local p
  for p in gnome-control-center ubuntu-settings yaru-theme-gtk yaru-theme-icon; do pkg_installed "$p" || printf '%s\n' "$p"; done
}


default_session_matches() {
  local session="$1" dmrc_cur effective_user dm accounts session_type=""
  dmrc_cur="$(dmrc_session 2>/dev/null || true)"
  [[ "$dmrc_cur" == "$session" ]] || return 1
  dm="$(current_dm)"
  if [[ "$dm" == "lightdm" ]]; then
    effective_user="$(lightdm_effective_value user-session 2>/dev/null || true)"
    [[ -z "$effective_user" || "$effective_user" == "$session" ]] || return 1
  fi
  accounts="/var/lib/AccountsService/users/${TARGET_USER:-}"
  if [[ -n "${TARGET_USER:-}" && -f "$accounts" && ( "$dm" == lightdm || "$dm" == gdm3 || "$dm" == gdm ) ]]; then
    session_type="$(session_type_for_name "$session" 2>/dev/null || true)"
    awk -F= -v wanted="$session" -v wanted_type="$session_type" '
      /^[[:space:]]*(XSession|Session)=/ {
        value=$2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
        if (value != wanted) bad=1
      }
      /^[[:space:]]*SessionType=/ {
        value=$2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
        if (wanted_type != "" && value != wanted_type) bad=1
      }
      END { exit bad }
    ' "$accounts" || return 1
  fi
  return 0
}




amd_gpu_inventory() {
  command -v lspci >/dev/null 2>&1 || return 1
  lspci -k 2>/dev/null | awk '
    BEGIN { IGNORECASE=1; amd=0; driver="" }
    function flush() {
      if (amd) print (driver != "" ? driver : "<none>")
      amd=0; driver=""
    }
    /^([[:xdigit:]]{4}:)?[[:xdigit:]]{2}:[[:xdigit:]]{2}\.[[:xdigit:]][[:space:]]/ {
      flush()
      if ($0 ~ /VGA compatible controller|3D controller|Display controller/)
        amd=($0 ~ /AMD|ATI/)
      next
    }
    amd && /Kernel driver in use:/ { driver=$5 }
    END { flush() }'
}


amd_drivers_in_use() {
  amd_gpu_inventory 2>/dev/null | grep -vx '<none>' | sort -u
}


amd_driver_in_use() {
  amd_drivers_in_use | head -n 1
}


can_auto_repair_radeon() {
  local inventory total missing non_amdgpu
  inventory="$(amd_gpu_inventory 2>/dev/null || true)"
  [[ -n "$inventory" ]] || return 1
  total="$(grep -c . <<<"$inventory")"
  missing="$(grep -c '^<none>$' <<<"$inventory" || true)"
  non_amdgpu="$(grep -vc '^amdgpu$' <<<"$inventory" || true)"
  (( total > 0 && missing == 0 && non_amdgpu == 0 ))
}


fstab_source_is_local_block() {
  local src="$1"
  case "$src" in
    UUID=*|LABEL=*|PARTUUID=*|PARTLABEL=*|/dev/*) return 0 ;;
    *) return 1 ;;
  esac
}


fstab_fstype_is_network_or_pseudo() {
  local fs="${1,,}" opts=",${2,,},"
  [[ "$opts" == *,_netdev,* || "$opts" == *,bind,* || "$opts" == *,rbind,* ]] && return 0
  case "$fs" in
    nfs|nfs4|cifs|smb3|sshfs|fuse.sshfs|9p|davfs|davfs2|glusterfs|ceph|afs|autofs|none|bind|tmpfs|ramfs|overlay|proc|sysfs|devtmpfs) return 0 ;;
  esac
  return 1
}


fstab_entry_is_auto_safe() {
  local src="$1" mnt="$2" fstype="$3" opts="$4"
  [[ "$mnt" == /media/* || "$mnt" == /run/media/* ]] || return 1
  fstab_source_is_local_block "$src" || return 1
  fstab_fstype_is_network_or_pseudo "$fstype" "$opts" && return 1
  return 0
}


fstab_mount_is_auto_safe() {
  local mnt="$1"
  [[ "$mnt" == /media/* || "$mnt" == /run/media/* ]]
}


fstab_timeout_option() {
  local opts="$1" o
  IFS=',' read -ra _opts <<< "$opts"
  for o in "${_opts[@]}"; do
    [[ "$o" == x-systemd.device-timeout=* ]] && { printf '%s\n' "${o#*=}"; return 0; }
  done
  return 1
}


root_directory_health() {
  local owner group mode perm
  owner="$(stat -c '%U' / 2>/dev/null)" || return 2
  group="$(stat -c '%G' / 2>/dev/null)" || return 2
  mode="$(stat -c '%a' / 2>/dev/null)" || return 2
  [[ "$mode" =~ ^[0-7]{3,4}$ ]] || return 2
  perm=$((8#$mode))
  [[ "$owner" == root && "$group" == root ]] || return 1
  (( (perm & 8#022) == 0 )) || return 1
  return 0
}


uuidd_namespace_issue() {
  command -v systemctl >/dev/null 2>&1 || return 1
  systemctl cat uuidd.service >/dev/null 2>&1 || return 1
  [[ "$(systemctl is-failed uuidd.service 2>/dev/null || true)" == failed ]] || return 1
  [[ ! -e /var/lib/libuuid ]] || return 1
  # Consuma tutto l'output: grep -q può chiudere la pipe prima che
  # systemctl abbia finito, generando SIGPIPE e un falso negativo con pipefail.
  systemctl show uuidd.service -p ExecMainStatus --value 2>/dev/null | grep -x '226' >/dev/null || return 1
  systemctl cat uuidd.service 2>/dev/null | grep -E '^ReadWritePaths=.*/var/lib/libuuid/?([[:space:]]|$)' >/dev/null || return 1
  return 0
}




logrotate_cloud_init_obsolete_candidate() {
  local old=/etc/logrotate.d/cloud-init base=/etc/logrotate.d/cloud-init-base old_conf base_conf
  command -v logrotate >/dev/null 2>&1 || return 1
  pkg_installed cloud-init || return 1
  pkg_installed cloud-init-base || return 1
  [[ -f "$old" && ! -L "$old" && -f "$base" && ! -L "$base" ]] || return 1
  old_conf="$(dpkg-query -W -f='${Conffiles}\n' cloud-init 2>/dev/null | grep -F ' /etc/logrotate.d/cloud-init ' | head -n1 || true)"
  base_conf="$(dpkg-query -W -f='${Conffiles}\n' cloud-init-base 2>/dev/null | grep -F ' /etc/logrotate.d/cloud-init-base ' | head -n1 || true)"
  [[ -n "$old_conf" && "$old_conf" == *' obsolete'* ]] || return 1
  [[ -n "$base_conf" && "$base_conf" != *' obsolete'* ]] || return 1
  cmp -s -- "$old" "$base" || return 1
  return 0
}


logrotate_cloud_init_duplicate_issue() {
  local out rc failed
  # Fail closed: una configurazione rotta da sola non autorizza la rimozione.
  command -v systemctl >/dev/null 2>&1 || return 1
  failed="$(systemctl is-failed logrotate.service 2>/dev/null)" || :
  [[ "$failed" == failed ]] || return 1
  logrotate_cloud_init_obsolete_candidate || return 1
  out="$(LC_ALL=C logrotate -d /etc/logrotate.conf 2>&1)"; rc=$?
  log_debug "[LOGROTATE CHECK] rc=$rc output=$(printf %q "$out")"
  (( rc != 0 )) || return 1
  grep -Eq 'duplicate log entry for /var/log/cloud-init(\*|-output)?\.log([[:space:]]|$)' <<<"$out" || return 1
  grep -Fq 'cloud-init-base' <<<"$out" || return 1
  return 0
}


logrotate_cloud_init_diagnosis() {
  local failed=""
  title "LOGROTATE / CLOUD-INIT"
  command -v logrotate >/dev/null 2>&1 || { diag_warn "logrotate non disponibile."; return 1; }
  failed="$(systemctl is-failed logrotate.service 2>/dev/null || true)"
  if logrotate_cloud_init_duplicate_issue; then
    diag_warn "Duplicato cloud-init confermato: /etc/logrotate.d/cloud-init è obsolete, identico a cloud-init-base e causa 'duplicate log entry'."
    info "Correzione guidata disponibile: backup del solo file obsolete, rimozione e verifica logrotate."
    return 1
  fi
  if [[ "$failed" == failed ]]; then
    diag_warn "logrotate.service è failed, ma il caso cloud-init obsolete/identico NON è confermato: nessuna rimozione automatica consentita."
    journalctl -b -u logrotate.service --no-pager -n 20 2>/dev/null || true
    return 1
  fi
  if LC_ALL=C logrotate -d /etc/logrotate.conf >/dev/null 2>&1; then
    ok "Configurazione logrotate verificata; nessun duplicato cloud-init gestibile rilevato."
    return 0
  fi
  diag_warn "logrotate -d segnala errori non riconducibili con certezza al caso cloud-init obsolete: revisione manuale."
  return 1
}


repair_logrotate_cloud_init_duplicate() {
  local old=/etc/logrotate.d/cloud-init base=/etc/logrotate.d/cloud-init-base tmp rc
  title "RIPARAZIONE LOGROTATE / CLOUD-INIT"
  if ! logrotate_cloud_init_duplicate_issue; then
    info "Il caso esatto cloud-init obsolete + duplicato identico non è presente: nessun file viene rimosso."
    return 0
  fi
  say "Caso confermato:"
  say " - obsolete: $old"
  say " - attivo:   $base"
  say " - contenuto: identico"
  confirm "Rimuovere SOLO il conffile obsolete dopo averne creato il backup?" "N" || { action_cancel; return $?; }
  backup_file "$old" || return 1
  logrotate_cloud_init_duplicate_issue || { err "Le condizioni esatte sono cambiate dopo il backup: rimozione annullata."; return 1; }
  if (( DRY_RUN )); then
    say "[DRY-RUN] rm -f -- $old"
    info "[DRY-RUN] Verificherei poi logrotate -d e, se systemd è disponibile, reset-failed + start di logrotate.service."
    return 0
  fi
  if ! rm -f -- "$old"; then
    err "Impossibile rimuovere il conffile obsolete: $old"
    return 1
  fi
  CHANGE_COUNT=$((CHANGE_COUNT+1)); log_change "FILE REMOVE (obsolete cloud-init): $old"
  [[ ! -e "$old" && ! -L "$old" && -f "$base" ]] || { err "Verifica post-rimozione fallita per $old"; return 1; }


  tmp="$(mktemp)" || return 1
  LC_ALL=C logrotate -d /etc/logrotate.conf >"$tmp" 2>&1; rc=$?
  cat "$tmp" >> "$DEBUG_LOG"
  if (( rc != 0 )); then
    err "Il duplicato obsolete è stato rimosso, ma logrotate -d segnala ancora un altro errore. Non ripristino il duplicato noto; backup disponibile in $BACKUP_DIR."
    tail -20 "$tmp" || true
    rm -f -- "$tmp"
    return 1
  fi
  rm -f -- "$tmp"


  if command -v systemctl >/dev/null 2>&1 && systemctl cat logrotate.service >/dev/null 2>&1; then
    run_cmd systemctl reset-failed logrotate.service || true
    if ! run_cmd systemctl start logrotate.service; then
      err "Configurazione logrotate valida, ma logrotate.service non è terminato correttamente. Il file obsolete resta rimosso; controllare journal."
      return 1
    fi
    if [[ "$(systemctl is-failed logrotate.service 2>/dev/null || true)" == failed ]]; then
      err "logrotate.service risulta ancora failed dopo il test. Il duplicato obsolete resta rimosso; controllare journal."
      return 1
    fi
    if [[ ! "$(systemctl show logrotate.service -p ExecMainCode --value 2>/dev/null)" =~ ^(1|exited)$ || "$(systemctl show logrotate.service -p ExecMainStatus --value 2>/dev/null)" != 0 || "$(systemctl show logrotate.service -p Result --value 2>/dev/null)" != success ]]; then
      err "logrotate.service non conferma Result=success, ExecMainCode=1/exited ed ExecMainStatus=0: risultato non validato."
      return 1
    fi
  else
    warn "Impossibile verificare l'esito systemd di logrotate.service; la configurazione logrotate -d è valida, ma la riparazione non è certificata."
    return 1
  fi
  ok "Duplicato cloud-init obsolete rimosso e configurazione logrotate verificata."
}


analyze_system() {
  local verbose="${1:-1}" audit="" audit_rc=0 dm dm_active pam_bad pam_comments pam_test=0 gpu_repairable gpu_manual fstab_bad dock_path="" root_avail default_target modules_state recent_drm="" auto_user="" core_missing
  local root_owner root_group root_mode root_health_rc uuidd_failed logrotate_failed
  local diag_warn_before diag_error_before
  STATE=(); STATE_REASON=(); RECOMMEND_ACTIONS=()
  detect_recovery_mode


  audit="$(LC_ALL=C dpkg --audit 2>&1)"; audit_rc=$?
  if (( audit_rc != 0 )); then
    set_state packages ERROR "dpkg --audit fallito (exit=$audit_rc): stato non verificabile; nessuna riparazione automatica dei pacchetti"
    log_debug "[DPKG AUDIT FAILED] $audit"
  elif [[ -n "$audit" ]]; then set_state packages ERROR "dpkg segnala pacchetti non completamente configurati"; add_recommend packages
  else set_state packages OK "database dpkg senza anomalie segnalate"; fi


  core_missing="$(ubuntu_core_missing)"
  local flavor
  flavor="$(desktop_flavor_hint 2>/dev/null || true)"
  if [[ -z "$core_missing" ]]; then
    if pkg_installed ubuntu-desktop; then set_state ubuntu_desktop OK "componenti core Ubuntu/GNOME installati; metapacchetto ubuntu-desktop presente"
    else set_state ubuntu_desktop WARN "GNOME/Ubuntu core presente; metapacchetto ubuntu-desktop assente (non è di per sé un guasto)"; fi
  elif [[ -n "$flavor" ]] && ! pkg_installed ubuntu-desktop && ! pkg_installed ubuntu-session; then
    set_state ubuntu_desktop INFO "altro flavor Ubuntu rilevato ($flavor); Ubuntu Session non è installata e non viene aggiunta automaticamente, anche se gnome-shell fosse presente per altri motivi"
  else
    set_state ubuntu_desktop ERROR "componenti core mancanti: $(tr '\n' ' ' <<<"$core_missing")"; add_recommend ubuntu
  fi


  if ubuntu_session_exists; then set_state ubuntu_session OK "ubuntu.desktop disponibile"
  elif [[ -n "$flavor" ]] && ! pkg_installed ubuntu-session; then set_state ubuntu_session INFO "sessione Ubuntu GNOME non installata; flavor rilevato: $flavor"
  else set_state ubuntu_session ERROR "sessione ubuntu.desktop non trovata"; add_recommend ubuntu; fi
  dock_path="$(ubuntu_dock_path 2>/dev/null || true)"
  if [[ -n "$dock_path" ]]; then set_state ubuntu_dock OK "estensione Ubuntu Dock trovata: $dock_path"
  elif [[ -n "$flavor" ]] && ! pkg_installed ubuntu-desktop && ! pkg_installed ubuntu-session; then set_state ubuntu_dock INFO "Ubuntu Dock non richiesto dal flavor $flavor"
  else set_state ubuntu_dock ERROR "estensione ubuntu-dock@ubuntu.com non trovata"; add_recommend ubuntu; fi


  dm="$(current_dm)"; dm_active="$(dm_runtime_state)"
  if dm_sources_mismatch; then
    set_state display_manager WARN "fonti DM incoerenti: /etc/X11=$(dm_from_file 2>/dev/null || echo '?'), systemd=$(dm_from_service_link 2>/dev/null || echo '?'); nessuna correzione automatica"
  elif (( IN_RECOVERY )); then
    set_state display_manager INFO "recovery mode: $dm; stato runtime non usato come errore"
  elif [[ "$dm" == lightdm || "$dm" == gdm3 || "$dm" == gdm ]]; then
    if dm_is_healthy "$dm"; then set_state display_manager OK "$dm attivo e pacchetto principale presente"
    else set_state display_manager ERROR "$dm configurato ma non risulta sano/attivo (stato: ${dm_active:-sconosciuto})"; add_recommend dm; fi
  elif [[ "$dm_active" == "active" ]]; then
    set_state display_manager INFO "display manager '$dm' attivo ma non gestito automaticamente dal toolkit (es. SDDM): nessuna modifica"
  else
    set_state display_manager WARN "display manager '$dm' non gestito e stato runtime ${dm_active:-sconosciuto}; diagnosi manuale"
  fi


  pam_bad="$(active_pam_anomalies)"; pam_comments="$(commented_pam_anomalies)"
  if [[ "$(passwd -S "$TARGET_USER" 2>/dev/null | awk '{print $2}')" == "L" ]]; then
    set_state pam ERROR "account $TARGET_USER bloccato"; add_recommend pam
  elif [[ -n "$pam_bad" ]]; then
    set_state pam ERROR "righe PAM incompatibili ATTIVE rilevate"; add_recommend pam
  else
    su "$TARGET_USER" -s /bin/bash -c 'true' >/dev/null 2>&1 && pam_test=1
    if (( pam_test )); then
      [[ -n "$pam_comments" ]] && set_state pam OK "test su riuscito (non equivale a login grafico/password); vecchie righe problematiche solo commentate" || set_state pam OK "test su riuscito (non equivale a login grafico/password)"
    else
      set_state pam ERROR "test account/session PAM con su fallito"; add_recommend pam
    fi
  fi


  gpu_repairable="$(repairable_radeon_settings)"; gpu_manual="$(manual_gpu_settings)"; modules_state="$(systemctl is-failed systemd-modules-load.service 2>/dev/null || true)"
  if [[ -n "$gpu_repairable" ]]; then
    if can_auto_repair_radeon; then set_state gpu ERROR "forzature Radeon confliggenti rilevate mentre il kernel usa amdgpu"; add_recommend gpu
    else set_state gpu WARN "forzature Radeon rilevate ma driver/hardware non consentono una correzione automatica sicura"
    fi
  elif [[ -n "$gpu_manual" ]]; then set_state gpu WARN "parametri GPU sensibili rilevati: richiedono valutazione manuale"
  elif [[ "$modules_state" == "failed" ]]; then set_state gpu ERROR "systemd-modules-load.service in errore; diagnosi manuale richiesta"
  else
    recent_drm="$(journalctl -b --no-pager 2>/dev/null | grep -E 'Failed to reopen .*/dev/dri/card[0-9]+.*Invalid argument' | tail -1 || true)"
    if [[ -n "$recent_drm" && "$dm_active" == "active" ]]; then set_state gpu WARN "messaggio DRM non fatale presente; desktop/display manager attivo: nessuna correzione automatica"
    else set_state gpu OK "nessuna forzatura modeset/modulo nota; modules-load non fallito"; fi
  fi


  fstab_bad="$(external_fstab_without_nofail)"
  if [[ -n "$fstab_bad" ]]; then
    local auto_fstab_candidate=0 _src _mnt _fs _opts _rest
    while read -r _src _mnt _fs _opts _rest; do
      [[ ",$_opts," == *,nofail,* ]] && continue
      if fstab_entry_is_auto_safe "$_src" "$_mnt" "$_fs" "$_opts"; then auto_fstab_candidate=1; break; fi
    done < <(awk '!/^[[:space:]]*#/ && NF>=4 && ($2 ~ "^/media/" || $2 ~ "^/run/media/" || $2 ~ "^/mnt/") {print $1,$2,$3,$4}' /etc/fstab 2>/dev/null)
    if (( auto_fstab_candidate )); then
      set_state fstab WARN "mount /media locale senza nofail: correzione guidata disponibile"; add_recommend fstab
    else
      set_state fstab WARN "voci fstab senza nofail richiedono revisione manuale; nessuna modifica automatica sicura proposta"
    fi
  else
    FSTAB_DIAG_ABSENT_SAFE=0;
    # Questa chiamata serve solo a raccogliere stato per il dashboard: l'output
    # è volutamente nascosto, quindi non deve gonfiare i contatori "mostrati".
    diag_warn_before=$DIAG_WARN_COUNT; diag_error_before=$DIAG_ERROR_COUNT
    external_fstab_diagnostics >/dev/null
    DIAG_WARN_COUNT=$diag_warn_before; DIAG_ERROR_COUNT=$diag_error_before
    if (( FSTAB_DIAG_ABSENT_SAFE == 1 )); then
      set_state fstab WARN "1 mount non presente ma protetto da nofail; nessuna correzione automatica"
    elif (( FSTAB_DIAG_ABSENT_SAFE > 1 )); then
      set_state fstab WARN "$FSTAB_DIAG_ABSENT_SAFE mount non presenti ma protetti da nofail; nessuna correzione automatica"
    else
      set_state fstab OK "mount in /media e /mnt configurati in modo sicuro"
    fi
  fi


  default_target="$(systemctl get-default 2>/dev/null || true)"
  if (( IN_RECOVERY )); then set_state boot INFO "recovery mode attivo; target persistente rilevato: $default_target"
  elif [[ "$default_target" == "graphical.target" ]]; then set_state boot OK "graphical.target predefinito"
  elif any_graphical_session_exists; then set_state boot WARN "default target: $default_target con sessioni grafiche installate"; add_recommend boot
  else set_state boot INFO "default target: $default_target; nessuna sessione grafica rilevata, non imposto graphical.target automaticamente"; fi


  root_owner="$(stat -c '%U' / 2>/dev/null || echo '?')"
  root_group="$(stat -c '%G' / 2>/dev/null || echo '?')"
  root_mode="$(stat -c '%a' / 2>/dev/null || echo '?')"
  root_directory_health; root_health_rc=$?
  case "$root_health_rc" in
    0) set_state rootdir OK "/ con ownership root:root e senza scrittura per gruppo/altri (mode $root_mode)" ;;
    1) set_state rootdir ERROR "/ anomala: owner=$root_owner group=$root_group mode=$root_mode; nessuna correzione automatica" ;;
    *) set_state rootdir WARN "impossibile verificare ownership/permessi della directory /" ;;
  esac


  uuidd_failed="$(systemctl is-failed uuidd.service 2>/dev/null || true)"
  if uuidd_namespace_issue; then
    set_state uuidd WARN "uuidd fallito con 226/NAMESPACE e /var/lib/libuuid assente; riparazione manuale mirata richiesta"
  elif [[ "$uuidd_failed" == failed ]]; then
    set_state uuidd WARN "uuidd.service in stato failed per causa diversa/non confermata; controllare journal"
  elif systemctl cat uuidd.service >/dev/null 2>&1; then
    set_state uuidd OK "nessuna anomalia uuidd NAMESPACE corrente rilevata"
  else
    set_state uuidd INFO "uuidd.service non installato/non disponibile"
  fi




  logrotate_failed="$(systemctl is-failed logrotate.service 2>/dev/null || true)"
  if logrotate_cloud_init_duplicate_issue; then
    set_state logrotate WARN "duplicato cloud-init obsolete/identico confermato; correzione guidata disponibile"
    add_recommend logrotate
  elif [[ "$logrotate_failed" == failed ]]; then
    set_state logrotate WARN "logrotate.service failed per causa diversa/non confermata; nessuna rimozione automatica"
  elif command -v logrotate >/dev/null 2>&1; then
    if LC_ALL=C logrotate -d /etc/logrotate.conf >/dev/null 2>&1; then
      set_state logrotate OK "configurazione logrotate verificata senza errori"
    else
      set_state logrotate WARN "logrotate -d segnala errori non riconosciuti come caso cloud-init sicuro; revisione manuale"
    fi
  else
    set_state logrotate INFO "logrotate non installato/non disponibile"
  fi


  root_avail="$(df -Pk / 2>/dev/null | awk 'NR==2 {print $4}')"
  if [[ "$root_avail" =~ ^[0-9]+$ ]] && (( root_avail < 2097152 )); then set_state disk CRITICAL "meno di 2 GiB liberi su /"
  elif [[ "$root_avail" =~ ^[0-9]+$ ]] && (( root_avail < 5242880 )); then set_state disk WARN "meno di 5 GiB liberi su /"
  elif [[ "$root_avail" =~ ^[0-9]+$ ]]; then set_state disk OK "spazio libero su / sufficiente"
  else set_state disk WARN "spazio libero su / non determinabile: verifica manuale richiesta"; fi


  if [[ "$dm" == "lightdm" ]]; then auto_user="$(lightdm_effective_value autologin-user 2>/dev/null || true)"; fi
  [[ -n "$auto_user" ]] && set_state autologin INFO "LightDM autologin attivo per: $auto_user" || set_state autologin INFO "autologin LightDM non rilevato"
  (( verbose )) && print_dashboard
}




print_dashboard() {
  title "STATO SISTEMA"
  local key label st
  while IFS='|' read -r key label; do
    st="${STATE[$key]:-INFO}"
    case "$st" in
      WARN) DIAG_WARN_COUNT=$((DIAG_WARN_COUNT+1)) ;;
      ERROR) DIAG_ERROR_COUNT=$((DIAG_ERROR_COUNT+1)) ;;
      CRITICAL) DIAG_CRITICAL_COUNT=$((DIAG_CRITICAL_COUNT+1)) ;;
    esac
    printf '%-13s %-24s %s\n' "$(status_label "$st")" "$label" "${STATE_REASON[$key]:-non analizzato}"
  done <<'EOF'
packages|Pacchetti/dpkg
ubuntu_desktop|Ubuntu Desktop/GNOME
ubuntu_session|Sessione Ubuntu
ubuntu_dock|Ubuntu Dock
pam|PAM/Login
display_manager|Display manager
gpu|GPU/black screen
fstab|fstab/dischi esterni
boot|Boot target
rootdir|Root / ownership
uuidd|UUID daemon
logrotate|Logrotate
disk|Spazio disco
autologin|Autologin
EOF
  say
  if ((${#RECOMMEND_ACTIONS[@]} == 0)); then
    ok "Nessuna riparazione automatica necessaria in base ai controlli correnti."
  else
    say "Azioni candidate: ${RECOMMEND_ACTIONS[*]}"
  fi
  log_debug "[ANALYSIS STATE] $(declare -p STATE STATE_REASON RECOMMEND_ACTIONS 2>/dev/null)"
}


apt_fix_plan() {
  LC_ALL=C apt-get -s -f install 2>&1
}


apt_fix_has_removals() {
  apt_fix_plan | grep -Eq '^Remv[[:space:]]'
}


show_apt_fix_removals() {
  apt_fix_plan | grep -E '^Remv[[:space:]]' | head -40 || true
}


desktop_flavor_hint() {
  local p
  for p in kubuntu-desktop xubuntu-desktop lubuntu-desktop ubuntu-mate-desktop ubuntu-budgie-desktop ubuntubudgie-desktop ubuntu-unity-desktop ubuntu-cinnamon-desktop ubuntustudio-desktop edubuntu-desktop ubuntukylin-desktop; do
    pkg_installed "$p" && { printf '%s\n' "$p"; return 0; }
  done
  return 1
}


repair_packages_base() {
  local force="${1:-0}" incomplete=0 tmp rc audit
  if (( BASE_REPAIR_DONE && ! force )); then
    (( DRY_RUN )) && info "Riparazione pacchetti base già verificata/simulata in questa sessione: salto duplicato." || info "Riparazione pacchetti base già eseguita in questa sessione: salto duplicato."
    return 0
  fi
  # Un nuovo tentativo invalida il successo precedente anche se fallisce presto.
  BASE_REPAIR_DONE=0
  title "RIPARAZIONE PACCHETTI BASE"
  audit="$(LC_ALL=C dpkg --audit 2>&1)"; rc=$?
  if (( rc != 0 )); then
    err "dpkg --audit fallito (exit=$rc): stato non verificabile, riparazione automatica annullata."
    [[ -z "$audit" ]] || say "$audit"
    return 1
  fi
  tmp="$(mktemp)" || { err "Impossibile creare file temporaneo per la diagnosi APT."; return 1; }
  LC_ALL=C apt-get -s -f install >"$tmp" 2>&1; rc=$?
  if (( DRY_RUN )); then
    package_space_guard || true
    [[ -n "$audit" ]] && warn "dpkg --audit segnala configurazioni incomplete." || ok "dpkg --audit non segnala anomalie."
    if (( rc == 0 )); then
      ok "apt -f install simulato senza errori; nessuna modifica applicata."
      grep -E '^[0-9]+ .*' "$tmp" | tail -3 || true
      if grep -Eq '^Remv[[:space:]]' "$tmp"; then warn "La simulazione propone RIMOZIONI: in modalità reale richiederebbero conferma esplicita."; grep -E '^Remv[[:space:]]' "$tmp" | head -40; fi
    else warn "apt -f simulato ha restituito exit=$rc."; tail -20 "$tmp"; fi
    # Un exit 125 di APT è un errore tecnico, anche in simulazione.
    (( rc == 125 )) && rc=1
    rm -f "$tmp"; (( rc == 0 )) && BASE_REPAIR_DONE=1; return "$rc"
  fi


  if (( rc == 0 )) && grep -Eq '^Remv[[:space:]]' "$tmp"; then
    warn "Il piano APT iniziale propone rimozioni; verrà rivalutato DOPO dpkg --configure -a prima di qualsiasi apt -f reale."
    grep -E '^Remv[[:space:]]' "$tmp" | head -40
  fi
  rm -f "$tmp"
  package_space_guard || return $?
  remount_rw_if_needed || return 1
  warn "Le modifiche del gestore pacchetti non sono completamente annullabili dal rollback file del toolkit."
  if [[ -n "$audit" ]]; then run_cmd dpkg --configure -a || incomplete=1; fi
  apt_guard_removals -f install || {
    local guard_rc=$?
    warn "apt -f non eseguito: simulazione non sicura o rimozioni non autorizzate."
    (( ! incomplete )) || return 1
    return "$guard_rc"
  }
  # Una simulazione già coerente non richiede un apt -f reale a vuoto.
  # Evita di contare come modifica una riparazione che non aveva nulla da fare.
  if (( APT_PLAN_HAS_CHANGES || incomplete )) && ! run_apt_guarded -f install -y; then
    incomplete=1
    if network_ok; then
      warn "apt -f non è riuscito con gli indici correnti: provo un solo apt-get update e ritento."
      if apt_index_refresh_strict; then
        APT_REFRESH_DONE=1
        # Ricontrolla SEMPRE il piano dopo il refresh: può cambiare sia il
        # resolver sia l'insieme di eventuali rimozioni.
        if apt_guard_removals -f install; then
          if (( ! APT_PLAN_HAS_CHANGES )) || run_apt_guarded -f install -y; then incomplete=0; fi
        else
          local guard_rc=$?
          # Il primo tentativo reale è già fallito: il rifiuto del secondo
          # tentativo non deve nascondere l'errore tecnico di APT.
          (( guard_rc == 125 )) && return 1
          warn "Secondo tentativo apt -f annullato: simulazione non sicura o rimozioni non autorizzate."
        fi
      fi
    else warn "Rete/DNS non disponibile: nessun download aggiuntivo verrà tentato."; fi
  fi
  # Verifica finale sullo stato reale, invece di fidarsi soltanto degli exit
  # intermedi dei comandi del resolver.
  local final_plan final_rc
  final_plan="$(mktemp)" || { err "Impossibile creare file temporaneo per la verifica finale APT."; return 1; }
  LC_ALL=C apt-get -s -f install >"$final_plan" 2>&1; final_rc=$?
  if (( final_rc != 0 )) || dpkg_audit_has_issues || grep -Eq '^(Inst|Remv|Conf)[[:space:]]' "$final_plan"; then incomplete=1
  else incomplete=0; fi
  rm -f -- "$final_plan"
  (( incomplete )) && { warn "Riparazione pacchetti base incompleta secondo la verifica finale: controllare il debug log."; return 1; }
  BASE_REPAIR_DONE=1
  ok "Riparazione pacchetti base completata e verificata."
}






session_type_for_name() {
  local session="$1" x11=0 wayland=0
  [[ -f "/usr/share/xsessions/$session.desktop" ]] && x11=1
  [[ -f "/usr/share/wayland-sessions/$session.desktop" ]] && wayland=1
  if (( x11 && ! wayland )); then printf '%s\n' x11
  elif (( wayland && ! x11 )); then printf '%s\n' wayland
  else return 1; fi
}


accountsservice_sync_runtime_session() {
  local session="$1" session_type="${2:-}" uid object response methods property wanted changed=0
  (( DRY_RUN )) && return 0
  systemctl is-active --quiet accounts-daemon.service 2>/dev/null || return 0
  command -v busctl >/dev/null 2>&1 || { err "AccountsService attivo ma busctl non disponibile: preferenza runtime non verificabile."; return 1; }
  uid="$(id -u "$TARGET_USER" 2>/dev/null)"; [[ "$uid" =~ ^[0-9]+$ ]] || { err "UID AccountsService non verificabile."; return 1; }
  object="/org/freedesktop/Accounts/User$uid"
  response="$(LC_ALL=C busctl --system --timeout=10s call org.freedesktop.Accounts /org/freedesktop/Accounts org.freedesktop.Accounts FindUserById x "$uid" 2>>"$DEBUG_LOG")" || { err "Account D-Bus non disponibile."; return 1; }
  [[ "$response" == "o \"$object\"" ]] || { err "Risposta AccountsService non coerente con l'utente richiesto."; return 1; }
  methods="$(LC_ALL=C busctl --system --timeout=10s introspect org.freedesktop.Accounts "$object" org.freedesktop.Accounts.User 2>>"$DEBUG_LOG")" || { err "API AccountsService non verificabile."; return 1; }
  [[ "$methods" == *'.SetXSession '* ]] || { err "AccountsService non espone SetXSession: sincronizzazione annullata."; return 1; }
  for property in XSession Session SessionType; do
    [[ "$methods" == *".Set${property} "* ]] || continue
    wanted="$session"; [[ "$property" == SessionType ]] && wanted="$session_type"
    [[ -n "$wanted" ]] || continue
    response="$(LC_ALL=C busctl --system --timeout=10s get-property org.freedesktop.Accounts "$object" org.freedesktop.Accounts.User "$property" 2>>"$DEBUG_LOG")" || { err "Preferenza AccountsService $property non leggibile."; return 1; }
    [[ "$response" == "s \"$wanted\"" ]] && continue
    run_cmd busctl --system --timeout=10s call org.freedesktop.Accounts "$object" org.freedesktop.Accounts.User "Set$property" s "$wanted" || { err "Aggiornamento AccountsService $property fallito."; return 1; }
    CHANGE_COUNT=$((CHANGE_COUNT+1)); changed=1; log_change "AccountsService D-Bus: $property -> $wanted"
    response="$(LC_ALL=C busctl --system --timeout=10s get-property org.freedesktop.Accounts "$object" org.freedesktop.Accounts.User "$property" 2>>"$DEBUG_LOG")" || return 1
    [[ "$response" == "s \"$wanted\"" ]] || { err "AccountsService non conferma $property=$wanted dopo l'aggiornamento."; return 1; }
  done
  (( changed )) && return 10
  return 0
}


set_accountsservice_session_if_managed() {
  local session="$1" file="/var/lib/AccountsService/users/$TARGET_USER" tmp session_type changed=0 rc=0
  [[ -f "$file" ]] || return 2
  if ! grep -Eq '^[[:space:]]*(XSession|Session)=' "$file"; then return 2; fi
  backup_file "$file" || return 1
  tmp="$(mktemp)" || return 1
  session_type="$(session_type_for_name "$session" 2>/dev/null || true)"
  awk -v s="$session" -v session_type="$session_type" '
    /^[[:space:]]*SessionType=/ {if (session_type != "") {print "SessionType=" session_type; next}}
    /^[[:space:]]*XSession=/ {print "XSession=" s; next}
    /^[[:space:]]*Session=/  {print "Session=" s; next}
    {print}' "$file" > "$tmp" || { rm -f "$tmp"; return 1; }
  if cmp -s "$file" "$tmp"; then rm -f "$tmp"
  elif (( DRY_RUN )); then
    say "[DRY-RUN][DIFF] $file"; diff -u "$file" "$tmp" || true; rm -f "$tmp"; return 10
  elif safe_replace_existing_file "$file" "$tmp"; then
    rm -f "$tmp"; CHANGE_COUNT=$((CHANGE_COUNT+1)); changed=1; log_change "AccountsService sessione: $file -> $session"
  else rm -f "$tmp"; return 1; fi
  accountsservice_sync_runtime_session "$session" "$session_type"; rc=$?
  case "$rc" in 0) ;;10) changed=1;;*) return 1;;esac
  (( changed )) && return 10
  return 0
}


set_default_session() {
  local session="$1" force_lightdm="${2:-0}" content auto_user auto_session effective_user effective_greeter dmrc_cur="" use_lightdm=0 need_managed=0 align_auto=0 changed=0 rc=0
  if ! session_exists "$session"; then
    err "Sessione '$session' non trovata in /usr/share/xsessions o /usr/share/wayland-sessions."
    return 1
  fi


  title "IMPOSTA SESSIONE PREDEFINITA: $session"
  dmrc_cur="$(dmrc_session 2>/dev/null || true)"
  if [[ "$dmrc_cur" == "$session" ]]; then
    info ".dmrc è già allineato a '$session': nessuna scrittura necessaria."
  else
    write_text_file "$TARGET_HOME/.dmrc" 0644 "$TARGET_USER:$TARGET_GROUP" "[Desktop]
Session=$session" || return 1
    changed=1
  fi


  [[ "$(current_dm)" == "lightdm" || "$force_lightdm" == "1" ]] && use_lightdm=1
  if (( use_lightdm )); then
    auto_user="$(lightdm_effective_value autologin-user 2>/dev/null || true)"
    auto_session="$(lightdm_effective_value autologin-session 2>/dev/null || true)"
    effective_user="$(lightdm_effective_value user-session 2>/dev/null || true)"
    effective_greeter="$(lightdm_effective_value greeter-session 2>/dev/null || true)"
    local desired_greeter="${effective_greeter:-}"
    # Se un greeter è già effettivo, lo preserviamo. Se LightDM è soltanto in
    # preparazione per il fallback e non c'è alcun greeter configurato, usiamo
    # gtk-greeter. Nel caso normale senza direttiva esplicita NON forziamo nulla.
    if [[ -z "$desired_greeter" && "$force_lightdm" == "1" ]]; then desired_greeter="lightdm-gtk-greeter"; fi
    content="[Seat:*]"
    [[ -n "$desired_greeter" ]] && content+=$'\n'"greeter-session=$desired_greeter"
    content+=$'\n'"user-session=$session"


    [[ -n "$auto_user" ]] && info "Autologin LightDM rilevato per '$auto_user'. Lo script lo conserva."
    if [[ -n "$auto_session" ]]; then
      if [[ "$auto_session" == "$session" ]]; then
        content+=$'\n'"autologin-session=$session"
      else
        warn "Autologin-session effettiva '$auto_session' differisce da '$session'."
        if confirm "Allineare anche autologin-session a '$session'?" "S"; then
          content+=$'\n'"autologin-session=$session"
          align_auto=1
        else
          content+=$'\n'"autologin-session=$auto_session"
          info "Autologin-session '$auto_session' verrà preservata."
        fi
      fi
    fi


    if [[ "$(current_dm)" != "lightdm" && "$force_lightdm" == "1" ]]; then
      need_managed=1
      info "Preparo la configurazione LightDM perché fa parte del fallback richiesto."
    elif [[ "$effective_user" != "$session" || "$align_auto" == "1" ]]; then
      need_managed=1
    elif [[ -e "$MANAGED_LIGHTDM" ]] && ! file_exact_content "$MANAGED_LIGHTDM" "$content"; then
      need_managed=1
    fi


    if (( need_managed )); then
      write_text_file "$MANAGED_LIGHTDM" 0644 root:root "$content" || return 1
      changed=1
      info "Le vecchie direttive user-session restano intatte; il file 99 gestito dallo script ha precedenza."
    else
      info "Configurazione LightDM effettiva già coerente: user-session=${effective_user:-non impostata}, greeter=${effective_greeter:-non impostato}."
    fi
  fi


  if [[ "$(current_dm)" == "lightdm" || "$(current_dm)" == "gdm3" || "$(current_dm)" == "gdm" || "$force_lightdm" == "1" ]]; then
    set_accountsservice_session_if_managed "$session"; rc=$?
    if (( rc == 10 )); then changed=1; info "AccountsService allineato/proposto per la sessione '$session'."
    elif (( rc == 2 )); then info "AccountsService non contiene una chiave Session/XSession gestibile: nessuna modifica forzata."
    elif (( rc != 0 )); then err "Impossibile aggiornare AccountsService: la sessione richiesta non è confermata; .dmrc resta configurato ma l'operazione è incompleta."; return 1; fi
  fi


  if (( changed )); then
    log_decision "Sessione predefinita convergerebbe/converge su $session"
    mark_relogin
    if (( DRY_RUN )); then
      info "[DRY-RUN] La sessione '$session' verrebbe impostata come predefinita."
    else
      ok "Sessione '$session' impostata come predefinita."
    fi
  else
    log_decision "Sessione $session già effettivamente predefinita; nessuna modifica"
    ok "Sessione '$session' già predefinita: nessuna modifica necessaria."
  fi
}


repair_ubuntu_desktop() {
  local do_base="${1:-1}" p dock pkg_fail=0 dock_pkg="" core_missing optional_missing changed=0 need_session=0
  local missing=()
  title "RIPRISTINO UBUNTU DESKTOP / GNOME + UBUNTU DOCK"


  core_missing="$(ubuntu_core_missing)"
  optional_missing="$(ubuntu_optional_missing)"
  [[ -n "$core_missing" ]] && mapfile -t missing < <(printf '%s\n' "$core_missing" | sed '/^$/d')
  ubuntu_session_exists || need_session=1
  dock="$(ubuntu_dock_path 2>/dev/null || true)"


  if [[ -z "$core_missing" && $need_session -eq 0 && -n "$dock" ]]; then
    ok "Componenti core Ubuntu/GNOME, sessione Ubuntu e Ubuntu Dock già presenti."
    pkg_installed ubuntu-desktop && info "Metapacchetto ubuntu-desktop presente." || info "Metapacchetto ubuntu-desktop assente, ma il desktop core è completo: non lo installo automaticamente."
    [[ -n "$optional_missing" ]] && info "Componenti opzionali mancanti (non bloccanti): $(tr '\n' ' ' <<<"$optional_missing")"
    set_default_session ubuntu || { err "Impossibile verificare/impostare la sessione Ubuntu predefinita."; return 1; }
    ok "Nessuna reinstallazione APT, pulizia cache o riavvio necessari."
    return 0
  fi


  if (( do_base )) && dpkg_audit_has_issues; then repair_packages_base 0 || { local base_rc=$?; (( base_rc == 125 )) && return "$base_rc"; err "dpkg non coerente: installazioni Ubuntu/GNOME annullate."; return 1; }; fi


  for p in "${missing[@]}"; do
    ensure_pkg_present "$p" || { local pkg_rc=$?; if (( pkg_rc == 125 )); then (( ! pkg_fail )) || return 1; return 125; fi; pkg_fail=1; }
    changed=1
  done


  # Se la sessione .desktop manca ma ubuntu-session risulta installato, una
  # reinstallazione mirata di ubuntu-session è giustificata; non reinstalliamo tutto.
  if (( need_session )); then
    warn "Sessione ubuntu.desktop assente."
    if pkg_installed ubuntu-session; then
      confirm "Reinstallare solo ubuntu-session per ripristinare i file della sessione?" "S" || { (( ! pkg_fail )) || return 1; action_cancel; return $?; }
      { ensure_pkg_reinstall ubuntu-session || { local pkg_rc=$?; if (( pkg_rc == 125 )); then (( ! pkg_fail )) || return 1; return 125; fi; pkg_fail=1; }; changed=1; }
    else
      ensure_pkg_present ubuntu-session || { local pkg_rc=$?; if (( pkg_rc == 125 )); then (( ! pkg_fail )) || return 1; return 125; fi; pkg_fail=1; }; changed=1
    fi
  fi


  if (( ! DRY_RUN )); then
    core_missing="$(ubuntu_core_missing)"
    if [[ -n "$core_missing" ]]; then
      err "Componenti core ancora mancanti dopo il tentativo di ripristino: $(tr '\n' ' ' <<<"$core_missing"). Interrompo prima di modificare sessione/cache."
      return 1
    fi
    if (( need_session )) && ! ubuntu_session_exists; then
      err "ubuntu.desktop è ancora assente dopo il tentativo mirato: interrompo prima di modificare sessione/cache."
      return 1
    fi
  fi


  if [[ -z "$dock" ]]; then
    warn "Ubuntu Dock non trovato."
    for p in gnome-shell-ubuntu-extensions gnome-shell-extension-ubuntu-dock; do
      if pkg_available "$p" || { network_ok && refresh_apt_indices_if_needed && pkg_available "$p"; }; then dock_pkg="$p"; break; fi
    done
    if [[ -n "$dock_pkg" ]]; then
      if pkg_installed "$dock_pkg"; then
        info "Provider Dock installato ma directory assente: reinstallazione mirata di $dock_pkg."
        ensure_pkg_reinstall "$dock_pkg" || { local pkg_rc=$?; if (( pkg_rc == 125 )); then (( ! pkg_fail )) || return 1; return 125; fi; pkg_fail=1; }
      else
        ensure_pkg_present "$dock_pkg" || { local pkg_rc=$?; if (( pkg_rc == 125 )); then (( ! pkg_fail )) || return 1; return 125; fi; pkg_fail=1; }
      fi
      changed=1
    else warn "Nessun provider Ubuntu Dock disponibile negli indici/cache correnti."; pkg_fail=1; fi
  else
    ok "Ubuntu Dock già presente: $dock"
  fi


  if (( ! DRY_RUN )) && [[ -z "$(ubuntu_dock_path 2>/dev/null || true)" ]]; then
    err "Ubuntu Dock risulta ancora assente dopo il tentativo di ripristino: interrompo senza toccare cache/sessione."
    return 1
  fi


  # Non puliamo mai ~/.cache/sessions automaticamente. È una misura invasiva e
  # viene proposta soltanto se l'utente la richiede esplicitamente dopo un guasto.
  if [[ -d "$TARGET_HOME/.cache/sessions" && ( $need_session -eq 1 || -n "$core_missing" ) ]]; then
    info "Cache sessioni presente: $TARGET_HOME/.cache/sessions (non viene toccata automaticamente)."
    if confirm "Pulire la cache sessioni come tentativo aggiuntivo?" "N"; then
      home_session_parent_safe "$TARGET_HOME/.cache/sessions" && [[ ! -L "$TARGET_HOME/.cache/sessions" ]] ||
        { err "Percorso cache sessioni tramite symlink: pulizia bloccata."; return 1; }
      backup_file "$TARGET_HOME/.cache/sessions" || return 1
      if (( DRY_RUN )); then say "[DRY-RUN] Pulirei il contenuto di $TARGET_HOME/.cache/sessions/"
      else
        if runuser -u "$TARGET_USER" -- find -P "$TARGET_HOME/.cache/sessions" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +; then
          # La directory sessions conserva il proprietario originale; non cambiamo
          # ricorsivamente tutta ~/.cache, che può contenere dati di altre app.
          CHANGE_COUNT=$((CHANGE_COUNT+1)); log_change "Pulita cache sessioni: $TARGET_HOME/.cache/sessions"
        else err "Pulizia cache sessioni fallita; interrompo il ripristino."; return 1; fi
      fi
      changed=1
    fi
  fi


  set_default_session ubuntu || { err "Ripristino componenti completato, ma l'impostazione della sessione Ubuntu è fallita."; return 1; }
  if (( changed )); then mark_relogin; fi
  if (( pkg_fail )); then err "Ripristino Ubuntu/GNOME incompleto: una o più operazioni sui pacchetti sono fallite/non simulabili. Controllare il log."; return 1
  elif (( changed )); then action_ok "Ripristino Ubuntu Desktop mirato completato." "Ripristino Ubuntu Desktop mirato simulato; nessuna modifica applicata."
  else ok "Nessuna modifica necessaria."
  fi
}




repair_pam_login() {
  local bad status before_test=0 after_test=0 f comments need_pam_rebuild=0
  title "RIPARAZIONE PAM / LOGIN / PASSWORD"
  status="$(passwd -S "$TARGET_USER" 2>/dev/null | awk '{print $2}')"
  say "Stato account: $(passwd -S "$TARGET_USER" 2>/dev/null || true)"
  su "$TARGET_USER" -s /bin/bash -c 'true' >/dev/null 2>&1 && before_test=1
  bad="$(active_pam_anomalies)"


  if [[ "$status" != "L" && -z "$bad" && $before_test -eq 1 ]]; then
    ok "Test PAM/su riuscito; autenticazione password e login grafico NON verificati. Nessun intervento necessario secondo i controlli disponibili."
    comments="$(commented_pam_anomalies)"
    [[ -n "$comments" ]] && info "Vecchie righe problematiche solo COMMENTATE: ignorate."
    return 0
  fi


  if [[ "$status" == "L" ]]; then
    warn "Account $TARGET_USER risulta bloccato."
    if confirm "Sbloccare l'account?"; then
      warn "Lo sblocco password/account non è coperto dal rollback file del toolkit."
      remount_rw_if_needed || return 1
      run_cmd passwd -u "$TARGET_USER" || return 1
      if (( DRY_RUN )); then
        info "[DRY-RUN] Sblocco account proposto; il nuovo stato e il test PAM saranno verificati solo dopo lo sblocco reale. Le ulteriori riparazioni dipendono da quella verifica."
        return 0
      fi
      status="$(passwd -S "$TARGET_USER" 2>/dev/null | awk '{print $2}')"
      if [[ "$status" == "L" || -z "$status" ]]; then
        err "L'account risulta ancora bloccato/non verificabile dopo il tentativo di sblocco."
        return 1
      fi
    else
      warn "Account lasciato bloccato su scelta dell'utente."; action_cancel; return $?
    fi
  fi


  if [[ -n "$bad" ]]; then
    warn "Righe PAM incompatibili ATTIVE rilevate:"
    say "$bad"
    if confirm "Commentare solo queste righe incompatibili?" "S"; then
      remount_rw_if_needed || return 1
      local files=()
      mapfile -t files < <(printf '%s\n' "$bad" | cut -d: -f1 | sort -u)
      for f in "${files[@]}"; do
        [[ "$f" == /etc/pam.d/* ]] || continue
        modify_file_with_awk "$f" '{if ($0 !~ /^[[:space:]]*#/ && $0 ~ /pam_faillock\.so/ && ($0 ~ /no_magic_root/ || $0 ~ /(^|[[:space:]])reset([[:space:]]|$)/)) print "# DISABLED-UBUNTU-RECOVERY " $0; else print $0}' || return 1
      done
      if (( DRY_RUN )); then
        info "[DRY-RUN] In esecuzione reale, dopo la correzione mirata verrebbe ripetuto il test PAM prima di valutare pam-auth-update."
        return 0
      fi
      if su "$TARGET_USER" -s /bin/bash -c 'true' >/dev/null 2>&1; then
        ok "La correzione mirata delle righe PAM è sufficiente: test account/session riuscito; pam-auth-update non necessario."
        return 0
      fi
      need_pam_rebuild=1
    else
      warn "Righe PAM incompatibili lasciate attive su scelta dell'utente."; action_cancel; return $?
    fi
  elif (( ! before_test )); then
    warn "Il test account/session PAM fallisce senza una firma nota. Non modifico file alla cieca."
    if confirm "Tentare pam-auth-update --force dopo backup dei common-*?" "N"; then
      need_pam_rebuild=1
    else
      warn "Problema PAM lasciato irrisolto su scelta dell'utente; nessuna modifica eseguita."
      action_cancel; return $?
    fi
  fi


  if (( need_pam_rebuild )); then
    command -v pam-auth-update >/dev/null 2>&1 || { err "pam-auth-update non disponibile."; return 1; }
    remount_rw_if_needed || return 1
    backup_glob '/etc/pam.d/common-*' || return 1
    if confirm "Rigenerare ora i file PAM common-* con pam-auth-update --force?" "N"; then
      if ! run_interactive pam-auth-update --force; then
        err "pam-auth-update è fallito."
        if (( ! DRY_RUN )) && confirm "Ripristinare subito i file PAM dal backup di questa sessione?" "S"; then rollback_paths_prefix "/etc/pam.d/" || warn "Rollback PAM incompleto."; fi
        return 1
      fi
    else
      warn "Rigenerazione PAM non eseguita su scelta dell'utente."
      action_cancel; return $?
    fi
  fi


  if (( DRY_RUN )); then info "DRY-RUN: nessuna modifica reale; test finale rimandato all'esecuzione reale."; return 0; fi
  if su "$TARGET_USER" -s /bin/bash -c 'true' >/dev/null 2>&1; then after_test=1; fi
  if (( after_test )); then ok "Test account/session PAM finale riuscito per $TARGET_USER."
  else
    err "Test PAM finale FALLITO. Non continuo con modifiche aggiuntive."
    if (( need_pam_rebuild )) && confirm "Ripristinare SUBITO i file PAM dal backup di questa sessione?" "S"; then rollback_paths_prefix "/etc/pam.d/"; fi
    return 1
  fi
}




repair_current_dm() {
  local dm state missing=() p changed=0 effective_greeter
  dm="$(current_dm)"; state="$(dm_runtime_state)"


  if dm_sources_mismatch; then
    warn "Configurazione display manager incoerente tra /etc/X11/default-display-manager e display-manager.service."
    say "File /etc/X11: $(dm_from_file 2>/dev/null || echo sconosciuto)"
    say "Link systemd:  $(dm_from_service_link 2>/dev/null || echo sconosciuto)"
    info "Per sicurezza non sincronizzo automaticamente due fonti discordanti: usa il cambio DM esplicito dopo aver verificato quale vuoi mantenere."
    return 1
  fi


  case "$dm" in
    lightdm) pkg_installed lightdm || missing+=(lightdm) ;;
    gdm3|gdm) pkg_installed gdm3 || missing+=(gdm3) ;;
    *) err "Display manager corrente non riconosciuto: $dm"; return 1 ;;
  esac


  if ((${#missing[@]}==0)) && { (( IN_RECOVERY )) || [[ "$state" == "active" ]]; }; then
    ok "Display manager '$dm' già integro: pacchetto principale presente e nessuna reinstallazione necessaria."
    if [[ "$dm" == "lightdm" ]]; then
      effective_greeter="$(lightdm_effective_value greeter-session 2>/dev/null || true)"
      [[ -n "$effective_greeter" ]] && info "Greeter LightDM effettivo preservato: $effective_greeter"
    fi
    (( IN_RECOVERY )) || info "Servizio display-manager attivo: nessun riavvio richiesto."
    return 0
  fi


  if dpkg_audit_has_issues && ((${#missing[@]})); then repair_packages_base 0 || { local base_rc=$?; (( base_rc == 125 )) && return "$base_rc"; err "dpkg non è stato riparato: non installo altri pacchetti."; return 1; }; fi
  for p in "${missing[@]}"; do ensure_pkg_present "$p" || return $?; changed=1; done


  if (( ! IN_RECOVERY )) && [[ "$state" != "active" ]]; then
    warn "display-manager non è attivo (stato: ${state:-sconosciuto})."
    if confirm "Tentare di avviare display-manager ora?" "N"; then
      run_cmd systemctl daemon-reload || { err "Configurazione systemd non ricaricata: avvio del display manager annullato."; return 1; }
      run_cmd systemctl start display-manager || return 1
      changed=1
    else
      warn "Avvio del servizio non eseguito: problema runtime lasciato irrisolto su scelta dell'utente."
      action_cancel; return $?
    fi
  fi


  if (( changed )); then
    mark_relogin
    action_ok "Riparazione mirata del display manager '$dm' completata." "Riparazione mirata del display manager '$dm' simulata."
  else
    warn "Nessuna modifica applicata: il problema runtime richiede diagnosi del journal prima di reinstallare pacchetti."
  fi
}




offer_dm_config_rollback() {
  (( DRY_RUN )) && return 0
  warn "Il cambio display manager non è stato completato correttamente."
  info "Posso ripristinare subito i due percorsi DM salvati dal toolkit; eventuali modifiche APT/debconf restano fuori dal rollback file."
  if confirm "Ripristinare /etc/X11/default-display-manager e display-manager.service dal backup di questa sessione?" "S"; then
    rollback_paths_prefix "/etc/X11/default-display-manager" || true
    rollback_paths_prefix "/etc/systemd/system/display-manager.service" || true
    run_cmd systemctl daemon-reload || warn "daemon-reload fallito dopo il rollback del display manager."
  fi
}




dm_prepare_debconf_selection() {
  local current="${1:-}" response value
  case "$current" in lightdm|gdm3) ;;gdm) current=gdm3;;*) return 0;;esac
  if (( DRY_RUN )); then
    info "[DRY-RUN] Allineerei la selezione iniziale del display manager a '$current' prima della configurazione."
    return 0
  fi
  command -v debconf-communicate >/dev/null 2>&1 || { err "debconf-communicate non disponibile: configurazione display manager annullata."; return 1; }
  if ! response="$(printf 'GET shared/default-x-display-manager\n' | LC_ALL=C debconf-communicate 2>>"$DEBUG_LOG")" || [[ "$response" != '0 '* || "$response" == *$'\n'* ]]; then
    err "Impossibile leggere la selezione iniziale del display manager."
    log_debug "[DM DEBCONF GET] $response"
    return 1
  fi
  value="${response#0 }"
  [[ "$value" == "$current" ]] && return 0
  if ! response="$(printf 'SET shared/default-x-display-manager %s\n' "$current" | LC_ALL=C debconf-communicate 2>>"$DEBUG_LOG")" || [[ "$response" != '0 '* || "$response" == *$'\n'* ]]; then
    err "Impossibile preparare la selezione del display manager: cambio annullato."
    log_debug "[DM DEBCONF SET] $response"
    return 1
  fi
  CHANGE_COUNT=$((CHANGE_COUNT+1))
  log_change "Allineata selezione iniziale Debconf al display manager corrente: $current"
  info "Selezione iniziale allineata al display manager corrente prima della configurazione."
}


switch_dm() {
  local target="$1" before after rc=0
  command -v dpkg-reconfigure >/dev/null 2>&1 || { err "dpkg-reconfigure non disponibile: cambio display manager annullato."; return 1; }
  before="$(current_dm)"
  if [[ "$before" == "$target" || ( "$target" == "gdm3" && "$before" == "gdm" ) ]]; then
    if ! dm_sources_mismatch; then ok "Display manager già impostato su $before: nessun cambio necessario."; return 0
    else warn "Il DM effettivo è già '$before', ma le fonti sono incoerenti: dpkg-reconfigure verrà usato per riallinearle."; fi
  fi
  if dpkg_audit_has_issues; then repair_packages_base 0 || { local base_rc=$?; (( base_rc == 125 )) && return "$base_rc"; err "dpkg non coerente: cambio display manager annullato."; return 1; }; fi
  backup_file /etc/X11/default-display-manager || return 1
  backup_file /etc/systemd/system/display-manager.service || return 1
  case "$target" in
    lightdm)
      ensure_pkg_present lightdm || { local pkg_rc=$?; if (( pkg_rc == 125 )); then (( ! rc )) || return 1; return 125; fi; rc=1; }
      if ! lightdm_has_any_greeter; then ensure_pkg_present lightdm-gtk-greeter || { local pkg_rc=$?; if (( pkg_rc == 125 )); then (( ! rc )) || return 1; return 125; fi; rc=1; }; fi
      (( rc )) && return 1
      (( DRY_RUN )) && info "[DRY-RUN] dpkg-reconfigure lightdm richiederebbe la selezione di LIGHTDM." || warn "Si aprirà la configurazione: scegli LIGHTDM."
      dm_prepare_debconf_selection "$(current_dm)" || return 1
      if ! run_interactive dpkg-reconfigure lightdm; then offer_dm_config_rollback; return 1; fi ;;
    gdm3)
      ensure_pkg_present gdm3 || return $?
      (( DRY_RUN )) && info "[DRY-RUN] dpkg-reconfigure gdm3 richiederebbe la selezione di GDM3." || warn "Si aprirà la configurazione: scegli GDM3."
      dm_prepare_debconf_selection "$(current_dm)" || return 1
      if ! run_interactive dpkg-reconfigure gdm3; then offer_dm_config_rollback; return 1; fi ;;
    *) err "Display manager richiesto non supportato: $target"; return 1 ;;
  esac
  mark_reboot
  if (( DRY_RUN )); then info "[DRY-RUN] Il display manager verrebbe cambiato da '$before' a '$target'."
  else
    after="$(current_dm)"; say "Display manager configurato dopo l'operazione: $after"
    if [[ "$target" == "lightdm" && "$after" != "lightdm" ]]; then err "LightDM non risulta predefinito."; offer_dm_config_rollback; return 1; fi
    if [[ "$target" == "gdm3" && "$after" != "gdm3" ]]; then err "GDM3 non risulta predefinito."; offer_dm_config_rollback; return 1; fi
    if dm_sources_mismatch; then
      err "dpkg-reconfigure non ha riallineato /etc/X11/default-display-manager e display-manager.service."
      offer_dm_config_rollback
      return 1
    fi
    run_cmd systemctl daemon-reload || { err "Display manager configurato su disco, ma ricaricamento systemd fallito: cambio non completamente verificato."; return 1; }
  fi
}




display_manager_analysis() {
  local dm state effective_user effective_greeter auto_user auto_session service_link file_dm service_dm
  dm="$(current_dm)"
  file_dm="$(dm_from_file 2>/dev/null || true)"
  service_dm="$(dm_from_service_link 2>/dev/null || true)"
  state="$(systemctl is-active display-manager 2>/dev/null || true)"
  service_link="$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null || true)"
  say "Display manager effettivo: $dm"
  say "Default-display-manager file: ${file_dm:-non disponibile}"
  say "Service link DM: ${service_dm:-non disponibile} (${service_link:-link assente})"
  say "Stato runtime: ${state:-sconosciuto}"
  dm_sources_mismatch && warn "Le due fonti del display manager NON coincidono: evitare correzioni automatiche finché non si decide quale mantenere."
  if [[ "$dm" == "lightdm" ]]; then
    effective_user="$(lightdm_effective_value user-session 2>/dev/null || true)"
    effective_greeter="$(lightdm_effective_value greeter-session 2>/dev/null || true)"
    auto_user="$(lightdm_effective_value autologin-user 2>/dev/null || true)"
    auto_session="$(lightdm_effective_value autologin-session 2>/dev/null || true)"
    say "LightDM user-session effettiva: ${effective_user:-non impostata}"
    say "LightDM greeter effettivo:      ${effective_greeter:-non impostato}"
    say "LightDM autologin-user:         ${auto_user:-non impostato}"
    say "LightDM autologin-session:      ${auto_session:-non impostata}"
  fi
  systemctl status display-manager --no-pager -l 2>&1 | tail -25 || true
}


display_manager_menu() {
  local c
  while true; do
    REQUEST_MAIN=0
    ui_title "DISPLAY MANAGER"
    ui_say "Corrente: $(current_dm)"
    ui_say "Stato: $(systemctl is-active display-manager 2>/dev/null || true)"
    ui_say "1) Analizza configurazione"
    ui_say "2) Ripara quello corrente"
    ui_say "3) Passa a LightDM (fallback affidabile con XFCE)"
    ui_say "4) Passa a GDM3"
    nav_footer
    read_choice "Scelta: " c
    nav_choice "$c"; case $? in 90) return 0;;91) return 0;;99) return 99;; esac
    case "$c" in
      1) display_manager_analysis ;;
      2) track_action "Display manager" repair_current_dm ;;
      3) track_action "Selezione LightDM" confirmed_action "Passare a LightDM? La modifica avrà effetto al prossimo login/reboot." "N" switch_dm lightdm ;;
      4) track_action "Selezione GDM3" confirmed_action "Passare a GDM3? La modifica avrà effetto al prossimo login/reboot." "N" switch_dm gdm3 ;;
      *) warn "Scelta non valida."; continue ;;
    esac
    pause_nav; [[ $? -eq 99 ]] && return 99
    (( REQUEST_MAIN )) && return 0
  done
}


comment_radeon_modules() {
  local f rc=0
  shopt -s nullglob
  for f in /etc/modules /etc/modules-load.d/*.conf; do
    [[ -e "$f" ]] || continue
    if grep -Eq '^[[:space:]]*radeon[[:space:]]*$' "$f"; then modify_file_with_awk "$f" '{if($0 ~ /^[[:space:]]*radeon[[:space:]]*$/) print "# DISABLED-UBUNTU-RECOVERY " $0; else print $0}' || rc=1; fi
  done
  shopt -u nullglob
  return "$rc"
}




comment_radeon_options() {
  local f rc=0
  shopt -s nullglob
  for f in /etc/modprobe.d/*.conf; do
    if grep -Eq '^[[:space:]]*options[[:space:]]+radeon[^#]*[[:space:]](si_support=1|cik_support=1)([[:space:]]|$)' "$f"; then
      modify_file_with_awk "$f" '{active=$0; sub(/#.*/, "", active); if(active ~ /^[[:space:]]*options[[:space:]]+radeon[[:space:]]/ && active ~ /[[:space:]](si_support=1|cik_support=1)([[:space:]]|$)/) print "# DISABLED-UBUNTU-RECOVERY " $0; else print $0}' || rc=1
    fi
  done
  shopt -u nullglob
  return "$rc"
}




remove_radeon_modeset0() {
  local f tmp rc=0
  shopt -s nullglob
  for f in /etc/default/grub /etc/default/grub.d/*.cfg /etc/default/grub.d/*.conf; do
    [[ -e "$f" ]] || continue
    if grep -Eq '^[[:space:]]*[^[:space:]#].*radeon\.modeset=0' "$f"; then
      backup_file "$f" || { rc=1; continue; }
      tmp="$(mktemp)" || { rc=1; continue; }
      awk '{
        if ($0 !~ /^[[:space:]]*#/) {
          result=""; rest=$0
          while (match(rest, /(^|[[:space:]\042\047])radeon[.]modeset=0([[:space:]\042\047]|$)/)) {
            token=substr(rest,RSTART,RLENGTH)
            sub(/radeon[.]modeset=0/, "", token)
            result=result substr(rest,1,RSTART-1) token
            # Conserva il delimitatore finale per token ripetuti adiacenti.
            end=RSTART+RLENGTH
            if (substr(rest,end-1,1) ~ /[[:space:]\042\047]/) {
              result=substr(result,1,length(result)-1); end--
            }
            rest=substr(rest,end)
          }
          $0=result rest
        }
        print
      }' "$f" > "$tmp" || { rm -f "$tmp"; rc=1; continue; }
      if cmp -s "$f" "$tmp"; then rm -f -- "$tmp"; continue; fi
      if (( DRY_RUN )); then diff -u "$f" "$tmp" || true
      else
        if safe_replace_existing_file "$f" "$tmp"; then CHANGE_COUNT=$((CHANGE_COUNT+1)); log_change "Rimosso radeon.modeset=0 da $f"; show_file_diff "$f" | tee -a "$DEBUG_LOG" >/dev/null
        else err "Impossibile aggiornare $f"; rc=1; fi
      fi
      rm -f "$tmp"
    fi
  done
  shopt -u nullglob
  return "$rc"
}




repair_radeon_forcing() {
  local found manual driver need_grub=0 need_initramfs=0
  found="$(repairable_radeon_settings)"; manual="$(manual_gpu_settings)"; driver="$(amd_drivers_in_use 2>/dev/null | paste -sd ',' - || true)"
  if [[ -z "$found" ]]; then
    if [[ -n "$manual" ]]; then warn "Parametri GPU sensibili presenti; nessuna modifica automatica:"; say "$manual"; else ok "Nessuna forzatura GPU nota da correggere."; fi
    return 0
  fi
  warn "Configurazioni Radeon rilevate:"
  say "$found"
  [[ -n "$manual" ]] && { warn "Presenti anche parametri non modificabili automaticamente:"; say "$manual"; }
  if ! can_auto_repair_radeon; then
    warn "Driver AMD attualmente rilevato: ${driver:-non determinabile}."
    warn "Su altri hardware 'radeon' può essere corretto: la riparazione automatica viene BLOCCATA."
    info "Usa questa voce solo dopo verifica manuale del driver previsto per la GPU."
    return 1
  fi
  info "La GPU AMD usa esclusivamente amdgpu tra i controller AMD rilevati: le forzature 'radeon' sono candidate plausibili alla rimozione."
  say "Verranno rimosse SOLO: radeon.modeset=0, righe 'radeon' forzate e opzioni radeon si_support=1/cik_support=1."
  grep -q '/etc/default/grub' <<<"$found" && need_grub=1
  grep -Eq '/etc/(modules|modules-load\.d/|modprobe\.d/)' <<<"$found" && need_initramfs=1
  if (( need_grub )) && ! command -v update-grub >/dev/null 2>&1; then
    err "update-grub non disponibile: non modifico i parametri GRUB."
    return 1
  fi
  if (( need_initramfs )) && ! command -v update-initramfs >/dev/null 2>&1; then
    err "update-initramfs non disponibile: non modifico moduli/modprobe."
    return 1
  fi
  if ! confirm "Procedere con la correzione Radeon mirata?" "N"; then warn "Correzione Radeon non eseguita su scelta dell'utente."; action_cancel; return $?; fi
  remount_rw_if_needed || return 1
  local edit_fail=0 regen_fail=0
  comment_radeon_modules || edit_fail=1
  comment_radeon_options || edit_fail=1
  remove_radeon_modeset0 || edit_fail=1
  # Anche se una modifica su più file fallisce parzialmente, rigeneriamo gli
  # artefatti pertinenti per non lasciare modifiche già riuscite non applicate al boot.
  (( need_grub )) && { boot_regenerate_grub_cfg 1 || regen_fail=1; }
  (( need_initramfs )) && { boot_regenerate_initramfs all 1 || regen_fail=1; }
  mark_reboot
  if (( edit_fail || regen_fail )); then
    err "Correzione Radeon parziale/incompleta: controllare debug log e backup prima del riavvio."
    return 1
  fi
  action_ok "Correzione Radeon mirata completata." "Correzione Radeon mirata simulata; nessuna modifica applicata."
}




gpu_log_summary() {
  local tmp severe reopen_count last_reopen
  tmp="$(mktemp)" || { err "Impossibile creare file temporaneo per la diagnosi GPU."; return 1; }
  journalctl -b --no-pager 2>/dev/null |
    grep -Ei 'gnome-shell|mutter|drm|amdgpu|radeon|i915|/dev/dri' |
    grep -Evi 'sudo\[|COMMAND=|ubuntu-insights|grep -RniE|st_widget_get_theme_node|Theme parser error|xkbcomp|DING:' > "$tmp" || true


  say "Eventi di inizializzazione utili:"
  grep -Ei 'Initialized (i915|amdgpu)|Added device .*/dev/dri/card|selected primary|SI support provided by amdgpu|GPU posting now' "$tmp" | tail -20 || true


  reopen_count="$(grep -Ec "Failed to reopen '/dev/dri/card[0-9]+'" "$tmp" 2>/dev/null || true)"
  if (( reopen_count > 0 )); then
    last_reopen="$(grep -E "Failed to reopen '/dev/dri/card[0-9]+'" "$tmp" | tail -1)"
    diag_warn "'Failed to reopen /dev/dri/cardX' rilevato $reopen_count volta/e."
    say "Ultimo evento: $last_reopen"
    if [[ "$(systemctl is-active display-manager 2>/dev/null || true)" == "active" ]]; then
      info "Display manager attivo: il messaggio viene classificato come non bloccante e non causa correzioni automatiche."
    fi
  fi


  severe="$(grep -Ei '(amdgpu|i915|drm|gpu).*(fatal|segfault|(^|[^[:alnum:]_])hang([^[:alnum:]_]|$)|timeout|reset|failed|error)' "$tmp" | grep -Ev "Failed to reopen '/dev/dri/card[0-9]+'" | tail -30 || true)"
  if [[ -n "$severe" ]]; then
    say "Eventi GPU potenzialmente rilevanti:"
    say "$severe"
  elif (( reopen_count == 0 )); then
    ok "Nessun errore GPU/DRM rilevante nel boot corrente."
  fi
  rm -f "$tmp"
}


regenerate_initramfs_and_grub() {
  boot_regenerate_initramfs all 1 && boot_regenerate_grub_cfg 1 || return 1
  mark_reboot
  action_ok "Rigenerazione initramfs/GRUB completata." "Rigenerazione initramfs/GRUB simulata; nessuna modifica applicata."
}


gpu_menu() {
  local c found
  while true; do
    REQUEST_MAIN=0
    ui_title "GPU E SCHERMATA NERA"
    ui_say "1) Diagnosi GPU/driver"
    ui_say "2) Cerca forzature modeset/moduli"
    ui_say "3) Ripara forzature Radeon note"
    ui_say "4) Mostra errori DRM/GNOME recenti (filtrati)"
    ui_say "5) Rigenera initramfs + GRUB (senza cambiare parametri)"
    nav_footer
    read_choice "Scelta: " c
    nav_choice "$c"; case $? in 90) return 0;;91) return 0;;99) return 99;; esac
    case "$c" in
      1) lspci -k 2>/dev/null | grep -EA4 'VGA|3D|Display' || true; systemctl status systemd-modules-load.service --no-pager -l 2>&1 | tail -40 || true ;;
      2) found="$(forced_gpu_settings)"; [[ -n "$found" ]] && say "$found" || ok "Nessuna forzatura nota." ;;
      3) track_action "GPU Radeon" repair_radeon_forcing ;;
      4) gpu_log_summary ;;
      5) track_action "Rigenerazione initramfs e GRUB" confirmed_action "Rigenerare initramfs e GRUB?" "N" regenerate_initramfs_and_grub ;;
      *) warn "Scelta non valida."; continue ;;
    esac
    pause_nav; [[ $? -eq 99 ]] && return 99
    (( REQUEST_MAIN )) && return 0
  done
}


repair_fstab_external() {
  local line src mnt fstype opts rest tmp tmp_new changed=0 manual=0 answer reload_failed=0
  local -a targets=()
  while IFS=$'\t' read -r line src mnt fstype opts rest; do
    [[ -n "$src" ]] || continue
    [[ ",$opts," == *,nofail,* ]] && continue
    if fstab_entry_is_auto_safe "$src" "$mnt" "$fstype" "$opts"; then
      targets+=("$line|$src|$mnt|$fstype|$opts|$rest")
    else
      if [[ "$mnt" == /mnt/* ]]; then
        diag_warn "riga $line $mnt senza nofail: NON modificata automaticamente perché /mnt può contenere dischi interni."
      else
        diag_warn "riga $line $mnt senza nofail: NON modificata automaticamente (sorgente/fstype non riconosciuti come block-device locale sicuro: $src, $fstype)."
      fi
      manual=$((manual+1))
    fi
  done < <(awk 'BEGIN{OFS="\t"} /^[[:space:]]*#/ || NF<4 {next} ($2 ~ "^/media/" || $2 ~ "^/run/media/" || $2 ~ "^/mnt/") {rest=""; for(i=5;i<=NF;i++) rest=rest (i==5?"":" ") $i; print NR,$1,$2,$3,$4,rest}' /etc/fstab 2>/dev/null)


  if ((${#targets[@]}==0)); then
    (( manual )) && info "Nessuna voce auto-modificabile; revisiona manualmente le voci /mnt segnalate." || ok "Nessuna voce esterna problematica auto-modificabile in fstab."
    return 0
  fi


  warn "Voci sotto /media candidate a nofail + timeout:"
  local t; for t in "${targets[@]}"; do IFS='|' read -r line src mnt fstype opts rest <<<"$t"; say "  riga $line: $src -> $mnt ($opts)"; done
  if ! confirm "Aggiungere nofail,x-systemd.device-timeout=3s SOLO a queste voci?" "N"; then warn "Correzione fstab non eseguita su scelta dell'utente."; action_cancel; return $?; fi
  [[ -L /etc/fstab ]] && { err "Rifiuto modifica automatica: /etc/fstab è un symlink."; return 1; }
  backup_file /etc/fstab || return 1
  tmp="$(mktemp)" || return 1
  cp -a /etc/fstab "$tmp" || { rm -f "$tmp"; return 1; }


  for t in "${targets[@]}"; do
    IFS='|' read -r line src mnt fstype opts rest <<<"$t"
    # Sostituzione limitata alla riga/colonna opzioni. Non duplica un timeout
    # x-systemd già scelto dall'amministratore.
    tmp_new="$(mktemp)" || { rm -f -- "$tmp"; return 1; }
    awk -v n="$line" 'NR==n && $0 !~ /^[[:space:]]*#/ {
      if ($4 !~ /(^|,)nofail(,|$)/) $4=$4 ",nofail"
      if ($4 !~ /(^|,)x-systemd\.device-timeout=/) $4=$4 ",x-systemd.device-timeout=3s"
    } {print}' "$tmp" > "$tmp_new" || { rm -f -- "$tmp" "$tmp_new"; return 1; }
    if ! mv -- "$tmp_new" "$tmp"; then
      rm -f -- "$tmp" "$tmp_new"
      err "Preparazione fstab fallita: sostituzione del file temporaneo non riuscita. Nessuna modifica applicata."
      return 1
    fi
    changed=1
  done


  # Validazione sintattica/non distruttiva del file candidato. findmnt --verify
  # considera errore anche un disco rimovibile assente, quindi qui usiamo mount
  # in fake mode (-f): analizza la tabella senza montare nulla.
  if ! mount -a -f -T "$tmp" >/dev/null 2>>"$DEBUG_LOG"; then
    err "La configurazione fstab proposta non supera la validazione fake di mount: nessuna scrittura applicata."
    rm -f "$tmp"; return 1
  fi
  if (( DRY_RUN )); then say "[DRY-RUN][DIFF] /etc/fstab"; diff -u /etc/fstab "$tmp" || true
  else
    if ! safe_replace_existing_file /etc/fstab "$tmp"; then rm -f "$tmp"; err "Scrittura atomica /etc/fstab fallita."; return 1; fi
    CHANGE_COUNT=$((CHANGE_COUNT+1)); log_change "Aggiunto nofail/timeout a mount /media selezionati"; show_file_diff /etc/fstab | tee -a "$DEBUG_LOG" >/dev/null
    run_cmd systemctl daemon-reload || { err "fstab scritto, ma daemon-reload è fallito: configurazione runtime non confermata."; reload_failed=1; }
    findmnt --verify --verbose >/dev/null 2>>"$DEBUG_LOG" || warn "findmnt --verify segnala possibili problemi: controllare il debug log."
  fi
  rm -f "$tmp"
  (( reload_failed )) && return 1
  (( changed )) && action_ok "fstab aggiornato in modo mirato." "Aggiornamento fstab simulato; nessuna modifica applicata."
}




ensure_graphical_target() {
  local current
  current="$(systemctl get-default 2>/dev/null || true)"
  if [[ "$current" == "graphical.target" ]]; then
    ok "graphical.target è già il target predefinito: nessuna modifica necessaria."
    return 0
  fi
  run_cmd systemctl set-default graphical.target || return 1
  mark_reboot
  action_ok "graphical.target impostato come target predefinito." "graphical.target verrebbe impostato come target predefinito; nessuna modifica applicata."
}


boot_log_summary() {
  local failed tmp filtered line src mnt fs opts _dump _pass uuid timeout unit state
  say "Unità systemd fallite:"
  failed="$(systemctl --failed --no-legend --plain 2>/dev/null || true)"
  if [[ -n "$failed" ]]; then say "$failed"; else ok "Nessuna unità systemd in stato failed."; fi


  tmp="$(mktemp)" || { err "Impossibile creare file temporaneo per il journal boot."; return 1; }
  filtered="$(mktemp)" || { rm -f -- "$tmp"; err "Impossibile creare file temporaneo per il journal boot."; return 1; }
  journalctl -b -p err..alert --no-pager 2>/dev/null > "$tmp" || true
  cp -- "$tmp" "$filtered"


  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    local matched=0
    while read -r src mnt fs opts _dump _pass; do
      [[ "$src" == UUID=* ]] || continue
      uuid="${src#UUID=}"; uuid="${uuid%\"}"; uuid="${uuid#\"}"
      if [[ "$line" == *"$uuid"* ]]; then
        matched=1; timeout="$(fstab_timeout_option "$opts" 2>/dev/null || true)"
        if [[ ",$opts," == *,nofail,* ]]; then
          if [[ -n "$timeout" ]]; then
            diag_warn "Timeout dispositivo per $mnt ($uuid): protetto da nofail + timeout $timeout; boot non bloccato."
          else
            diag_warn "Timeout dispositivo per $mnt ($uuid): nofail evita il blocco definitivo ma non è configurato un timeout breve esplicito."
          fi
        else
          diag_err "Timeout dispositivo per $mnt ($uuid) SENZA nofail: può bloccare/rallentare il boot."
        fi
        break
      fi
    done < <(awk '!/^[[:space:]]*#/ && NF>=4 {print $1,$2,$3,$4,$5,$6}' /etc/fstab 2>/dev/null)
    (( matched )) || diag_warn "Timeout dispositivo non correlato a fstab: $line"
  done < <(grep -E 'Timed out waiting for device' "$tmp" || true)


  grep -Eq 'ACPI BIOS Error.*_BCL|ACPI Error:.*_BCL' "$tmp" && info "Errori ACPI _BCL rilevati: tipicamente firmware/BIOS; classificati non bloccanti se il desktop è avviato."
  grep -Eq 'NetworkManager.*session-monitor: failed to create systemd-logind monitor' "$tmp" && info "NetworkManager session-monitor/systemd-logind: evento transitorio non bloccante rilevato."
  grep -Eq 'Failed to start app-gnome-ubuntu.*report.*scope|ubuntu-report-on-upgrade' "$tmp" && info "ubuntu-report-on-upgrade scope fallito: componente secondario, nessun impatto sul boot desktop."


  # Se una unità risultava fallita durante il boot ma adesso è active, l'evento
  # è recuperato: resta visibile come INFO e non viene contato tra gli errori attuali.
  while IFS= read -r unit; do
    [[ -n "$unit" ]] || continue
    state="$(systemctl is-active "$unit" 2>/dev/null || true)"
    if [[ "$state" == "active" ]]; then
      info "$unit ha avuto un errore durante il boot ma è ora active (running): evento recuperato/non bloccante."
      grep -Fv -- "$unit" "$filtered" > "$filtered.new" || true
      mv -f -- "$filtered.new" "$filtered"
    fi
  done < <(grep -Eo 'Failed to start [^ ]+\.service' "$tmp" | sed -E 's/^Failed to start //' | sort -u)


  say "Errori boot realmente rilevanti dopo classificazione:"
  grep -Evi 'UFW BLOCK|sudo\[|COMMAND=|vmware|Failed to reopen .*/dev/dri/card[0-9]+.*Invalid argument|Theme parser error|DING:|Timed out waiting for device|ACPI BIOS Error.*_BCL|ACPI Error:.*_BCL|NetworkManager.*session-monitor: failed to create systemd-logind monitor|ubuntu-report-on-upgrade|Failed to start app-gnome-ubuntu.*report.*scope' "$filtered" |
    grep -Ei 'systemd|mount|fsck|filesystem|ext4|xfs|btrfs|I/O error|initramfs|grub|display-manager|lightdm|gdm|modules-load|amdgpu|i915|drm|ACPI' | tail -60 > "$tmp.serious" || true
  if [[ -s "$tmp.serious" ]]; then cat "$tmp.serious"
  else ok "Nessun ulteriore errore boot critico/rilevante nel journal filtrato."; fi
  rm -f "$tmp" "$filtered" "$filtered.new" "$tmp.serious"
}




boot_fstab_menu() {
  local c current
  while true; do
    REQUEST_MAIN=0
    ui_title "BOOT / fstab"
    ui_say "1) Analizza fstab e mount esterni"
    ui_say "2) Proteggi mount esterni con nofail"
    ui_say "3) Controlla/imposta graphical.target"
    ui_say "4) Mostra errori boot correnti (filtrati)"
    nav_footer
    read_choice "Scelta: " c
    nav_choice "$c"; case $? in 90) return 0;;91) return 0;;99) return 99;; esac
    case "$c" in
      1) external_fstab_diagnostics ;;
      2) track_action "fstab esterni" repair_fstab_external ;;
      3)
        current="$(systemctl get-default 2>/dev/null || true)"
        say "Default target: $current"
        if [[ "$current" == "graphical.target" ]]; then
          ok "graphical.target è già corretto: nessuna operazione proposta."
        else
          (( IN_RECOVERY )) && info "Sei in recovery: verifica comunque che il target persistente desiderato sia graphical.target."
          track_action "graphical.target" confirmed_action "Impostare graphical.target come target predefinito?" "N" ensure_graphical_target
        fi
        ;;
      4) boot_log_summary ;;
      *) warn "Scelta non valida."; continue ;;
    esac
    pause_nav; [[ $? -eq 99 ]] && return 99
    (( REQUEST_MAIN )) && return 0
  done
}




# -----------------------------------------------------------------------------
# Bootloader / GRUB / initramfs (v0.3.x)
# -----------------------------------------------------------------------------
# Filosofia: diagnosi ricca, riparazioni bootloader solo su richiesta esplicita,
# nessuna assunzione fissa su /dev/sda o /dev/sda1, rifiuto automatico dei casi
# ambigui (multi-disco, stack storage complessi, ESP non montata, architetture non
# supportate). Il DRY-RUN mostra i comandi ma non tocca bootloader/NVRAM.


boot_mode_detect() {
  if [[ -d /sys/firmware/efi ]]; then printf 'UEFI\n'; else printf 'LEGACY-BIOS\n'; fi
}


boot_arch_grub_target() {
  case "$(uname -m 2>/dev/null || true)" in
    x86_64|amd64) printf 'x86_64-efi\n' ;;
    aarch64|arm64) printf 'arm64-efi\n' ;;
    *) return 1 ;;
  esac
}


secure_boot_state() {
  local out
  command -v mokutil >/dev/null 2>&1 || { printf 'non-disponibile\n'; return 0; }
  out="$(mokutil --sb-state 2>&1 || true)"
  if grep -qiE 'SecureBoot enabled|Secure Boot enabled' <<<"$out"; then printf 'enabled\n'
  elif grep -qiE 'SecureBoot disabled|Secure Boot disabled' <<<"$out"; then printf 'disabled\n'
  else printf 'unknown\n'; fi
}


boot_root_source() {
  local src
  src="$(findmnt -Unro SOURCE --target / 2>/dev/null | head -n1)"
  src="${src%%\[*}"
  [[ -n "$src" ]] || return 1
  printf '%s\n' "$src"
}


boot_boot_source() {
  local src
  # -U elimina i mountpoint duplicati e --target seleziona il path visibile;
  # il match posizionale può elencare prima un mount sottostante nascosto.
  src="$(findmnt -Unro SOURCE --target /boot 2>/dev/null | head -n1)"
  src="${src%%\[*}"
  [[ -n "$src" ]] || src="$(boot_root_source 2>/dev/null || true)"
  [[ -n "$src" ]] || return 1
  printf '%s\n' "$src"
}


boot_parent_disks_for_source() {
  local src="${1:-}" out
  [[ -n "$src" && "$src" == /dev/* ]] || return 1
  command -v lsblk >/dev/null 2>&1 || return 1
  out="$(lsblk -s -nro PATH,TYPE -- "$src" 2>/dev/null | awk '$2=="disk"{print $1}' | sort -u)"
  [[ -n "$out" ]] || return 1
  printf '%s\n' "$out"
}


boot_esp_source() {
  local src
  mountpoint -q -- /boot/efi || return 1
  src="$(findmnt -Unro SOURCE --target /boot/efi 2>/dev/null | head -n1)"
  src="${src%%\[*}"
  [[ -n "$src" ]] || return 1
  printf '%s\n' "$src"
}


boot_esp_fstype() { mountpoint -q -- /boot/efi || return 1; findmnt -Unro FSTYPE --target /boot/efi 2>/dev/null | head -n1; }
boot_esp_options() { mountpoint -q -- /boot/efi || return 1; findmnt -Unro OPTIONS --target /boot/efi 2>/dev/null | head -n1; }


boot_esp_is_rw_vfat() {
  local fs opts
  fs="$(boot_esp_fstype 2>/dev/null || true)"
  opts="$(boot_esp_options 2>/dev/null || true)"
  [[ "$fs" == vfat || "$fs" == fat || "$fs" == msdos ]] || return 1
  tr ',' '\n' <<<"$opts" | grep -qx 'rw'
}


boot_parttype_of() {
  local dev="$1" t
  t="$(lsblk -nro PARTTYPE -- "$dev" 2>/dev/null | head -n1)"
  if [[ -z "$t" ]] && command -v blkid >/dev/null 2>&1; then
    t="$(blkid -p -s PART_ENTRY_TYPE -o value -- "$dev" 2>/dev/null | head -n1)"
  fi
  tr '[:upper:]' '[:lower:]' <<<"$t"
}


boot_disk_pttype_of() {
  local disk="$1" t
  t="$(lsblk -dnro PTTYPE -- "$disk" 2>/dev/null | head -n1)"
  if [[ -z "$t" ]] && command -v blkid >/dev/null 2>&1; then
    t="$(blkid -p -s PTTYPE -o value -- "$disk" 2>/dev/null | head -n1)"
  fi
  printf '%s\n' "$t"
}


boot_esp_has_gpt_type() {
  local src parttype
  src="$(boot_esp_source 2>/dev/null || true)"
  [[ -n "$src" ]] || return 1
  parttype="$(boot_parttype_of "$src" 2>/dev/null || true)"
  [[ "$parttype" == 'c12a7328-f81f-11d2-ba4b-00a0c93ec93b' ]]
}


boot_nvram_available() {
  [[ "$(boot_mode_detect)" == UEFI ]] || return 1
  command -v efibootmgr >/dev/null 2>&1 || return 1
  efibootmgr >/dev/null 2>&1
}


boot_ubuntu_nvram_entry_present() {
  boot_nvram_available || return 1
  efibootmgr -v 2>/dev/null | grep -Eqi 'Boot[0-9A-Fa-f]{4}.*Ubuntu.*\\EFI\\ubuntu\\(shimx64|grubx64)\.efi'
}


boot_installed_kernel_versions() {
  local f
  shopt -s nullglob
  for f in /boot/vmlinuz-*; do
    [[ -f "$f" ]] || continue
    printf '%s\n' "${f#/boot/vmlinuz-}"
  done | sort -V -u
  shopt -u nullglob
}


boot_initramfs_verify() {
  local img="$1" verifier_seen=0
  [[ -s "$img" ]] || return 1
  if command -v lsinitramfs >/dev/null 2>&1; then
    verifier_seen=1
    lsinitramfs "$img" >/dev/null 2>&1 && return 0
  fi
  if command -v lsinitrd >/dev/null 2>&1; then
    verifier_seen=1
    lsinitrd "$img" >/dev/null 2>&1 && return 0
  fi
  (( verifier_seen )) && return 1
  # Fallback prudente solo quando nessun parser initramfs è disponibile:
  # esistenza + dimensione non banale, senza assumere compressione/generatore.
  [[ "$(stat -c %s "$img" 2>/dev/null || echo 0)" -gt 1048576 ]]
}


boot_grub_cfg_verify() {
local cfg="/boot/grub/grub.cfg" v found=0
  [[ -s "$cfg" ]] || return 1
  # In rescue/chroot il kernel di uname -r può essere diverso da quello installato.
  command -v grub-script-check >/dev/null 2>&1 || return 1
  grub-script-check "$cfg" >/dev/null 2>&1 || return 1
  while IFS= read -r v; do
    [[ -n "$v" ]] || continue
    if grep -Fq -- "vmlinuz-$v" "$cfg"; then found=1; break; fi
  done < <(boot_installed_kernel_versions)
  (( found == 1 ))
}


boot_bios_grub_partition_present() {
  local disk="$1" guid='21686148-6449-6e6f-744e-656564454649' part t
  while IFS= read -r part; do
    [[ -n "$part" ]] || continue
    t="$(boot_parttype_of "$part" 2>/dev/null || true)"
    [[ "$t" == "$guid" ]] && return 0
  done < <(lsblk -lnpo PATH,TYPE -- "$disk" 2>/dev/null | awk '$2=="part"{print $1}')
  return 1
}


boot_grub_package_summary() {
  dpkg-query -W -f='${db:Status-Abbrev} ${Package} ${Version}\n' \
    'grub*' 'shim*' 2>/dev/null | grep '^ii ' | sort || true
}


boot_kernel_initramfs_diagnosis() {
  local current v initrd found=0 broken=0
  title "KERNEL + INITRAMFS"
  current="$(uname -r 2>/dev/null || true)"
  say "Kernel in esecuzione: ${current:-non rilevato}"
  if [[ -n "$current" && -s "/boot/vmlinuz-$current" ]]; then ok "Kernel corrente presente in /boot."
  else diag_err "Immagine del kernel corrente non trovata in /boot: /boot/vmlinuz-${current:-?}"; broken=1; fi


  while IFS= read -r v; do
    [[ -n "$v" ]] || continue
    found=1; initrd="/boot/initrd.img-$v"
    if [[ -s "$initrd" ]]; then
      if boot_initramfs_verify "$initrd"; then ok "$v: kernel + initramfs leggibile/verificabile."
      else diag_err "$v: initramfs presente ma verifica archivio fallita: $initrd"; broken=1; fi
    else
      diag_err "$v: initramfs mancante: $initrd"; broken=1
    fi
  done < <(boot_installed_kernel_versions)
  (( found )) || { diag_err "Nessuna immagine vmlinuz-* rilevata in /boot."; return 1; }


  say "Link gestiti in /boot:"
  ls -l /boot/vmlinuz /boot/vmlinuz.old /boot/initrd.img /boot/initrd.img.old 2>/dev/null || info "Alcuni link kernel in /boot non sono presenti: non sempre è un errore."
  if compgen -G '/vmlinuz*' >/dev/null || compgen -G '/initrd.img*' >/dev/null; then
    local stale=0 f
    for f in /vmlinuz /vmlinuz.old /initrd.img /initrd.img.old; do
      [[ -L "$f" ]] || continue
      readlink -e "$f" >/dev/null 2>&1 || { diag_warn "Symlink legacy rotto nella root: $f -> $(readlink "$f" 2>/dev/null || true)"; stale=1; }
    done
    (( stale )) || info "Nessun symlink kernel rotto rilevato nella root."
  fi
  (( broken == 0 ))
}


boot_grub_config_diagnosis() {
  local cfg="/boot/grub/grub.cfg" root_src root_probe root_fs current v fallback_count=0
  title "CONFIGURAZIONE GRUB"
  command -v grub-install >/dev/null 2>&1 && say "$(grub-install --version 2>/dev/null || true)" || diag_warn "grub-install non disponibile."
  root_src="$(boot_root_source 2>/dev/null || true)"; say "Root attuale: ${root_src:-non determinata}"
  if command -v grub-probe >/dev/null 2>&1; then
    root_probe="$(grub-probe -t device / 2>/dev/null || true)"
    root_fs="$(grub-probe -t fs / 2>/dev/null || true)"
    [[ -n "$root_probe" ]] && ok "grub-probe root: $root_probe (fs=${root_fs:-?})" || diag_err "grub-probe non riesce a identificare la root."
  else diag_warn "grub-probe non disponibile."; fi


  [[ -r /etc/default/grub ]] && ok "/etc/default/grub presente." || diag_warn "/etc/default/grub assente/non leggibile."
  if [[ -s "$cfg" ]]; then
    if boot_grub_cfg_verify; then ok "grub.cfg presente, sintatticamente/coerentemente verificato."
    else diag_err "grub.cfg presente ma non supera la verifica (sintassi o kernel corrente assente)."; fi
    {
      echo "[GRUB MENU ENTRIES RAW]"
      grep -E '^[[:space:]]*(menuentry|submenu) ' "$cfg" 2>/dev/null | head -80 || true
      echo "[END GRUB MENU ENTRIES RAW]"
    } >> "$DEBUG_LOG"
    current="$(uname -r 2>/dev/null || true)"
    if [[ -n "$current" ]] && grep -Fq "Ubuntu, with Linux $current" "$cfg" 2>/dev/null; then
      ok "Kernel corrente $current presente nel menu GRUB."
    else
      diag_warn "Kernel corrente ${current:-?} non riconosciuto nelle menuentry GRUB."
    fi
    while IFS= read -r v; do
      [[ -n "$v" && "$v" != "$current" ]] || continue
      if grep -Fq "Ubuntu, with Linux $v" "$cfg" 2>/dev/null; then
        ok "Kernel fallback $v presente nel menu GRUB."
        fallback_count=$((fallback_count+1))
      fi
    done < <(boot_installed_kernel_versions)
    (( fallback_count > 0 )) || info "Nessun kernel fallback aggiuntivo rilevato nel menu GRUB."
    grep -Fq '(recovery mode)' "$cfg" 2>/dev/null && ok "Recovery mode presente nel menu GRUB." || info "Recovery mode non rilevato nel menu GRUB."
    grep -Fq 'Windows Boot Manager' "$cfg" 2>/dev/null && ok "Windows Boot Manager presente nel menu GRUB." || info "Windows Boot Manager non rilevato nel menu GRUB."
    grep -Fq 'UEFI Firmware Settings' "$cfg" 2>/dev/null && ok "UEFI Firmware Settings presente nel menu GRUB." || true
  else diag_err "$cfg assente o vuoto."; fi


  if pkg_installed grub-customizer; then diag_warn "grub-customizer installato: configurazioni personalizzate possono alterare la generazione di grub.cfg."
  else info "grub-customizer non risulta installato."; fi
  {
    echo "[GRUB/SHIM PACKAGES RAW]"
    boot_grub_package_summary
    echo "[END GRUB/SHIM PACKAGES RAW]"
  } >> "$DEBUG_LOG"
  info "Elenco completo menuentry e pacchetti GRUB/shim salvato nel debug log."
}


boot_efi_diagnosis() {
  local mode esp fs opts sb entry_out raw_out boot_current boot_order ubuntu_id windows_id bad=0
  title "EFI / ESP / SECURE BOOT"
  mode="$(boot_mode_detect)"; say "Modalità avvio corrente: $mode"
  if [[ "$mode" != UEFI ]]; then
    info "Sistema avviato in Legacy BIOS: diagnosi EFI non applicabile alla sessione corrente."
    return 0
  fi
  sb="$(secure_boot_state)"; say "Secure Boot: $sb"
  esp="$(boot_esp_source 2>/dev/null || true)"
  if [[ -z "$esp" ]]; then diag_err "/boot/efi non è montato: riparazione UEFI automatica bloccata."; return 1; fi
  fs="$(boot_esp_fstype 2>/dev/null || true)"; opts="$(boot_esp_options 2>/dev/null || true)"
  say "ESP montata: $esp -> /boot/efi ($fs, $opts)"
  if boot_esp_is_rw_vfat; then ok "ESP FAT montata in lettura/scrittura."
  else diag_err "ESP non FAT/vfat oppure non montata rw."; bad=1; fi
  if boot_esp_has_gpt_type; then ok "Tipo partizione GPT EFI System Partition riconosciuto."
  else diag_warn "PARTTYPE EFI standard non confermato; può essere un limite del metadata/probe, verificare prima di riparare."; fi


  if [[ -s /boot/efi/EFI/ubuntu/shimx64.efi || -s /boot/efi/EFI/ubuntu/grubx64.efi || -s /boot/efi/EFI/ubuntu/shimaa64.efi || -s /boot/efi/EFI/ubuntu/grubaa64.efi ]]; then
    ok "File bootloader Ubuntu presenti nella ESP."
  else diag_err "Nessun bootloader Ubuntu noto trovato in /boot/efi/EFI/ubuntu/."; bad=1; fi


  if boot_nvram_available; then
    entry_out="$(efibootmgr 2>/dev/null || true)"
    raw_out="$(efibootmgr -v 2>/dev/null || true)"
    {
      echo "[EFI NVRAM RAW - efibootmgr -v]"
      printf '%s\n' "$raw_out"
      echo "[END EFI NVRAM RAW]"
    } >> "$DEBUG_LOG"
    boot_current="$(awk -F': ' '/^BootCurrent:/{print $2; exit}' <<<"$entry_out")"
    boot_order="$(awk -F': ' '/^BootOrder:/{print $2; exit}' <<<"$entry_out")"
    ubuntu_id="$(sed -n -E 's/^Boot([0-9A-Fa-f]{4})\*?[[:space:]]+Ubuntu([[:space:]].*)?$/\1/p' <<<"$entry_out" | head -n1)"
    windows_id="$(sed -n -E 's/^Boot([0-9A-Fa-f]{4})\*?[[:space:]]+Windows Boot Manager([[:space:]].*)?$/\1/p' <<<"$entry_out" | head -n1)"
    say "Boot corrente: ${boot_current:-non rilevato}"
    say "Ordine NVRAM: ${boot_order:-non rilevato}"
    if boot_ubuntu_nvram_entry_present; then
      [[ -n "$ubuntu_id" ]] && ok "Entry NVRAM Ubuntu rilevata (Boot$ubuntu_id)." || ok "Entry NVRAM Ubuntu rilevata."
    else
      diag_warn "Nessuna entry NVRAM Ubuntu riconosciuta con percorso EFI Ubuntu valido."
    fi
    [[ -n "$windows_id" ]] && ok "Windows Boot Manager rilevato (Boot$windows_id)." || info "Windows Boot Manager non rilevato in NVRAM."
    info "Device path e dati esadecimali NVRAM salvati solo nel debug log."
  else
    diag_warn "NVRAM EFI non leggibile con efibootmgr: in recovery/chroot può essere normale; nessuna modifica NVRAM verrà proposta automaticamente."
  fi
  (( bad == 0 ))
}


boot_legacy_diagnosis() {
  local mode root bootsrc disks bootdisks count bootcount disk bootdisk pttype bad=0
  title "LEGACY BIOS"
  mode="$(boot_mode_detect)"; say "Modalità avvio corrente: $mode"
  [[ "$mode" == LEGACY-BIOS ]] || { info "Sessione avviata in UEFI: diagnosi riparazione BIOS non applicabile."; return 0; }
  root="$(boot_root_source 2>/dev/null || true)"; bootsrc="$(boot_boot_source 2>/dev/null || true)"
  say "Root: ${root:-non determinata}"; say "/boot: ${bootsrc:-non determinata}"
  disks="$(boot_parent_disks_for_source "$root" 2>/dev/null || true)"; count="$(grep -c . <<<"$disks" 2>/dev/null || true)"
  bootdisks="$(boot_parent_disks_for_source "$bootsrc" 2>/dev/null || true)"; bootcount="$(grep -c . <<<"$bootdisks" 2>/dev/null || true)"
  if [[ "$count" != 1 || "$bootcount" != 1 ]]; then
    diag_warn "Disco fisico di root o /boot ambiguo/non determinabile (root=$count, boot=$bootcount): riparazione BIOS automatica bloccata."
    [[ -n "$disks" ]] && say "Dischi root: $disks"; [[ -n "$bootdisks" ]] && say "Dischi /boot: $bootdisks"; return 1
  fi
  disk="$disks"; bootdisk="$bootdisks"
  if [[ "$disk" != "$bootdisk" ]]; then
    diag_warn "Root e /boot risultano su dischi diversi ($disk vs $bootdisk): non scelgo automaticamente dove installare GRUB BIOS."
    return 1
  fi
  pttype="$(boot_disk_pttype_of "$disk" 2>/dev/null || true)"
  say "Disco candidato: $disk ($(lsblk -dnro SIZE,MODEL -- "$disk" 2>/dev/null || true)); tabella=${pttype:-?}"
  if [[ "$pttype" == gpt ]]; then
    if boot_bios_grub_partition_present "$disk"; then ok "Partizione BIOS Boot GPT rilevata."
    else diag_err "GPT senza BIOS Boot partition riconoscibile: grub-install i386-pc sarebbe rischioso."; bad=1; fi
  elif [[ "$pttype" == dos || "$pttype" == msdos ]]; then ok "Tabella MBR/DOS compatibile con installazione GRUB BIOS standard."
  else diag_warn "Tipo tabella partizioni non riconosciuto: ${pttype:-vuoto}."; bad=1; fi
  (( bad == 0 ))
}
boot_chain_diagnosis() {
  local mode root disks
  title "DIAGNOSI COMPLETA CATENA DI BOOT"
  mode="$(boot_mode_detect)"; root="$(boot_root_source 2>/dev/null || true)"; disks="$(boot_parent_disks_for_source "$root" 2>/dev/null || true)"
  say "Modalità firmware: $mode"
  say "Root: ${root:-non determinata}"
  say "Disco/i antenato/i root: ${disks//$'\n'/, }"
  say "Target systemd: $(systemctl get-default 2>/dev/null || echo non-disponibile)"
  boot_kernel_initramfs_diagnosis || true
  boot_grub_config_diagnosis || true
  if [[ "$mode" == UEFI ]]; then boot_efi_diagnosis || true; else boot_legacy_diagnosis || true; fi
  title "UNITÀ SYSTEMD FALLITE"
  systemctl --failed --no-pager --plain 2>/dev/null || true
  info "La diagnosi bootloader non avvia mai riparazioni automatiche."
}


boot_backup_space_ok() {
local need_kb=0 avail_kb p size
  for p in "$@"; do
    [[ -e "$p" || -L "$p" ]] || continue
    size="$(du -sk -- "$p" 2>/dev/null | awk 'NR==1 {print $1}')"
    [[ "$size" =~ ^[0-9]+$ ]] || return 1
    need_kb=$((need_kb + size))
  done
  need_kb=$((need_kb + need_kb/4 + 16384))
  avail_kb="$(df -Pk "$BACKUP_ROOT" 2>/dev/null | awk 'NR==2{print $4}')"
  [[ "$avail_kb" =~ ^[0-9]+$ ]] || return 1
  (( avail_kb >= need_kb ))
}


boot_initramfs_space_ok() {
local largest_kb=0 size avail_kb need_kb f
  shopt -s nullglob
  for f in /boot/initrd.img-*; do
    size="$(du -k -- "$f" 2>/dev/null | awk 'NR==1 {print $1}')"
    [[ "$size" =~ ^[0-9]+$ ]] || { shopt -u nullglob; return 1; }
    (( size > largest_kb )) && largest_kb=$size
  done
  shopt -u nullglob
  (( largest_kb > 0 )) || largest_kb=131072
  need_kb=$((largest_kb*2 + 65536))
  avail_kb="$(df -Pk /boot 2>/dev/null | awk 'NR==2{print $4}')"
  [[ "$avail_kb" =~ ^[0-9]+$ ]] || return 1
  (( avail_kb >= need_kb ))
}


boot_confirm_phrase() {
  local prompt="$1" phrase="$2" answer=""
  ui_say "$prompt"
  ui_say "Per confermare digita esattamente: $phrase"
  read_choice "> " answer token
  if [[ "$answer" == "$phrase" ]]; then log_decision "Conferma forte accettata: $phrase"; return 0; fi
  warn "Conferma forte non valida: operazione annullata."
  log_decision "Conferma forte rifiutata/errata per: $phrase"
  return 1
}


boot_grub_cfg_history_backup() {
  local parent=/boot/grub path backup state
  if [[ -n "${BACKUP_MAP[$parent]+registered}" ]]; then
    while IFS=$'\t' read -r path backup state; do
      [[ "$path" == "$parent" ]] || continue
      manifest_entry_valid "$BACKUP_DIR" "$path" "$backup" "$state" || { err "Snapshot storico GRUB non valido."; return 1; }
      if (( ! DRY_RUN )) && [[ "$state" == present && ( ! -d "$backup" || -L "$backup" ) ]]; then
        err "Snapshot storico GRUB mancante o non utilizzabile come directory."; return 1
      fi
      # Il manifest conserva il solo padre già registrato.
      backup_file "$parent"
      return $?
    done < "$MANIFEST"
    err "Snapshot storico GRUB non coerente con il manifest."; return 1
  fi
  backup_file /boot/grub/grub.cfg
}


boot_require_writable_directory() {
  local directory="$1" options
  if (( DRY_RUN )); then return 0; fi
  if ! options="$(findmnt -Unro OPTIONS --target "$directory" 2>/dev/null)" || [[ -z "$options" || "$options" == *$'\n'* ]]; then
    err "Filesystem di $directory non verificabile: operazione di avvio annullata."
    return 1
  fi
  case ",$options," in
    *,ro,*) err "$directory risiede su un filesystem in sola lettura: nessuna rigenerazione o installazione avviata."; return 1 ;;
    *,rw,*) ;;
    *) err "Stato lettura/scrittura di $directory non determinabile: operazione annullata."; return 1 ;;
  esac
  [[ -d "$directory" && -w "$directory" ]] || { err "Directory $directory non scrivibile: operazione annullata."; return 1; }
}


boot_regenerate_initramfs() {
  local current choice target="${1:-}" preconfirmed="${2:-0}" v initrd mode
  local stage="" index=0 touched_count=0 failed=0 restore_failed=0 versions=()
  title "RIGENERAZIONE INITRAMFS"
  command -v update-initramfs >/dev/null 2>&1 || { err "update-initramfs non disponibile."; return 1; }
  mapfile -t versions < <(boot_installed_kernel_versions)
  ((${#versions[@]})) || { err "Nessun kernel rilevato in /boot."; return 1; }
  current="$(uname -r 2>/dev/null || true)"
  say "Kernel corrente: $current"
  [[ "$preconfirmed" == 0 || "$preconfirmed" == 1 ]] || { err "Conferma interna initramfs non valida."; return 2; }
  case "$target" in
    "")
      say "1) Solo kernel corrente (consigliato)"
      say "2) Tutti i kernel rilevati in /boot"
      read_choice "Scelta [1]: " choice
      [[ -z "$choice" ]] && choice=1
      case "$choice" in 1) target=current;;2) target=all;;0|b|B) action_cancel; return $?;;*) warn "Scelta non valida."; return 2;; esac
      ;;
    current|all) ;;
    *) err "Selezione kernel interna non valida."; return 2 ;;
  esac
  if [[ "$target" == current ]]; then
    [[ -s "/boot/vmlinuz-$current" ]] || { err "Kernel corrente non presente in /boot; non rigenero initramfs."; return 1; }
    versions=("$current")
  fi
  boot_require_writable_directory /boot || return 1
  # Spazio per backup storico e snapshot dello stato immediatamente precedente.
  boot_backup_space_ok "${versions[@]/#/\/boot\/initrd.img-}" "${versions[@]/#/\/boot\/initrd.img-}" || { err "Spazio backup insufficiente per snapshot e rollback initramfs."; return 1; }
  boot_initramfs_space_ok || { err "Spazio libero su /boot insufficiente per rigenerare initramfs con margine di sicurezza."; return 1; }
  if [[ "$preconfirmed" != 1 ]]; then confirm "Rigenerare initramfs per: ${versions[*]} ?" "N" || { action_cancel; return $?; }; fi
  for v in "${versions[@]}"; do backup_file "/boot/initrd.img-$v" || return 1; done
  if (( ! DRY_RUN )); then
    stage="$(mktemp -d "$BACKUP_DIR/.initramfs-op.XXXXXXXX")" || { err "Snapshot operativo initramfs non disponibile."; return 1; }
    for v in "${versions[@]}"; do
      initrd="/boot/initrd.img-$v"
      if ! boot_snapshot_item_capture "$initrd" "$stage/item$index"; then
        rm -rf -- "$stage"; err "Snapshot operativo initramfs incompleto: nessuna rigenerazione avviata."; return 1
      fi
      index=$((index+1))
    done
  fi
  for v in "${versions[@]}"; do
    initrd="/boot/initrd.img-$v"; touched_count=$((touched_count+1))
    [[ -e "$initrd" ]] && mode=-u || mode=-c
    if ! run_cmd update-initramfs "$mode" -k "$v"; then
      err "update-initramfs fallito per $v."; failed=1; break
    fi
    if (( ! DRY_RUN )); then
      if boot_initramfs_verify "$initrd"; then ok "Initramfs $v rigenerato e verificato."
      else err "Initramfs $v non supera la verifica post-generazione."; failed=1; break; fi
    fi
  done
  if (( failed )); then
    if (( ! DRY_RUN )); then
      for ((index=touched_count-1; index>=0; index--)); do
        initrd="/boot/initrd.img-${versions[$index]}"
        boot_snapshot_item_restore "$initrd" "$stage/item$index" || { crit "Ripristino operativo initramfs fallito per $initrd."; restore_failed=1; }
      done
      if (( restore_failed )); then crit "Snapshot operativi conservati per recupero manuale: $stage"
      else rm -rf -- "$stage" || warn "Snapshot operativo conservato in $stage."; fi
    fi
    return 1
  fi
  [[ -z "$stage" ]] || rm -rf -- "$stage" || warn "Snapshot operativo conservato in $stage."
  action_ok "Rigenerazione initramfs completata con verifica." "Rigenerazione initramfs simulata; nessuna modifica applicata."
}


boot_regenerate_grub_cfg() {
  local cfg=/boot/grub/grub.cfg preconfirmed="${1:-0}" planned_parent="${2:-0}" stage="" failed=0
  [[ "$preconfirmed" == 0 || "$preconfirmed" == 1 ]] || { err "Conferma interna GRUB non valida."; return 2; }
  [[ "$planned_parent" == 0 || "$planned_parent" == 1 ]] || { err "Piano interno GRUB non valido."; return 2; }
  title "RIGENERA grub.cfg"
  command -v update-grub >/dev/null 2>&1 || { err "update-grub non disponibile."; return 1; }
  if [[ ! -d /boot/grub ]]; then
    if (( DRY_RUN )) && [[ "$planned_parent" == 1 ]]; then info "[DRY-RUN] /boot/grub verrebbe creato dal grub-install simulato."
    else err "/boot/grub non esiste: operazione bloccata."; return 1; fi
  fi
  boot_require_writable_directory /boot/grub || return 1
  boot_backup_space_ok "$cfg" "$cfg" || { err "Spazio backup insufficiente per snapshot e rollback GRUB."; return 1; }
  if [[ "$preconfirmed" != 1 ]]; then confirm "Rigenerare $cfg con update-grub?" "N" || { action_cancel; return $?; }; fi
  boot_grub_cfg_history_backup || return 1
  if (( ! DRY_RUN )); then
    stage="$(mktemp -d "$BACKUP_DIR/.grubcfg-op.XXXXXXXX")" || { err "Snapshot operativo GRUB non disponibile."; return 1; }
    if ! boot_snapshot_item_capture "$cfg" "$stage/item"; then
      rm -rf -- "$stage"; err "Snapshot operativo GRUB incompleto: nessuna rigenerazione avviata."; return 1
    fi
  fi
  if ! run_cmd update-grub; then err "update-grub fallito."; failed=1
  elif (( ! DRY_RUN )); then
    if boot_grub_cfg_verify; then ok "grub.cfg rigenerato e verificato."
    else err "Il nuovo grub.cfg non supera la verifica."; failed=1; fi
  fi
  if (( failed )); then
    if (( ! DRY_RUN )); then
      if boot_snapshot_item_restore "$cfg" "$stage/item"; then rm -rf -- "$stage" || warn "Snapshot operativo conservato in $stage."
      else crit "Ripristino operativo grub.cfg fallito; snapshot conservato in $stage"; fi
    fi
    return 1
  fi
  [[ -z "$stage" ]] || rm -rf -- "$stage" || warn "Snapshot operativo conservato in $stage."
  action_ok "grub.cfg aggiornato; sarà usato dal prossimo avvio." "update-grub simulato; nessuna modifica applicata."
}


boot_snapshot_item_capture() {
  local original="$1" item="$2" digest=- state=absent profile
  [[ ! -L "$original" ]] || return 1
  if [[ -e "$original" ]]; then
    state=present
    profile="$(backup_profile "$original")"
    cp -a -- "$original" "$item" || return 1
    digest="$(backup_verify_copy "$original" "$item" "$profile")" || return 1
  fi
  printf '%s\t%s\n' "$state" "$digest" > "$item.proof"
}


boot_snapshot_item_digest() {
  local path="$1" item="$2" state digest profile actual
  [[ -f "$item.proof" && ! -L "$item.proof" ]] || return 1
  IFS=$'\t' read -r state digest < "$item.proof" || return 1
  case "$state" in
    absent) [[ "$digest" == - && ! -e "$item" && ! -L "$item" ]] || return 1 ;;
    present)
      [[ "$digest" =~ ^[0-9a-f]{64}$ ]] || return 1
      profile="$(backup_profile "$path")"
      actual="$(backup_tree_digest "$item" "$profile")" || return 1
      [[ "$actual" == "$digest" ]] || return 1 ;;
    *) return 1 ;;
  esac
  printf '%s\n' "$digest"
}


boot_snapshot_item_restore() {
  local path="$1" item="$2" state expected
  expected="$(boot_snapshot_item_digest "$path" "$item")" || return 1
  state=present
  [[ "$expected" == - ]] && state=absent
  restore_path_from_backup "$path" "$item" "$state" "$expected"
}


boot_repair_snapshot_capture() {
  local stage="$1" path index=0
  shift
  for path in "$@"; do
    boot_snapshot_item_capture "$path" "$stage/item$index" || return 1
    index=$((index+1))
  done
}


boot_repair_snapshot_restore() {
  local stage="$1" index failed=0
  shift
  local paths=("$@")
  for ((index=0; index<${#paths[@]}; index++)); do
    if ! boot_snapshot_item_digest "${paths[$index]}" "$stage/item$index" >/dev/null; then
      crit "Snapshot operativo non integro: $stage. Ripristino automatico bloccato."
      return 1
    fi
  done
  for ((index=${#paths[@]}-1; index>=0; index--)); do
    if [[ "${paths[$index]}" == /boot/efi/EFI/ubuntu ]] && ! boot_esp_backup_matches "$BACKUP_DIR"; then
      crit "Identità ESP cambiata durante l'operazione. Copia EFI protetta in $stage."
      failed=1
      continue
    fi
    boot_snapshot_item_restore "${paths[$index]}" "$stage/item$index" || { crit "Ripristino operativo fallito per ${paths[$index]}."; failed=1; }
  done
  if (( failed )); then crit "Snapshot operativi conservati per recupero manuale: $stage"; return 1; fi
  rm -rf -- "$stage" || warn "Snapshot operativo conservato in $stage."
  return 0
}


# In presenza di piu ESP, la partizione scelta deve corrispondere alla
# voce Ubuntu attualmente avviata. In caso di ambiguita, nessuna scrittura EFI.
boot_esp_selection_safe() {
  local esp="$1" partuuid candidates count current nvram line lower efi_path
  local esp_type='c12a7328-f81f-11d2-ba4b-00a0c93ec93b'
  command -v lsblk >/dev/null 2>&1 || return 1
  candidates="$(lsblk -arpn -o PATH,TYPE,PARTTYPE 2>/dev/null |
    awk -v t="$esp_type" '$2=="part" && tolower($3)==t {print $1}')" || return 1
  grep -Fxq -- "$esp" <<<"$candidates" || return 1
  count="$(printf '%s\n' "$candidates" | wc -l)"
  [[ "$count" =~ ^[0-9]+$ ]] || return 1
  partuuid="$(boot_esp_unique_partuuid "$esp")" || return 1
  if (( count == 1 )); then
    [[ "$candidates" == "$esp" ]]
    return $?
  fi
  nvram="$(efibootmgr -v 2>/dev/null)" || return 1
  current="$(sed -n -E 's/^BootCurrent:[[:space:]]*([0-9A-Fa-f]{4}).*/\1/p' <<<"$nvram" | head -n1)"
  [[ "$current" =~ ^[0-9A-Fa-f]{4}$ ]] || return 1
  line="$(grep -Ei "^Boot$current([*[:space:]]|$)" <<<"$nvram" | head -n1)"
  lower="$(tr '[:upper:]' '[:lower:]' <<<"$line")"
  efi_path='\efi\ubuntu\'
  [[ "$lower" == *",gpt,$partuuid,"* && "$lower" == *"$efi_path"* ]]
}


boot_probe_partuuid() {
  blkid -p -s PART_ENTRY_UUID -o value -- "$1" 2>/dev/null
}


boot_esp_unique_partuuid() {
  local esp="$1" target_uuid inventory device major_minor kind uuid target_found=0 matched_device=""
  target_uuid="$(boot_esp_partuuid "$esp")" || return 1
  inventory="$(lsblk -arpn -o PATH,MAJ:MIN,TYPE,PARTUUID 2>/dev/null)" || return 1
  while read -r device major_minor kind uuid; do
    [[ "$kind" == part ]] || continue
    # Some loop, removable and recently connected disks lack PARTUUID in udev.
    if [[ -z "$uuid" ]]; then uuid="$(boot_probe_partuuid "$device")" || continue; fi
    [[ "${uuid,,}" == "$target_uuid" ]] || continue
    [[ "$major_minor" =~ ^[0-9]+:[0-9]+$ ]] || return 1
    [[ -z "$matched_device" || "$matched_device" == "$major_minor" ]] || return 1
    matched_device="$major_minor"
    [[ "$device" == "$esp" ]] && target_found=1
  done <<<"$inventory"
  (( target_found )) || return 1
  printf '%s\n' "$target_uuid"
}


boot_esp_partuuid() {
  local id
  id="$(lsblk -dnro PARTUUID -- "$1" 2>/dev/null)" || return 1
  if [[ -z "$id" ]]; then id="$(boot_probe_partuuid "$1")" || return 1; fi
  [[ "$id" =~ ^[[:xdigit:]]{8}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{12}$ ]] || return 1
  printf '%s\n' "${id,,}"
}


boot_esp_backup_matches() {
  local dir="$1" esp partuuid recorded
  [[ -f "$dir/esp.partuuid" && ! -L "$dir/esp.partuuid" ]] || return 1
  IFS= read -r recorded < "$dir/esp.partuuid" || return 1
  esp="$(boot_esp_source)" || return 1
  partuuid="$(boot_esp_unique_partuuid "$esp")" || return 1
  [[ "$recorded" == "$partuuid" ]] && boot_esp_is_rw_vfat && boot_esp_has_gpt_type
}


boot_esp_space_ok() {
  local tree_kb=0 available_kb needed_kb
  if [[ -d /boot/efi/EFI/ubuntu ]]; then
    tree_kb="$(du -sk -- /boot/efi/EFI/ubuntu 2>/dev/null | awk 'NR==1 {print $1}')"
    [[ "$tree_kb" =~ ^[0-9]+$ ]] || return 1
  fi
  available_kb="$(df -Pk /boot/efi 2>/dev/null | awk 'NR==2 {print $4}')"
  [[ "$available_kb" =~ ^[0-9]+$ ]] || return 1
  needed_kb=$((tree_kb*2 + 32768))
  (( available_kb >= needed_kb ))
}


boot_uefi_repair_guided() {
  local mode arch esp sb esp_id nvram_opt="--no-nvram" sb_opt="" had_nvram=0 stage=""
  title "RIPARAZIONE GRUB UEFI GUIDATA"
  mode="$(boot_mode_detect)"; [[ "$mode" == UEFI ]] || { err "Sessione non avviata in UEFI: riparazione UEFI rifiutata."; return 1; }
  arch="$(boot_arch_grub_target 2>/dev/null || true)"; [[ "$arch" == x86_64-efi ]] || { err "Riparazione UEFI automatica supportata in v0.3.1 solo su x86_64; arch/target=${arch:-non supportato}."; return 1; }
  command -v grub-install >/dev/null 2>&1 || { err "grub-install non disponibile."; return 1; }
  command -v update-grub >/dev/null 2>&1 || { err "update-grub non disponibile."; return 1; }
  esp="$(boot_esp_source 2>/dev/null || true)"; [[ -n "$esp" ]] || { err "/boot/efi non montato: monta prima la ESP corretta; non scelgo automaticamente una partizione."; return 1; }
  [[ "$esp" == /dev/* ]] || { err "Sorgente ESP non block-device locale: $esp. Riparazione rifiutata."; return 1; }
  boot_esp_is_rw_vfat || { err "ESP deve essere FAT/vfat e montata rw su /boot/efi."; return 1; }
  boot_esp_has_gpt_type || { err "La partizione montata su /boot/efi non ha PARTTYPE EFI standard: riparazione rifiutata."; return 1; }
  boot_esp_selection_safe "$esp" || { err "ESP ambigua o non collegabile in sicurezza alla voce EFI corrente: riparazione UEFI bloccata."; return 1; }
  esp_id="$(boot_esp_unique_partuuid "$esp")" || { err "PARTUUID ESP non verificabile."; return 1; }
  boot_esp_space_ok || { err "Spazio libero sulla ESP insufficiente o non verificabile: riparazione UEFI bloccata."; return 1; }
  [[ -d /boot/grub ]] || { err "/boot/grub assente."; return 1; }
  boot_require_writable_directory /boot/grub || return 1
  sb="$(secure_boot_state)"
  case "$sb" in
    enabled)
      if pkg_installed grub-efi-amd64-signed && pkg_installed shim-signed; then sb_opt="--uefi-secure-boot"
      else err "Secure Boot attivo ma pacchetti signed/shim non presenti: riparazione UEFI rifiutata."; return 1; fi
      ;;
    disabled) ;;
    *) err "Stato Secure Boot non verificabile ($sb): riparazione UEFI bloccata per sicurezza."; return 1 ;;
  esac
  if boot_ubuntu_nvram_entry_present; then had_nvram=1; nvram_opt="--no-nvram"; info "Entry NVRAM Ubuntu già presente: non la modificherò."
  elif boot_nvram_available; then
    diag_warn "Nessuna entry NVRAM Ubuntu riconosciuta. Per massima prudenza la riparazione file userà --no-nvram; l'entry andrà gestita separatamente se necessaria."
  else
    info "NVRAM non accessibile: userò --no-nvram e riparerò solo i file EFI/GRUB."
  fi
  say "ESP: $esp  SecureBoot: $sb  target: $arch"
  say "Comando previsto: grub-install --target=$arch --efi-directory=/boot/efi --bootloader-id=ubuntu --recheck $nvram_opt ${sb_opt:-}"
  boot_backup_space_ok /boot/grub /boot/efi/EFI/ubuntu /boot/grub /boot/efi/EFI/ubuntu || { err "Spazio backup insufficiente per /boot/grub + EFI/ubuntu."; return 1; }
  boot_confirm_phrase "La riparazione riscrive file GRUB/EFI. Non modifica l'ordine NVRAM in v0.3.1." "RIPARA-UEFI" || { action_cancel; return $?; }
  backup_file /boot/grub || return 1
  if (( ! DRY_RUN )); then
    if [[ ! -e "$BACKUP_DIR/esp.partuuid" && ! -L "$BACKUP_DIR/esp.partuuid" ]]; then
      printf '%s\n' "$esp_id" > "$BACKUP_DIR/esp.partuuid" || return 1
    fi
    boot_esp_backup_matches "$BACKUP_DIR" || { err "ESP cambiata: riparazione annullata."; return 1; }
  fi
  backup_file /boot/efi/EFI/ubuntu || return 1
  if (( ! DRY_RUN )); then
    stage="$(mktemp -d "$BACKUP_DIR/.uefi-op.XXXXXXXX")" || { err "Snapshot operativo UEFI non disponibile."; return 1; }
    if ! boot_repair_snapshot_capture "$stage" /boot/grub /boot/efi/EFI/ubuntu; then
      rm -rf -- "$stage"; err "Snapshot operativo UEFI incompleto: nessun grub-install avviato."; return 1
    fi
  fi


  local args=(grub-install --target="$arch" --efi-directory=/boot/efi --bootloader-id=ubuntu --recheck "$nvram_opt")
  [[ -n "$sb_opt" ]] && args+=("$sb_opt")
  if (( ! DRY_RUN )) && ! boot_esp_backup_matches "$BACKUP_DIR"; then
    err "ESP non più verificabile prima di grub-install. Snapshot conservato in $stage."
    return 1
  fi
  if ! run_cmd "${args[@]}"; then
    err "grub-install UEFI fallito; ripristino lo snapshot operativo dei file."
    (( DRY_RUN )) || boot_repair_snapshot_restore "$stage" /boot/grub /boot/efi/EFI/ubuntu || true
    return 1
  fi
  if ! boot_regenerate_grub_cfg 1; then
    err "update-grub fallito dopo grub-install; ripristino lo snapshot operativo dei file."
    (( DRY_RUN )) || boot_repair_snapshot_restore "$stage" /boot/grub /boot/efi/EFI/ubuntu || true
    return 1
  fi
  if (( ! DRY_RUN )); then
    if [[ ! -s /boot/efi/EFI/ubuntu/grubx64.efi && ! -s /boot/efi/EFI/ubuntu/shimx64.efi ]]; then
      err "Verifica post-riparazione fallita: file EFI Ubuntu non trovati; tento rollback."
      boot_repair_snapshot_restore "$stage" /boot/grub /boot/efi/EFI/ubuntu || true; return 1
    fi
    boot_grub_cfg_verify || { err "grub.cfg non valido dopo riparazione; tento rollback."; boot_repair_snapshot_restore "$stage" /boot/grub /boot/efi/EFI/ubuntu || true; return 1; }
  fi
  [[ -z "$stage" ]] || rm -rf -- "$stage" || warn "Snapshot operativo conservato in $stage."
  mark_reboot
  action_ok "Riparazione file GRUB UEFI completata e verificata. NVRAM lasciata invariata." "Riparazione UEFI simulata; nessuna modifica applicata."
  (( had_nvram )) || info "Se il firmware non dispone di una entry Ubuntu valida, diagnostica/creala manualmente dopo aver verificato i file EFI; v0.3.1 non crea entry NVRAM automaticamente."
}


boot_bios_repair_guided() {
  local mode root bootsrc disks bootdisks count bootcount disk bootdisk pttype model stage=""
  title "RIPARAZIONE GRUB LEGACY BIOS GUIDATA"
  mode="$(boot_mode_detect)"; [[ "$mode" == LEGACY-BIOS ]] || { err "Sessione avviata in UEFI: riparazione BIOS rifiutata."; return 1; }
  [[ "$(uname -m 2>/dev/null || true)" == x86_64 ]] || { err "Riparazione BIOS automatica v0.3.1 supportata solo su x86_64."; return 1; }
  command -v grub-install >/dev/null 2>&1 || { err "grub-install non disponibile."; return 1; }
  command -v update-grub >/dev/null 2>&1 || { err "update-grub non disponibile."; return 1; }
  root="$(boot_root_source 2>/dev/null || true)"; bootsrc="$(boot_boot_source 2>/dev/null || true)"
  disks="$(boot_parent_disks_for_source "$root" 2>/dev/null || true)"; count="$(grep -c . <<<"$disks" 2>/dev/null || true)"
  bootdisks="$(boot_parent_disks_for_source "$bootsrc" 2>/dev/null || true)"; bootcount="$(grep -c . <<<"$bootdisks" 2>/dev/null || true)"
  [[ "$count" == 1 && "$bootcount" == 1 ]] || { err "Disco fisico di root o /boot ambiguo/non determinabile (root=$count, boot=$bootcount). Nessun grub-install eseguito."; return 1; }
  disk="$disks"; bootdisk="$bootdisks"
  [[ "$disk" == "$bootdisk" ]] || { err "Root e /boot sono su dischi diversi ($disk vs $bootdisk): target BIOS ambiguo, riparazione automatica rifiutata."; return 1; }
  [[ "$disk" == /dev/* ]] || { err "Target disco non valido: $disk"; return 1; }
  [[ "$(lsblk -dnro TYPE -- "$disk" 2>/dev/null)" == disk ]] || { err "$disk non è riconosciuto come disco intero."; return 1; }
  pttype="$(boot_disk_pttype_of "$disk" 2>/dev/null || true)"
  model="$(lsblk -dnro SIZE,MODEL -- "$disk" 2>/dev/null || true)"
  if [[ "$pttype" == gpt ]]; then boot_bios_grub_partition_present "$disk" || { err "Disco GPT senza BIOS Boot partition riconoscibile: installazione BIOS rifiutata."; return 1; }
  elif [[ "$pttype" != dos && "$pttype" != msdos ]]; then err "Tabella partizioni non supportata/ambigua: ${pttype:-vuota}."; return 1; fi
  boot_require_writable_directory /boot || return 1
  say "TARGET GRUB BIOS: $disk | $model | tabella=$pttype"
  boot_backup_space_ok /boot/grub /boot/grub || { err "Spazio backup insufficiente per /boot/grub."; return 1; }
  boot_confirm_phrase "ATTENZIONE: grub-install verrà scritto sul disco intero indicato sopra, MAI su una partizione. I settori MBR/core.img scritti sul disco NON sono coperti dal rollback file." "RIPARA-BIOS" || { action_cancel; return $?; }
  backup_file /boot/grub || return 1
  if (( ! DRY_RUN )); then
    stage="$(mktemp -d "$BACKUP_DIR/.bios-op.XXXXXXXX")" || { err "Snapshot operativo BIOS non disponibile."; return 1; }
    if ! boot_repair_snapshot_capture "$stage" /boot/grub; then
      rm -rf -- "$stage"; err "Snapshot operativo BIOS incompleto: nessun grub-install avviato."; return 1
    fi
  fi
  if ! run_cmd grub-install --target=i386-pc --recheck "$disk"; then
    err "grub-install BIOS fallito; ripristino lo snapshot operativo di /boot/grub (il codice MBR/core eventualmente scritto non è annullabile dal rollback file)."
    (( DRY_RUN )) || boot_repair_snapshot_restore "$stage" /boot/grub || true
    return 1
  fi
  if ! boot_regenerate_grub_cfg 1 1; then
    err "update-grub fallito; ripristino lo snapshot operativo di /boot/grub. Nota: eventuale codice boot già scritto sul disco resta fuori dal rollback file."
    (( DRY_RUN )) || boot_repair_snapshot_restore "$stage" /boot/grub || true
    return 1
  fi
  if (( ! DRY_RUN )); then boot_grub_cfg_verify || { err "grub.cfg non valido dopo riparazione; ripristino lo snapshot operativo di /boot/grub."; boot_repair_snapshot_restore "$stage" /boot/grub || true; return 1; }; fi
  [[ -z "$stage" ]] || rm -rf -- "$stage" || warn "Snapshot operativo conservato in $stage."
  mark_reboot
  warn "Il rollback file NON può annullare settori MBR/core.img già scritti da grub-install BIOS. Usa questa funzione solo sul disco confermato."
  action_ok "Riparazione GRUB Legacy BIOS completata e grub.cfg verificato." "Riparazione BIOS simulata; nessuna modifica applicata."
}


boot_snapshot() {
  local stamp out mode export_path
  stamp="$(date +%Y%m%d-%H%M%S-%N)"
  out="$SESSION_DIR/fotografia-boot-$stamp.txt"
  mode="$(boot_mode_detect)"
  {
    echo "============================================================"
    echo " FOTOGRAFIA BOOT / GRUB / EFI / KERNEL - Toolkit v$SCRIPT_VERSION"
    echo " Data: $(date -Is)"; echo " Host: $(hostname 2>/dev/null || true)"
    echo "============================================================"
    echo; echo "=== 1. SISTEMA OPERATIVO ==="; cat /etc/os-release 2>/dev/null || true; uname -a 2>/dev/null || true
    echo; echo "=== 2. MODALITA' DI AVVIO ==="; echo "BOOT_MODE=$mode"; [[ -r /sys/firmware/efi/fw_platform_size ]] && { printf 'EFI_PLATFORM_SIZE='; cat /sys/firmware/efi/fw_platform_size; }
    echo; echo "=== 3. SECURE BOOT ==="; echo "$(secure_boot_state)"
    echo; echo "=== 4. ENTRY EFI NVRAM ==="; if [[ "$mode" == UEFI ]] && command -v efibootmgr >/dev/null 2>&1; then efibootmgr -v 2>&1 || true; else echo "Non applicabile/non disponibile"; fi
    echo; echo "=== 5. DISCHI / PARTIZIONI ==="; lsblk -e 7 -o NAME,PATH,TYPE,SIZE,FSTYPE,FSVER,LABEL,PARTLABEL,UUID,PARTUUID,MOUNTPOINTS,PTTYPE,PARTTYPE,MODEL,TRAN 2>&1 || lsblk -f 2>&1 || true
    echo; echo "=== 6. ROOT / BOOT / EFI ==="; findmnt -o TARGET,SOURCE,FSTYPE,OPTIONS / 2>&1 || true; findmnt -o TARGET,SOURCE,FSTYPE,OPTIONS /boot 2>&1 || echo "/boot non separato"; findmnt -o TARGET,SOURCE,FSTYPE,OPTIONS /boot/efi 2>&1 || echo "/boot/efi non montato/non separato"
    echo; echo "=== 7. FSTAB ==="; nl -ba /etc/fstab 2>&1 || true
    echo; echo "=== 8. VERIFICA FSTAB ==="; findmnt --verify --verbose 2>&1 || true
    echo; echo "=== 9. /boot ==="; ls -lah /boot 2>&1 || true
    echo; echo "=== 10. KERNEL / INITRAMFS ==="; ls -lh /boot/vmlinuz-* /boot/initrd.img-* 2>&1 || true; echo "Kernel corrente: $(uname -r 2>/dev/null || true)"
    echo; echo "=== 11. PACCHETTI KERNEL ==="; dpkg-query -W -f='${db:Status-Abbrev} ${Package} ${Version}\n' 'linux-image-*' 'linux-headers-*' 'linux-modules-*' 2>/dev/null | grep '^ii ' | sort || true
    echo; echo "=== 12. PACCHETTI GRUB / SHIM ==="; boot_grub_package_summary
    echo; echo "=== 13. VERSIONE / PROBE GRUB ==="; grub-install --version 2>&1 || true; if command -v grub-probe >/dev/null 2>&1; then grub-probe -t device / 2>&1 || true; grub-probe -t fs / 2>&1 || true; [[ -d /boot/efi ]] && { grub-probe -t device /boot/efi 2>&1 || true; grub-probe -t fs /boot/efi 2>&1 || true; }; fi
    echo; echo "=== 14. /etc/default/grub ==="; cat /etc/default/grub 2>&1 || true
    echo; echo "=== 15. /etc/default/grub.d ==="; shopt -s nullglob; for f in /etc/default/grub.d/*; do echo "--- $f ---"; cat "$f" 2>&1 || true; done; shopt -u nullglob
    echo; echo "=== 16. grub.cfg ==="; stat /boot/grub/grub.cfg 2>&1 || true; grep -E '^[[:space:]]*(menuentry|submenu) ' /boot/grub/grub.cfg 2>/dev/null | head -40 || true
    echo; echo "=== 17. FILE EFI ==="; if [[ -d /boot/efi/EFI ]]; then find /boot/efi/EFI -maxdepth 3 -type f -printf '%p  %s bytes\n' 2>/dev/null | sort; else echo "EFI non montata"; fi
    echo; echo "=== 18. CMDLINE ==="; cat /proc/cmdline 2>&1 || true
    echo; echo "=== 19. TARGET SYSTEMD ==="; systemctl get-default 2>&1 || true
    echo; echo "=== 20. UNITÀ FALLITE ==="; systemctl --failed --no-pager --plain 2>&1 || true
    echo; echo "=== FINE FOTOGRAFIA ==="
  } > "$out"
  chmod 0640 "$out" 2>/dev/null || true
  ok "Fotografia boot forense salvata in: $out"
  export_path="$TARGET_HOME/fotografia-boot-$stamp.txt"
  # In DRY-RUN non creare file nella home: resta la copia protetta nei log.
  if (( DRY_RUN )); then
    info "[DRY-RUN] Copia esportabile non creata nella home; fotografia disponibile nei log della sessione."
    return 0
  fi
  if publish_user_file "$export_path" 0640 < "$out"; then
    ok "Copia leggibile dall'utente salvata in: $export_path"
  else
    warn "Fotografia creata nei log protetti, ma non è stato possibile esportarne la copia nella home di $TARGET_USER."
  fi
  say "Prime informazioni:"; grep -E '^(BOOT_MODE=|EFI_PLATFORM_SIZE=|Kernel corrente:)' "$out" || true
}


bootloader_menu() {
  local c
  while true; do
    REQUEST_MAIN=0
    ui_title "BOOTLOADER / GRUB / INITRAMFS"
    ui_say "1) Diagnosi completa catena di boot"
    ui_say "2) Controlla kernel + initramfs"
    ui_say "3) Rigenera initramfs in sicurezza"
    ui_say "4) Controlla configurazione GRUB"
    ui_say "5) Rigenera grub.cfg"
    ui_say "6) Diagnosi EFI / ESP / Secure Boot"
    ui_say "7) Riparazione GRUB UEFI guidata"
    ui_say "8) Riparazione GRUB Legacy BIOS guidata"
    ui_say "9) Crea fotografia tecnica boot"
    nav_footer
    read_choice "Scelta: " c
    nav_choice "$c"; case $? in 90) return 0;;91) return 0;;99) return 99;; esac
    case "$c" in
      1) boot_chain_diagnosis ;;
      2) boot_kernel_initramfs_diagnosis ;;
      3) track_action "Rigenerazione initramfs" boot_regenerate_initramfs ;;
      4) boot_grub_config_diagnosis ;;
      5) track_action "Rigenerazione grub.cfg" boot_regenerate_grub_cfg ;;
      6) boot_efi_diagnosis ;;
      7) track_action "Riparazione GRUB UEFI" boot_uefi_repair_guided ;;
      8) track_action "Riparazione GRUB BIOS" boot_bios_repair_guided ;;
      9) track_action "Fotografia boot" boot_snapshot ;;
      *) warn "Scelta non valida."; continue ;;
    esac
    pause_nav; [[ $? -eq 99 ]] && return 99
    (( REQUEST_MAIN )) && return 0
  done
}


repair_xfce_fallback() {
  local p pkg_fail=0 missing=() pkg_changed=0 dm_before base_failed=0 xfce_target=""
  title "FALLBACK XFCE + LIGHTDM"
  if dpkg_audit_has_issues; then warn "dpkg segnala problemi o non è verificabile: eseguo prima la verifica/riparazione base."; repair_packages_base 0 || { local base_rc=$?; (( base_rc == 125 )) && return "$base_rc"; pkg_fail=1; base_failed=1; }
  else info "dpkg è coerente: salto la riparazione pacchetti base."; fi


  for p in lightdm xfce4-session xfdesktop4 xfwm4; do
    if pkg_installed "$p"; then info "$p già installato."; else missing+=("$p"); fi
  done
  # xfce4 è un metapacchetto: utile ma non indispensabile se i componenti core ci sono.
  pkg_installed xfce4 && info "xfce4 metapacchetto presente." || info "xfce4 metapacchetto assente: non bloccante se la sessione core è completa."
  dm_before="$(current_dm)"
  if [[ -n "$(lightdm_effective_value greeter-session 2>/dev/null || true)" ]]; then
    info "Greeter LightDM effettivo già configurato: $(lightdm_effective_value greeter-session 2>/dev/null || true)"
  elif lightdm_has_any_greeter; then
    info "Almeno un greeter LightDM è installato; non forzo lightdm-gtk-greeter."
  else
    pkg_installed lightdm-gtk-greeter || missing+=(lightdm-gtk-greeter)
  fi
  if ((${#missing[@]})); then
    (( base_failed )) && { err "dpkg non coerente e pacchetti mancanti: fallback interrotto prima di ulteriori installazioni."; return 1; }
    warn "Pacchetti core XFCE/LightDM mancanti: ${missing[*]}"
    for p in "${missing[@]}"; do ensure_pkg_present "$p" || { local pkg_rc=$?; if (( pkg_rc == 125 )); then (( ! pkg_fail )) || return 1; return 125; fi; pkg_fail=1; }; pkg_changed=1; done
  else ok "Componenti core XFCE/LightDM già installati: nessuna reinstallazione APT."; fi


  if (( ! DRY_RUN )); then
    local still_missing=()
    for p in lightdm xfce4-session xfdesktop4 xfwm4; do pkg_installed "$p" || still_missing+=("$p"); done
    if ((${#still_missing[@]})); then
      err "Componenti core XFCE/LightDM ancora mancanti dopo il tentativo: ${still_missing[*]}. Fallback interrotto."
      return 1
    fi
  fi


  xfce_target="$(xfce_session_name 2>/dev/null || true)"
  if [[ -z "$xfce_target" ]]; then
    warn "Sessione XFCE non trovata dopo il controllo pacchetti."
    if pkg_installed xfce4-session; then
      confirm "Reinstallare solo xfce4-session per ripristinare il file di sessione?" "S" || { (( ! pkg_fail )) || return 1; action_cancel; return $?; }
      ensure_pkg_reinstall xfce4-session || return $?
      pkg_changed=1
      xfce_target="$(xfce_session_name 2>/dev/null || true)"
    else
      err "Sessione XFCE non disponibile: fallback non predisposto."; return 1
    fi
  fi
  [[ -n "$xfce_target" ]] || { err "Nessun file sessione XFCE/xfce-wayland disponibile dopo il tentativo di ripristino."; return 1; }
  info "Sessione XFCE selezionata per il fallback: $xfce_target"


  if [[ "$dm_before" != "lightdm" ]]; then
    warn "Il fallback XFCE completo richiede LightDM come display manager predefinito."
    if confirm "Configurare LightDM ora?" "S"; then switch_dm lightdm || return $?
    else warn "Fallback annullato: LightDM non selezionato."; (( ! pkg_fail )) || return 1; action_cancel; return $?; fi
  else info "LightDM è già il display manager predefinito."; fi


  if [[ "$dm_before" == "lightdm" ]]; then set_default_session "$xfce_target" 0 || return 1; else set_default_session "$xfce_target" 1 || return 1; fi
  (( pkg_changed )) && mark_relogin
  if (( pkg_fail )); then err "Fallback XFCE incompleto: una o più operazioni sui pacchetti sono fallite/non simulabili."; return 1
  else action_ok "Fallback XFCE + LightDM predisposto." "Fallback XFCE + LightDM simulato; nessuna modifica applicata."; fi
}




session_menu() {
  local c current_dm_v auto_user auto_session xfce_target
  while true; do
    REQUEST_MAIN=0
    ui_title "SESSIONE PREDEFINITA / AUTOLOGIN"
    current_dm_v="$(current_dm)"
    auto_user="$(lightdm_effective_value autologin-user 2>/dev/null || true)"
    auto_session="$(lightdm_effective_value autologin-session 2>/dev/null || true)"
    ui_say "Display manager: $current_dm_v"
    ui_say "Autologin: ${auto_user:-non rilevato}"
    ui_say "Autologin-session esplicita: ${auto_session:-non impostata}"
    ui_say "1) Imposta Ubuntu come predefinito"
    ui_say "2) Imposta XFCE come predefinito"
    ui_say "3) Mostra tutte le sessioni disponibili"
    ui_say "4) Mostra configurazione LightDM effettiva"
    nav_footer
    read_choice "Scelta: " c
    nav_choice "$c"; case $? in 90) return 0;;91) return 0;;99) return 99;; esac
    case "$c" in
      1) track_action "Sessione Ubuntu" set_default_session ubuntu ;;
      2) xfce_target="$(xfce_session_name 2>/dev/null || true)"; if [[ -n "$xfce_target" ]]; then track_action "Sessione XFCE" set_default_session "$xfce_target"; else err "Nessuna sessione XFCE/xfce-wayland disponibile."; fi ;;
      3) find /usr/share/xsessions /usr/share/wayland-sessions -maxdepth 1 -type f -name '*.desktop' -printf '%p\n' 2>/dev/null | sort ;;
      4) lightdm --show-config 2>&1 || warn "lightdm --show-config non disponibile." ;;
      *) warn "Scelta non valida."; continue ;;
    esac
    pause_nav; [[ $? -eq 99 ]] && return 99
    (( REQUEST_MAIN )) && return 0
  done
}


home_session_path() {
  local path="$1" home="${TARGET_HOME:-}"
  if [[ -n "$home" && "$home" == /* && "$home" != / ]]; then
    case "$path" in
      "$home"/.dmrc|"$home"/.cache/sessions|"$home"/.cache/sessions/*) return 0 ;;
    esac
  fi
  case "$path" in
    /home/*/.dmrc|/home/*/.cache/sessions|/home/*/.cache/sessions/*) return 0 ;;
  esac
  return 1
}


home_session_parent_safe() {
  local parent="${1%/*}" physical lexical
  physical="$(realpath -m -- "$parent")" || return 1
  lexical="$(realpath -ms -- "$parent")" || return 1
  [[ "$physical" == "$lexical" ]]
}


rollback_path_allowed() {
  local path="$1"
  home_session_path "$path" && return 0
  case "$path" in
    /etc/logrotate.d/cloud-init|/etc/default/grub|/etc/default/grub.d/*|/etc/fstab|/etc/modules|/etc/modules-load.d/*|/etc/modprobe.d/*|/etc/pam.d/*|/etc/lightdm/*|/etc/X11/default-display-manager|/etc/systemd/system/display-manager.service|/var/lib/AccountsService/users/*|/boot/grub|/boot/grub/*|/boot/initrd.img-*|/boot/efi/EFI/ubuntu|/boot/efi/EFI/ubuntu/*) return 0 ;;
    *) return 1 ;;
  esac
}


manifest_entry_valid() {
  local dir="$1" path="$2" backup="$3" state="$4" expected
  [[ "$path" == /* ]] || return 1
  [[ "$path" != *$'\n'* && "$path" != *$'\t'* ]] || return 1
  # Validazione lessicale del target per bloccare il traversal. Le home sono
  # verificate anche sul percorso fisico prima di un ripristino reale.
  [[ "$path" != *"/../"* && "$path" != */.. && "$path" != *"/./"* && "$path" != */. ]] || return 1
  rollback_path_allowed "$path" || return 1
  if (( ! DRY_RUN )) && home_session_path "$path"; then
    [[ -n "${TARGET_HOME:-}" && "$path" == "$TARGET_HOME/"* ]] && home_session_parent_safe "$path" || return 1
  fi
  [[ "$backup" != *$'\n'* && "$backup" != *$'\t'* ]] || return 1
  [[ "$backup" != *"/../"* && "$backup" != *"/.." && "$backup" != *"/./"* && "$backup" != */. ]] || return 1
  # backup_file() usa sempre BACKUP_DIR + path assoluto. Confrontiamo il
  # percorso lessicale atteso senza risolvere il file finale: un backup può
  # essere legittimamente un symlink (es. display-manager.service).
  dir="${dir%/}"
  expected="${dir}${path}"
  [[ "$backup" == "$expected" ]] || return 1
  case "$state" in
    present|absent) ;;
    *) return 1 ;;
  esac
  return 0
}


# Il rollback nella home usa un archivio su stdin per tenere privata la copia
# protetta. Il processo utente verifica il digest prima dello scambio dei file.
restore_user_session_path() {
  local path="$1" backup="$2" state="$3" expected="$4" helpers program rc=0
  [[ -n "${TARGET_HOME:-}" && "$path" == "$TARGET_HOME/"* ]] || return 1
  if [[ "$state" == absent && ! -e "$path" && ! -L "$path" ]]; then return 0; fi
  helpers="$(declare -f backup_tree_digest backup_profile home_session_path home_session_parent_safe restore_path_from_backup)" || return 1
  program='
    eval "$1"
    shift
    path="$1"; state="$2"; expected="$3"; name="$4"; TARGET_HOME="$5"
    CHANGE_COUNT=0
    err() { printf "[ERRORE] %s\n" "$*" >&2; }
    crit() { printf "[CRITICO] %s\n" "$*" >&2; }
    warn() { printf "[ATTENZIONE] %s\n" "$*" >&2; }
    log_debug() { :; }
    log_change() { :; }
    if [[ "$state" == absent ]]; then
      restore_path_from_backup "$path" "" "$state" "$expected"
      exit $?
    fi
    umask 077
    stage="$(mktemp -d)" || exit 1
    cleanup() { rm -rf -- "$stage"; }
    trap cleanup EXIT
    tar --extract --same-permissions --no-same-owner --file=- --directory="$stage" || exit 1
    restore_path_from_backup "$path" "$stage/$name" "$state" "$expected"
  '
  if [[ "$state" == present ]]; then
    [[ "$expected" =~ ^[0-9a-f]{64}$ ]] || return 1
    command -v tar >/dev/null 2>&1 || { err "tar necessario per il ripristino dei file della home."; return 1; }
    tar --create --file=- --directory="${backup%/*}" -- "${backup##*/}" |
      runuser -u "$TARGET_USER" -g "$TARGET_GROUP" -- bash -o pipefail -c "$program" ubuntu-recovery "$helpers" "$path" "$state" "$expected" "${backup##*/}" "$TARGET_HOME" || rc=$?
  else
    runuser -u "$TARGET_USER" -g "$TARGET_GROUP" -- bash -o pipefail -c "$program" ubuntu-recovery "$helpers" "$path" "$state" "$expected" "" "$TARGET_HOME" || rc=$?
  fi
  # Lo stato proviene da tar/runuser, non da una conferma del toolkit.
  (( rc == 0 )) || return 1
  CHANGE_COUNT=$((CHANGE_COUNT+1)); log_change "ROLLBACK: $path ($state)"
}


restore_path_from_backup() {
  local path="$1" backup="$2" state="$3" expected="${4:-}" parent tmpdir item previous profile had_current=0
  parent="$(dirname "$path")"
  if home_session_path "$path"; then
    home_session_parent_safe "$path" || { err "Percorso home cambiato prima del ripristino: $path"; return 1; }
    if (( EUID == 0 )); then
      restore_user_session_path "$path" "$backup" "$state" "$expected"
      return $?
    fi
  fi


  if [[ "$state" == "absent" ]]; then
    # Il target non esisteva prima. Lo spostiamo prima in quarantena nello stesso
    # filesystem: la scomparsa dal path finale è atomica e un rm parziale non
    # può lasciare metà oggetto al percorso originale.
    if [[ ! -e "$path" && ! -L "$path" ]]; then
      log_debug "[ROLLBACK] $path già assente: nessuna modifica necessaria"
      return 0
    fi
    tmpdir="$(mktemp -d "$parent/.ubuntu-recovery-remove.XXXXXX")" || return 1
    if ! mv -- "$path" "$tmpdir/item"; then rm -rf -- "$tmpdir"; return 1; fi
    if ! rm -rf -- "$tmpdir"; then
      warn "Rollback di $path completato sul path finale, ma la quarantena temporanea non è stata eliminata: $tmpdir"
    fi
    CHANGE_COUNT=$((CHANGE_COUNT+1)); log_change "ROLLBACK: rimosso $path (assente prima)"; return 0
  fi


  mkdir -p "$parent" || return 1
  [[ -e "$backup" || -L "$backup" ]] || { err "Backup mancante: $backup"; return 1; }
  tmpdir="$(mktemp -d "$parent/.ubuntu-recovery-restore.XXXXXX")" || return 1
  item="$tmpdir/item"
  previous="$tmpdir/previous"
  # Le ESP FAT non rappresentano ownership/mode POSIX: cp -a da ext4 a vfat
  # può fallire e bloccare il rollback. Per EFI ripristiniamo i byte senza -a.
  case "$path" in
    /boot/efi/EFI/ubuntu|/boot/efi/EFI/ubuntu/*)
      if [[ -L "$backup" || -n "$(find "$backup" -type l -print -quit 2>/dev/null)" ]]; then
        err "Backup EFI contenente symlink: ripristino su FAT non sicuro per $path."
        rm -rf -- "$tmpdir"; return 1
      fi
      if ! cp -R -- "$backup" "$item"; then rm -rf -- "$tmpdir"; return 1; fi
      ;;
    *)
      if ! cp -a -- "$backup" "$item"; then rm -rf -- "$tmpdir"; return 1; fi
      ;;
  esac


  profile="$(backup_profile "$path")"
  if [[ -z "$expected" ]]; then expected="$(backup_tree_digest "$backup" "$profile")" || { rm -rf -- "$tmpdir"; return 1; }; fi
  if [[ "$(backup_tree_digest "$item" "$profile")" != "$expected" ]]; then
    rm -rf -- "$tmpdir"
    err "La copia di ripristino di $path non supera la verifica."
    return 1
  fi

  # Two-phase swap: il target corrente viene prima rinominato nello stesso
  # filesystem. Se il move del backup fallisce, lo rimettiamo immediatamente.
  if [[ -e "$path" || -L "$path" ]]; then
    if ! mv -- "$path" "$previous"; then rm -rf -- "$tmpdir"; return 1; fi
    had_current=1
  fi
  if ! mv -T -- "$item" "$path"; then
    err "Ripristino non completato per $path: move finale fallito; tento il ripristino del target precedente."
    if (( had_current )); then
      if ! mv -T -- "$previous" "$path"; then
        crit "Rollback di emergenza fallito per $path: copia precedente conservata in $previous"
        return 1
      fi
    fi
    rm -rf -- "$tmpdir" 2>/dev/null || true
    return 1
  fi
  rm -rf -- "$tmpdir" 2>/dev/null || warn "Target ripristinato ma directory temporanea non rimossa: $tmpdir"
  CHANGE_COUNT=$((CHANGE_COUNT+1)); log_change "ROLLBACK: $path <- $backup"; return 0
}




rollback_paths_prefix() {
  local prefix="$1" path backup state expected ordered rc=0 matched=0
  [[ -s "$MANIFEST" ]] || { warn "Manifest backup vuoto."; return 1; }
  (( DRY_RUN )) || backup_manifest_valid "$MANIFEST" || { err "Manifest di rollback non integro."; return 1; }
  ordered="$(tac -- "$MANIFEST")" || return 1
  while IFS=$'\t' read -r path backup state; do
    [[ "$path" == "${prefix%/}" || "$path" == "${prefix%/}/"* ]] || continue
    matched=1
    manifest_entry_valid "$BACKUP_DIR" "$path" "$backup" "$state" || return 1
    if (( ! DRY_RUN )); then backup_entry_digest "$BACKUP_DIR" "$path" "$backup" "$state" >/dev/null || return 1; fi
  done <<<"$ordered"
  (( matched )) || return 1
  while IFS=$'\t' read -r path backup state; do
    [[ "$path" == "${prefix%/}" || "$path" == "${prefix%/}/"* ]] || continue
    if (( DRY_RUN )); then say "[DRY-RUN][ROLLBACK] $path <- $state:$backup"; continue; fi
    expected="$(backup_entry_digest "$BACKUP_DIR" "$path" "$backup" "$state")" || return 1
    restore_path_from_backup "$path" "$backup" "$state" "$expected" || { rc=1; break; }
  done <<<"$ordered"
  return "$rc"
}




backup_session_label() {
  local dir meta ver mode
  dir="${1:-}"
  [[ -n "$dir" ]] || { printf 'SCONOSCIUTO'; return 1; }
  meta="$dir/session.meta"
  if [[ -f "$meta" ]]; then
    ver="$(awk -F= '$1=="version"{print $2; exit}' "$meta" 2>/dev/null)"
    mode="$(awk -F= '$1=="mode"{print $2; exit}' "$meta" 2>/dev/null)"
    [[ "$mode" == "dry-run" ]] && mode="DRY-RUN"
    [[ "$mode" == "real" ]] && mode="REALE"
    printf 'v%s | %s' "${ver:-?}" "${mode:-SCONOSCIUTA}"
  else
    printf 'LEGACY | modalità sconosciuta'
  fi
}


rollback_manifest_dir() {
  local dir manifest meta path backup state expected ordered sealed=0 label rc=0
  local need_reboot=0 need_relogin=0 need_daemon_reload=0
  dir="${1:-}"
  [[ -n "$dir" ]] || { err "Directory backup non specificata."; return 1; }
  [[ "$dir" == "$BACKUP_ROOT"/* || "$dir" == "$PERSISTENT_BACKUP_ROOT"/* ]] || { err "Sorgente rollback fuori dalle root backup consentite."; return 1; }
  manifest="$dir/manifest.tsv"; meta="$dir/session.meta"
  [[ -d "$dir" && ! -L "$dir" && -f "$manifest" && ! -L "$manifest" ]] ||
    { err "Directory backup o manifest non utilizzabili: $dir"; return 1; }
  [[ "$(realpath -e -- "$dir")" == "$(realpath -ms -- "$dir")" ]] ||
    { err "Percorso backup risolto tramite un collegamento simbolico."; return 1; }
  [[ -s "$manifest" ]] || { warn "Manifest vuoto: nessun file da ripristinare."; return 0; }
  label="$(backup_session_label "$dir")"
  info "Sorgente rollback: $dir [$label]"
  if backup_manifest_valid "$manifest"; then
    sealed=1
  elif [[ -e "$manifest.sha256" || -L "$manifest.sha256" ]]; then
    err "Manifest backup danneggiato o sigillo non valido."; return 1
  else
    info "Backup precedente senza sigillo: solo consultazione in DRY-RUN. Il rollback reale dei file EFI richiede un backup nuovo con PARTUUID e checksum."
  fi
  if (( ! DRY_RUN )); then
    [[ -f "$meta" && ! -L "$meta" ]] && grep -qx 'mode=real' "$meta" ||
      { err "Rollback reale riservato ai backup acquisiti in modalità reale."; return 1; }
    (( sealed )) || { err "Backup precedente privo di prove di integrità. Ripristino automatico bloccato."; return 1; }
  fi
  ordered="$(tac -- "$manifest")" || return 1
  while IFS=$'\t' read -r path backup state; do
    manifest_entry_valid "$dir" "$path" "$backup" "$state" ||
      { err "Voce manifest non valida: $path"; return 1; }
    if (( sealed )) && ! backup_entry_digest "$dir" "$path" "$backup" "$state" >/dev/null; then
      err "Backup non verificato per $path (copia, checksum o identità ESP). Nessun file ripristinato."
      return 1
    fi
  done <<<"$ordered"

  warn "Il rollback ripristina SOLO i percorsi presenti nel manifest selezionato."
  confirm "Eseguire rollback da $dir?" "N" || { action_cancel; return $?; }
  if (( ! DRY_RUN )) && ! backup_manifest_valid "$manifest"; then
    err "Manifest cambiato durante la conferma."; return 1
  fi
  while IFS=$'\t' read -r path backup state; do
    manifest_entry_valid "$dir" "$path" "$backup" "$state" || { rc=1; continue; }
    if home_session_path "$path"; then need_relogin=1; fi
    case "$path" in
      /etc/default/grub|/etc/default/grub.d/*|/etc/modules|/etc/modules-load.d/*|/etc/modprobe.d/*|/etc/X11/default-display-manager|/etc/systemd/system/display-manager.service|/var/lib/AccountsService/users/*|/boot/grub|/boot/grub/*|/boot/initrd.img-*|/boot/efi/EFI/ubuntu|/boot/efi/EFI/ubuntu/*) need_reboot=1 ;;
      /etc/lightdm/*) need_relogin=1 ;;
    esac
    case "$path" in /etc/fstab|/etc/systemd/system/*) need_daemon_reload=1 ;; esac
    if (( DRY_RUN )); then
      [[ "$state" == present ]] && say "[DRY-RUN][ROLLBACK] Ripristinerei $path da $backup" || say "[DRY-RUN][ROLLBACK] Rimuoverei $path perché non esisteva prima"
    else
      expected="$(backup_entry_digest "$dir" "$path" "$backup" "$state")" ||
        { err "La copia di $path è cambiata dopo la verifica."; return 1; }
      restore_path_from_backup "$path" "$backup" "$state" "$expected" || { err "Rollback fallito su $path; interrompo per evitare una catena di modifiche parziali."; rc=1; break; }
    fi
  done <<<"$ordered"


  (( rc )) && return 1
  if awk -F '\t' '$1=="/etc/default/grub" || $1 ~ "^/etc/default/grub\\.d/" {found=1} END{exit !found}' "$manifest" 2>/dev/null; then
    if ! boot_regenerate_grub_cfg 1; then
      err "Rigenerazione GRUB protetta non completata dopo rollback."; rc=1
    fi
  fi
  if grep -Eq '^/etc/(modules|modules-load\.d/|modprobe\.d/)' "$manifest" 2>/dev/null; then
    if ! boot_regenerate_initramfs all 1; then
      err "Rigenerazione initramfs protetta non completata dopo rollback."; rc=1
    fi
  fi
  if (( need_daemon_reload )) && ! run_cmd systemctl daemon-reload; then
    err "daemon-reload fallito dopo rollback: configurazione runtime non confermata."; rc=1
  fi
  if (( need_reboot )); then mark_reboot
  elif (( need_relogin )); then mark_relogin
  fi
  if (( rc )); then
    err "File ripristinati, ma una o più operazioni successive sono fallite: rollback incompleto. Controllare i log prima del riavvio."
    return 1
  fi
  if (( DRY_RUN )); then info "[DRY-RUN] Rollback simulato: nessuna modifica applicata."
  else ok "Rollback completato."; fi
}




create_manual_snapshot() {
  local files=(/etc/default/grub /etc/fstab /etc/modules /etc/X11/default-display-manager /etc/systemd/system/display-manager.service "$TARGET_HOME/.dmrc" "$MANAGED_LIGHTDM") f rc=0
  title "SNAPSHOT MANUALE"
  for f in "${files[@]}"; do backup_file "$f" || rc=1; done
  backup_glob '/etc/lightdm/lightdm.conf.d/*.conf' || rc=1
  backup_glob '/etc/pam.d/common-*' || rc=1
  backup_glob '/etc/modprobe.d/*.conf' || rc=1
  (( rc )) && { err "Snapshot incompleto: non usarlo per rollback finché non hai verificato il debug log."; return 1; }
  if (( DRY_RUN )); then info "[DRY-RUN] Snapshot simulato; nessuna copia reale creata."; info "In modalità reale verrebbe registrato in $BACKUP_DIR"
  else ok "Snapshot registrato in $BACKUP_DIR"; fi
}




backup_rollback_menu() {
  local c dirs n idx label index
  while true; do
    REQUEST_MAIN=0
    ui_title "BACKUP / ROLLBACK"
    ui_say "1) Crea snapshot manuale configurazioni critiche"
    ui_say "2) Mostra manifest backup di questa esecuzione"
    ui_say "3) Rollback di questa esecuzione"
    ui_say "4) Rollback di una precedente esecuzione"
    nav_footer
    read_choice "Scelta: " c
    nav_choice "$c"; case $? in 90) return 0;;91) return 0;;99) return 99;; esac
    case "$c" in
      1) track_action "Snapshot manuale" create_manual_snapshot ;;
      2) if [[ -s "$MANIFEST" ]]; then cat "$MANIFEST"; else info "Manifest corrente vuoto."; fi ;;
      3) track_action "Rollback sessione" rollback_manifest_dir "$BACKUP_DIR" ;;
      4)
        mapfile -t dirs < <({ find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d -name '20*' -exec test -f '{}/manifest.tsv' ';' -print 2>/dev/null; [[ "$PERSISTENT_BACKUP_ROOT" != "$BACKUP_ROOT" ]] && find "$PERSISTENT_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d -name '20*' -exec test -f '{}/manifest.tsv' ';' -print 2>/dev/null; } | awk '!seen[$0]++' | while IFS= read -r idx; do [[ "$idx" == "$BACKUP_DIR" ]] || printf '%s\n' "$idx"; done | sort -r)
        if ((${#dirs[@]}==0)); then
          warn "Nessuna sessione precedente con manifest trovata."
        else
          local -a selectable=()
          local empty_shown=0 dry_shown=0 hidden_dry=0 hidden_selectable=0 is_dry=0
          n=1
          ui_say "Sessioni/backup precedenti:"
          for idx in "${dirs[@]}"; do
            label="$(backup_session_label "$idx")"
            if [[ ! -s "$idx/manifest.tsv" ]]; then
              if (( empty_shown < 3 )); then ui_say "  -) $idx [$label | NESSUN FILE SALVATO]"; fi
              empty_shown=$((empty_shown+1))
              continue
            fi
            is_dry=0
            [[ -f "$idx/session.meta" ]] && grep -qx 'mode=dry-run' "$idx/session.meta" 2>/dev/null && is_dry=1
            if (( ! DRY_RUN && is_dry )); then
              if (( dry_shown < 5 )); then
                ui_say "  -) $idx [$label | SOLO SIMULAZIONE, non selezionabile in REAL]"
                dry_shown=$((dry_shown+1))
              else
                hidden_dry=$((hidden_dry+1))
              fi
              continue
            fi
            if ((${#selectable[@]} < 10)); then
              selectable+=("$idx")
              ui_say "  $n) $idx [$label]"
              n=$((n+1))
            else
              hidden_selectable=$((hidden_selectable+1))
            fi
          done
          (( empty_shown > 3 )) && ui_say "  ... altre $((empty_shown-3)) sessioni senza file salvati non mostrate"
          (( hidden_dry > 0 )) && ui_say "  ... altre $hidden_dry sessioni DRY-RUN non selezionabili non mostrate"
          (( hidden_selectable > 0 )) && ui_say "  ... altri $hidden_selectable backup selezionabili più vecchi non mostrati"
          if ((${#selectable[@]}==0)); then
            info "Nessun backup selezionabile nella modalità corrente."
          else
            read_choice "Numero backup (B per annullare): " c
            [[ "${c,,}" == b ]] && { track_action "Rollback storico" action_cancel; continue; }
            if index="$(decimal_choice "$c" "${#selectable[@]}")"; then track_action "Rollback storico" rollback_manifest_dir "${selectable[index-1]}"; else warn "Selezione non valida."; fi
          fi
        fi
        ;;
      *) warn "Scelta non valida."; continue ;;
    esac
    pause_nav; [[ $? -eq 99 ]] && return 99
    (( REQUEST_MAIN )) && return 0
  done
}


gnome_dm_log_summary() {
  local tmp dm gdm_note issues utmpx search_issues provider_list session_ok=0 search_count=0
  dm="$(current_dm)"; tmp="$(mktemp)" || { err "Impossibile creare file temporaneo per il journal GNOME."; return 1; }
  journalctl -b --no-pager 2>/dev/null |
    grep -Ei 'gdm|lightdm|gnome-shell|mutter|display-manager' |
    grep -Evi 'sudo\[|COMMAND=|st_widget_get_theme_node|Theme parser error|xkbcomp|DING:|Received notification|Glycin running without sandbox|gdk_wayland_window_set_dbus_properties' > "$tmp" || true


  grep -E 'GNOME Shell started|Started lightdm|Started gdm|session opened' "$tmp" | tail -15 || true
  grep -Eq 'GNOME Shell started|session opened' "$tmp" && session_ok=1
  gdm_note="$(grep -E 'Error registering (display|session) with GDM' "$tmp" | tail -1 || true)"
  [[ -n "$gdm_note" && "$dm" == "lightdm" ]] && info "GNOME ha tentato di registrarsi con GDM mentre il sistema usa LightDM: evento non bloccante."
  utmpx="$(grep -E 'Failed to write utmpx' "$tmp" | tail -1 || true)"
  if [[ -n "$utmpx" ]]; then
    diag_warn "$utmpx"
    (( session_ok )) && info "Sessione grafica aperta/GNOME avviato: errore utmpx classificato non bloccante."
  fi


  search_issues="$(grep -E 'Received error from D-Bus search provider|Wrong number of result metas returned by search provider' "$tmp" || true)"
  if [[ -n "$search_issues" && $session_ok -eq 1 ]]; then
    search_count="$(printf '%s\n' "$search_issues" | grep -c . || true)"
    provider_list="$(printf '%s\n' "$search_issues" | sed -n -E 's/.*search provider ([^ :]+).*/\1/p' | sort -u | paste -sd ',' - | sed 's/,/, /g')"
    info "Provider ricerca GNOME: $search_count errore/i non bloccante/i con GNOME Shell avviato${provider_list:+ (provider: $provider_list)}."
  fi


  issues="$(grep -Ei 'error|failed|critical|segfault|crash' "$tmp" |
    grep -Ev 'Error registering (display|session) with GDM|Error looking up permission:.*geolocation|Failed to get current UI scaling factor:.*Mutter\.X11|Failed to reopen .*/dev/dri/card[0-9]+|Error in size change accounting|Failed to write utmpx' || true)"
  if (( session_ok )) && [[ -n "$issues" ]]; then
    issues="$(printf '%s\n' "$issues" | grep -Ev 'Received error from D-Bus search provider|Wrong number of result metas returned by search provider' | tail -40 || true)"
  else
    issues="$(printf '%s\n' "$issues" | tail -40)"
  fi
  if [[ -n "$issues" ]]; then say "Eventi display/GNOME rilevanti:"; say "$issues"
  else ok "Nessun altro errore display manager/GNOME rilevante dopo il filtraggio."; fi
  rm -f "$tmp"
}




packages_diagnostic_compact() {
  local audit tmp rc summary failed=0
  audit="$(LC_ALL=C dpkg --audit 2>&1)"; rc=$?
  if (( rc != 0 )); then
    failed=1
    err "dpkg --audit fallito (exit=$rc): stato non verificabile."
    [[ -z "$audit" ]] || say "$audit"
  elif [[ -n "$audit" ]]; then
    failed=1
    say "$audit"
    err "dpkg segnala pacchetti non completamente configurati."
  else
    ok "dpkg --audit: nessuna anomalia."
  fi
  tmp="$(mktemp)" || { err "Impossibile creare file temporaneo per la diagnosi APT."; return 1; }
  LC_ALL=C apt-get -s -f install >"$tmp" 2>&1; rc=$?
  if (( rc == 0 )); then
    ok "Simulazione apt -f install completata senza errori."
    summary="$(grep -E '^[0-9]+ .*' "$tmp" | tail -3 || true)"
    say "Riepilogo APT:"
    if [[ -n "$summary" ]]; then say "$summary"; else tail -n 4 "$tmp"; fi
    info "Eventuali suggerimenti 'autoremove' di APT sono solo informativi: lo script non esegue mai apt autoremove."
  else
    failed=1
    err "Simulazione apt -f install fallita (exit=$rc)."
    tail -n 20 "$tmp"
  fi
  rm -f "$tmp"
  return "$failed"
}


advanced_diagnostics() {
  local c
  while true; do
    REQUEST_MAIN=0
    ui_title "DIAGNOSI AVANZATA"
    ui_say "1) Snapshot sistema completo (sola lettura)"
    ui_say "2) Journal display manager / GNOME (filtrato)"
    ui_say "3) PAM e account"
    ui_say "4) GPU / DRM (filtrato)"
    ui_say "5) Sessioni e LightDM"
    ui_say "6) Pacchetti/dpkg (sintetico)"
    ui_say "7) Logrotate / cloud-init (diagnosi e correzione guidata)"
    nav_footer
    read_choice "Scelta: " c
    nav_choice "$c"; case $? in 90) return 0;;91) return 0;;99) return 99;; esac
    case "$c" in
      1)
        say "Data: $(date -Is)"; uname -a; cat /etc/os-release 2>/dev/null || true; findmnt / || true; df -h /; systemctl get-default 2>/dev/null || true; display_manager_analysis; lspci -k 2>/dev/null | grep -EA4 'VGA|3D|Display' || true
        ;;
      2) gnome_dm_log_summary ;;
      3) passwd -S "$TARGET_USER" 2>&1 || true; chage -l "$TARGET_USER" 2>&1 || true; say "Attive:"; active_pam_anomalies; say "Commentate/ignorate:"; commented_pam_anomalies ;;
      4) lspci -k 2>/dev/null | grep -EA4 'VGA|3D|Display' || true; gpu_log_summary ;;
      5) find /usr/share/xsessions /usr/share/wayland-sessions -maxdepth 1 -type f -name '*.desktop' -printf '%p\n' 2>/dev/null | sort; lightdm --show-config 2>&1 || true; runuser -u "$TARGET_USER" -- cat "$TARGET_HOME/.dmrc" 2>/dev/null || true ;;
      6) packages_diagnostic_compact ;;
      7) logrotate_cloud_init_diagnosis; if logrotate_cloud_init_duplicate_issue; then track_action "Logrotate cloud-init" confirmed_action "Avviare la correzione guidata del solo file obsolete?" "N" repair_logrotate_cloud_init_duplicate; fi ;;
      *) warn "Scelta non valida."; continue ;;
    esac
    pause_nav; [[ $? -eq 99 ]] && return 99
    (( REQUEST_MAIN )) && return 0
  done
}


export_report_bundle() {
  local out="$TARGET_HOME/ubuntu-recovery-report-$SESSION_ID.tar.gz" stage tmpout
  command -v tar >/dev/null 2>&1 || { err "tar non disponibile: impossibile esportare il bundle report; le funzioni di recovery restano comunque utilizzabili."; return 1; }
  if (( DRY_RUN )); then say "[DRY-RUN] Creerei $out con log, summary, changes e metadati/manifest backup."; return 0; fi
  stage="$(mktemp -d "$LOG_DIR/.report-stage-$SESSION_ID.XXXXXX")" || return 1
  tmpout="$(mktemp "$LOG_DIR/.report-$SESSION_ID.XXXXXX.tar.gz")" || { rm -rf -- "$stage"; return 1; }
  mkdir -p "$stage/logs" "$stage/backup-metadata" || { rm -rf -- "$stage"; rm -f -- "$tmpout"; return 1; }
  cp -a -- "$SESSION_DIR"/. "$stage/logs/" || { rm -rf -- "$stage"; rm -f -- "$tmpout"; return 1; }
  cp -a -- "$MANIFEST" "$BACKUP_META" "$stage/backup-metadata/" 2>/dev/null || true
  tar -czf "$tmpout" -C "$stage" . || { rm -rf -- "$stage"; rm -f -- "$tmpout"; return 1; }
  rm -rf -- "$stage"
  if ! publish_user_file "$out" 0640 < "$tmpout"; then
    rm -f -- "$tmpout"; err "Impossibile pubblicare il report in $TARGET_HOME"; return 1
  fi
  rm -f -- "$tmpout"
  ok "Report esportato: $out"
}




logs_menu() {
  local c
  while true; do
    REQUEST_MAIN=0
    ui_title "LOG E DIAGNOSTICA SCRIPT"
    ui_say "Log leggibile: $LOG_FILE"
    ui_say "Debug log:     $DEBUG_LOG"
    ui_say "Modifiche:     $CHANGES_LOG"
    ui_say "Backup:        $BACKUP_DIR"
    ui_say "1) Ultime 120 righe log leggibile (senza auto-registrazione)"
    ui_say "2) Ultime 160 righe debug sintetico"
    ui_say "3) Mostra modifiche registrate"
    ui_say "4) Mostra summary aggiornato"
    ui_say "5) Esporta bundle report nella home di $TARGET_USER"
    nav_footer
    read_choice "Scelta: " c
    nav_choice "$c"; case $? in 90) return 0;;91) return 0;;99) return 99;; esac
    case "$c" in
      1) show_file_tail_direct "$LOG_FILE" 120 ;;
      2) show_debug_filtered_direct 160 ;;
      3) if [[ -s "$CHANGES_LOG" ]]; then show_file_direct "$CHANGES_LOG"; else console_printf '(vuoto: nessuna modifica reale registrata)'; fi ;;
      4) write_summary "in-corso"; show_file_direct "$SUMMARY_FILE" ;;
      5) export_report_bundle ;;
      *) warn "Scelta non valida."; continue ;;
    esac
    pause_nav; [[ $? -eq 99 ]] && return 99
    (( REQUEST_MAIN )) && return 0
  done
}


recommended_repair() {
  local a rc plan=()
  analyze_system 1
  for a in "${RECOMMEND_ACTIONS[@]:-}"; do
    case "$a" in
      packages) plan+=("Riparazione pacchetti base") ;;
      pam) plan+=("Riparazione PAM/login") ;;
      ubuntu) plan+=("Ripristino mirato Ubuntu/GNOME + Ubuntu Dock") ;;
      dm) plan+=("Riparazione mirata display manager corrente") ;;
      gpu) plan+=("Correzione Radeon hardware-aware") ;;
      fstab) plan+=("Protezione guidata mount /media in fstab") ;;
      boot) plan+=("Impostazione graphical.target") ;;
      logrotate) plan+=("Rimozione guidata duplicato cloud-init obsolete in logrotate") ;;
    esac
  done
  if ((${#plan[@]}==0)); then ok "Non risultano riparazioni necessarie. Gli avvisi non critici non vengono corretti automaticamente."; return 0; fi
  title "PIANO CONSIGLIATO"; printf ' - %s\n' "${plan[@]}"
  warn "Verranno eseguite SOLO le azioni motivate dalla diagnosi; le operazioni distruttive restano confermate singolarmente."
  confirm "Eseguire il piano consigliato?" "N" || { action_cancel; return $?; }
  for a in "${RECOMMEND_ACTIONS[@]:-}"; do
    rc=0
    case "$a" in
      packages) repair_packages_base 0 || rc=$? ;;
      pam) repair_pam_login || rc=$? ;;
      ubuntu) repair_ubuntu_desktop 1 || rc=$? ;;
      dm) repair_current_dm || rc=$? ;;
      gpu) repair_radeon_forcing || rc=$? ;;
      fstab) repair_fstab_external || rc=$? ;;
      boot) ensure_graphical_target || rc=$? ;;
      logrotate) repair_logrotate_cloud_init_duplicate || rc=$? ;;
    esac
    if (( rc != 0 )); then
      log_debug "[RECOMMENDED PLAN] stopped_at=$a exit=$rc"
      return "$rc"
    fi
  done
  action_ok "Piano consigliato completato." "Piano consigliato simulato."
}




ubuntu_menu() {
  local c dock
  while true; do
    REQUEST_MAIN=0
    ui_title "UBUNTU / GNOME + UBUNTU DOCK"
    ui_say "1) Analizza componenti Ubuntu/GNOME"
    ui_say "2) Ripristina/Reinstalla Ubuntu Desktop"
    ui_say "3) Controlla Ubuntu Dock"
    ui_say "4) Imposta Ubuntu come sessione predefinita"
    nav_footer
    read_choice "Scelta: " c
    nav_choice "$c"; case $? in 90) return 0;;91) return 0;;99) return 99;; esac
    case "$c" in
      1)
        for p in ubuntu-session gnome-shell; do if pkg_installed "$p"; then ok "$p installato"; else err "$p mancante"; fi; done
        for p in ubuntu-desktop gnome-control-center; do
          if pkg_installed "$p"; then ok "$p installato"
          else info "$p assente (opzionale: non indica da solo un guasto del desktop)."; fi
        done
        ubuntu_session_exists && ok "ubuntu.desktop presente" || err "ubuntu.desktop assente"
        dock="$(ubuntu_dock_path 2>/dev/null || true)"; [[ -n "$dock" ]] && ok "Ubuntu Dock: $dock" || warn "Ubuntu Dock non trovato"
        ;;
      2) track_action "Ripristino Ubuntu/GNOME" confirmed_action "Avviare il ripristino guidato Ubuntu/GNOME e impostare Ubuntu come predefinito?" "N" repair_ubuntu_desktop 1 ;;
      3) dock="$(ubuntu_dock_path 2>/dev/null || true)"; if [[ -n "$dock" ]]; then ok "Ubuntu Dock presente: $dock"; dpkg -S "$dock" 2>/dev/null || true; else warn "Ubuntu Dock non trovato."; fi ;;
      4) track_action "Sessione Ubuntu" set_default_session ubuntu ;;
      *) warn "Scelta non valida."; continue ;;
    esac
    pause_nav; [[ $? -eq 99 ]] && return 99
    (( REQUEST_MAIN )) && return 0
  done
}


pam_menu() {
  local c
  while true; do
    REQUEST_MAIN=0
    ui_title "PAM / LOGIN / PASSWORD"
    ui_say "1) Analizza soltanto"
    ui_say "2) Riparazione guidata PAM/login"
    ui_say "3) Test su - $TARGET_USER -c true"
    ui_say "4) Reimposta password di $TARGET_USER"
    nav_footer
    read_choice "Scelta: " c
    nav_choice "$c"; case $? in 90) return 0;;91) return 0;;99) return 99;; esac
    case "$c" in
      1)
        passwd -S "$TARGET_USER" 2>&1 || true
        say "Anomalie ATTIVE:"; active_pam_anomalies
        say "Anomalie commentate (ignorate):"; commented_pam_anomalies
        if su "$TARGET_USER" -s /bin/bash -c 'true' >/dev/null 2>&1; then ok "Test PAM/su riuscito"; else err "Test PAM/su fallito"; fi
        ;;
      2) track_action "PAM/login" repair_pam_login ;;
      3) if su "$TARGET_USER" -s /bin/bash -c 'id' 2>&1; then ok "Test riuscito"; else err "Test fallito"; fi ;;
      4) warn "La password non verrà registrata nei log."; warn "La modifica password non è coperta dal rollback file del toolkit."; track_action "Modifica password" confirmed_action "Avviare la modifica della password?" "N" run_interactive passwd "$TARGET_USER" ;;
      *) warn "Scelta non valida."; continue ;;
    esac
    pause_nav; [[ $? -eq 99 ]] && return 99
    (( REQUEST_MAIN )) && return 0
  done
}


xfce_menu() {
  local c xfce_target
  while true; do
    REQUEST_MAIN=0
    ui_title "FALLBACK XFCE"
    ui_say "1) Analizza disponibilità XFCE"
    ui_say "2) Ripristina XFCE + LightDM come piano B"
    ui_say "3) Imposta solo XFCE come sessione predefinita"
    nav_footer
    read_choice "Scelta: " c
    nav_choice "$c"; case $? in 90) return 0;;91) return 0;;99) return 99;; esac
    case "$c" in
      1) xfce_session_exists && ok "Sessione XFCE disponibile" || err "Sessione XFCE assente"; for p in xfce4-session xfdesktop4 xfwm4 lightdm; do pkg_installed "$p" && ok "$p installato" || warn "$p non installato"; done ;;
      2) track_action "Fallback XFCE/LightDM" confirmed_action "Configurare il fallback XFCE + LightDM?" "N" repair_xfce_fallback ;;
      3) xfce_target="$(xfce_session_name 2>/dev/null || true)"; if [[ -n "$xfce_target" ]]; then track_action "Sessione XFCE" set_default_session "$xfce_target"; else err "Nessuna sessione XFCE/xfce-wayland disponibile."; fi ;;
      *) warn "Scelta non valida."; continue ;;
    esac
    pause_nav; [[ $? -eq 99 ]] && return 99
    (( REQUEST_MAIN )) && return 0
  done
}


write_summary() {
  local status="${1:-in-corso}" elapsed now reboot_text relogin_text
  now="$(date +%s)"; elapsed=$((now-START_EPOCH))
  if (( REBOOT_REQUIRED )); then
    if (( DRY_RUN )); then reboot_text="sarebbe consigliato/richiesto in esecuzione reale"; else reboot_text="sì"; fi
  else
    reboot_text="no"
  fi
  if (( RELOGIN_REQUIRED )); then
    if (( DRY_RUN )); then relogin_text="sarebbe necessario in esecuzione reale"; else relogin_text="sì"; fi
  else
    relogin_text="no"
  fi
  {
    echo "Ubuntu Desktop Recovery Toolkit v$SCRIPT_VERSION"
    echo "Session ID: $SESSION_ID"
    echo "Stato: $status"
    echo "Aggiornato: $(date -Is)"
    echo "Durata: ${elapsed}s"
    echo "Utente: ${TARGET_USER:-non rilevato}"
    echo "DRY_RUN: $DRY_RUN"
    echo "DEBUG_MODE: $DEBUG_MODE"
    echo "Modifiche registrate: $CHANGE_COUNT"
    echo "Warning operativi emessi: $WARN_COUNT"
    echo "Avvisi diagnostici mostrati: $DIAG_WARN_COUNT"
    echo "Errori operativi emessi: $ERROR_COUNT"
    echo "SUCCESS: $OP_SUCCESS_COUNT"
    echo "CANCELLED: $OP_CANCEL_COUNT"
    echo "FAILED: $OP_FAILURE_COUNT"
    echo "PARTIAL: $OP_PARTIAL_COUNT"
    echo "FAILED con modifiche registrate: $OP_FAILURE_CHANGED_COUNT"
    echo "FAILED con possibili modifiche da verificare: $OP_FAILURE_UNCERTAIN_COUNT"
    echo "Errori diagnostici mostrati: $DIAG_ERROR_COUNT"
    echo "Critici operativi emessi: $CRITICAL_COUNT"
    echo "Critici diagnostici mostrati: $DIAG_CRITICAL_COUNT"
    echo "Riavvio: $reboot_text"
    echo "Nuovo login/sessione: $relogin_text"
    echo "Storage sessione: $([[ $TRANSIENT_STORAGE -eq 1 ]] && echo temporaneo || echo persistente)"
    echo "Log: $LOG_FILE"
    echo "Debug: $DEBUG_LOG"
    echo "Changes: $CHANGES_LOG"
    echo "Backup: $BACKUP_DIR"
  } > "$SUMMARY_FILE"
}


on_exit() {
  local original_rc=$? effective_rc verdict=SUCCESS
  [[ $- == *x* ]] && set +x
  effective_rc=$original_rc
  if (( ERROR_COUNT > 0 || CRITICAL_COUNT > 0 || OP_FAILURE_COUNT > 0 || (original_rc != 0 && ! EXIT_PARTIAL_SIGNAL) )); then
    verdict=FAILED
  elif (( OP_PARTIAL_COUNT > 0 )); then
    verdict=PARTIAL
  elif (( OP_CANCEL_COUNT > 0 && OP_SUCCESS_COUNT == 0 )); then
    verdict=CANCELLED
  fi
  if (( effective_rc == 0 )) && [[ "$verdict" == FAILED || "$verdict" == PARTIAL ]]; then effective_rc=1; fi
  write_summary "$verdict (exit=$effective_rc)"
  info "Esito sessione: $verdict (exit=$effective_rc)."
  log_debug "[EXIT] status=$verdict original=$original_rc effective=$effective_rc"
  if (( effective_rc != original_rc )); then exit "$effective_rc"; fi
}


on_interrupt() {
  local signal="$1" signal_rc="$2" rc partial_before="$OP_PARTIAL_COUNT"
  trap '' INT TERM
  log_debug "[SIGNAL] $signal alla riga $3"
  if [[ -n "${action_label:-}" ]]; then
    if (( ! DRY_RUN && CHANGE_COUNT > action_start_changes )); then
      record_action_result 125
      if (( OP_PARTIAL_COUNT > partial_before )); then EXIT_PARTIAL_SIGNAL=1; fi
    elif [[ "$signal" == INT ]] && (( ${WAITING_FOR_INPUT:-0} && ! action_mutator_running )); then
      record_action_result 125; rc=$?
      (( rc == 125 )) && exit 0
    else
      record_action_result "$signal_rc"
    fi
  elif [[ "$signal" == INT ]] && (( ${WAITING_FOR_INPUT:-0} )); then
    OP_CANCEL_COUNT=$((OP_CANCEL_COUNT+1))
    exit 0
  fi
  exit "$signal_rc"
}


trap on_exit EXIT
trap 'on_interrupt INT 130 "$LINENO"' INT
trap 'on_interrupt TERM 143 "$LINENO"' TERM


show_header() {
  clear_console
  ui_say "${C_BOLD}Ubuntu Desktop Recovery Toolkit v$SCRIPT_VERSION${C_RESET}"
  ui_say "Sessione: $SESSION_ID"
  ui_say "Utente:   $TARGET_USER"
  ui_say "Log:      $LOG_FILE"
  ui_say "Debug:    $DEBUG_LOG"
  ui_say "Backup:   $BACKUP_DIR"
  (( DRY_RUN )) && ui_say "${C_YELLOW}[DRY-RUN]${C_RESET} Nessuna riparazione applicata. Log/manifest della sessione possono essere creati in /var o /tmp."
  (( DEBUG_MODE )) && ui_say "${C_CYAN}[INFO]${C_RESET} DEBUG MODE attivo: tracing Bash aggiuntivo nel debug log."
}


# Menu pacchetti: le riparazioni riusano repair_packages_base, senza cambiare i repository.
packages_health_check() {
  local audit plan rc line
  audit="$(LC_ALL=C dpkg --audit 2>&1)"; rc=$?
  if (( rc != 0 )) || [[ -n "$audit" ]]; then
    err "Stato dpkg non coerente: eseguire prima la riparazione pacchetti."
    [[ -z "$audit" ]] || say "$audit"
    return 1
  fi
  plan="$(mktemp)" || { err "Impossibile verificare le dipendenze APT."; return 1; }
  LC_ALL=C apt-get -s --no-remove -f install >"$plan" 2>&1; rc=$?
  if (( rc != 0 )) || grep -Eq '^(Inst|Conf|Remv)[[:space:]]' "$plan"; then
    err "APT richiede una riparazione delle dipendenze prima dell'aggiornamento."
    while IFS= read -r line; do say "$line"; done < "$plan"
    rm -f -- "$plan"; return 1
  fi
  rm -f -- "$plan"
  return 0
}


packages_reboot_status() {
  if [[ -e /var/run/reboot-required ]]; then
    mark_reboot
    info "Il sistema segnala un riavvio necessario; non viene eseguito automaticamente."
  fi
  return 0
}


packages_refresh_indices() {
  title "AGGIORNAMENTO INDICI APT"
  if (( ! DRY_RUN )); then
    remount_rw_if_needed || return 1
    APT_REFRESH_DONE=0
  fi
  # Error-Mode=any impedisce di dichiarare riuscito un refresh parziale.
  if ! apt_index_refresh_strict; then
    err "Aggiornamento degli indici incompleto o fallito; aggiornamento pacchetti annullato."
    return 1
  fi
  if (( DRY_RUN )); then
    info "[DRY-RUN] Indici non modificati; le anteprime usano gli indici attualmente disponibili."
  else
    APT_REFRESH_DONE=1
    ok "Indici APT aggiornati. I pacchetti installati non sono stati aggiornati da questa voce."
  fi
  return 0
}


packages_upgrade_conservative() {
  local preview="${1:-0}" plan rc line
  [[ "$preview" == 0 || "$preview" == 1 ]] || return 2
  title "PIANO DI AGGIORNAMENTO PACCHETTI"
  packages_health_check || return 1
  plan="$(mktemp)" || { err "Impossibile creare il piano APT."; return 1; }
  LC_ALL=C apt-get -s --no-remove upgrade >"$plan" 2>&1; rc=$?
  while IFS= read -r line; do say "$line"; log_debug "[APT UPGRADE PLAN] $line"; done < "$plan"
  if (( rc != 0 )) || grep -Eq '^Remv[[:space:]]' "$plan"; then
    rm -f -- "$plan"
    err "Piano APT fallito o con rimozioni: aggiornamento non eseguito."
    return 1
  fi
  if ! grep -Eq '^(Inst|Conf)[[:space:]]' "$plan"; then
    rm -f -- "$plan"
    info "Nessun aggiornamento applicabile con la politica conservativa e gli indici attuali."
    packages_reboot_status
    return 0
  fi
  rm -f -- "$plan"
  info "I pacchetti in hold restano bloccati; quelli che richiedono nuove dipendenze possono restare trattenuti."
  if (( preview || DRY_RUN )); then
    info "Anteprima sugli indici attuali: nessun pacchetto modificato."
    return 0
  fi
  warn "APT può eseguire script dei pacchetti e riavviare servizi; il rollback file non annulla gli aggiornamenti."
  confirm "Applicare questo aggiornamento conservativo, senza rimozioni?" "N" || { action_cancel; return $?; }
  package_space_guard || return $?
  remount_rw_if_needed || return 1
  BASE_REPAIR_DONE=0
  # --no-remove protegge anche se il piano cambia dopo l'anteprima.
  run_interactive apt-get --no-remove upgrade -y; rc=$?
  packages_reboot_status
  if (( rc != 0 )); then
    err "Aggiornamento incompleto o fallito: controllare i log e usare la riparazione pacchetti."
    return "$rc"
  fi
  packages_health_check || return 1
  ok "Aggiornamento conservativo completato; stato dpkg e dipendenze verificati."
  return 0
}


packages_update_and_upgrade() {
  packages_refresh_indices || return 1
  packages_upgrade_conservative 0
}


packages_menu() {
  local c
  while true; do
    REQUEST_MAIN=0
    ui_title "AGGIORNAMENTO / RIPARAZIONE PACCHETTI"
    ui_say "1) Diagnosi APT/dpkg, pacchetti in hold e riavvio"
    ui_say "2) Aggiorna soltanto gli indici dei repository"
    ui_say "3) Anteprima aggiornamenti (indici attuali, sola lettura)"
    ui_say "4) Aggiorna indici e pacchetti, senza rimozioni"
    ui_say "5) Ripara pacchetti incompleti e dipendenze"
    nav_footer
    read_choice "Scelta: " c
    nav_choice "$c"; case $? in 90) return 0;;91) return 0;;99) return 99;; esac
    case "$c" in
      1) packages_diagnostic_compact; say "Pacchetti in hold:"; apt-mark showhold; packages_reboot_status ;;
      2) track_action "Indici APT" confirmed_action "Aggiornare gli indici APT?" "N" packages_refresh_indices ;;
      3) track_action "Anteprima APT" packages_upgrade_conservative 1 ;;
      4) track_action "Aggiornamento APT" confirmed_action "Aggiornare gli indici per preparare il piano dei pacchetti?" "N" packages_update_and_upgrade ;;
      5) track_action "Riparazione dpkg/APT" confirmed_action "Avviare la riparazione guidata dei pacchetti?" "N" repair_packages_base 1; packages_reboot_status ;;
      *) warn "Scelta non valida."; continue ;;
    esac
    pause_nav; [[ $? -eq 99 ]] && return 99
    (( REQUEST_MAIN )) && return 0
  done
}


main_menu() {
  local c rc
  while (( ! REQUEST_EXIT )); do
    REQUEST_MAIN=0
    show_header
    ui_say
    ui_say "1) Analizza e decidi automaticamente"
    ui_say "2) Esegui riparazione consigliata"
    ui_say "3) Ubuntu/GNOME + Ubuntu Dock"
    ui_say "4) PAM/Login/Password"
    ui_say "5) Display Manager"
    ui_say "6) GPU e schermata nera"
    ui_say "7) Boot/fstab"
    ui_say "8) Fallback XFCE"
    ui_say "9) Sessione predefinita / autologin"
    ui_say "10) Backup/Rollback"
    ui_say "11) Diagnosi avanzata"
    ui_say "12) Log e diagnostica script"
    ui_say "13) Bootloader / GRUB / initramfs"
    ui_say "14) Aggiornamento / riparazione pacchetti"
    ui_say "0) Esci"
    ui_say
    read_choice "Scelta: " c
    case "${c,,}" in
      1) analyze_system 1; pause_nav; [[ $? -eq 99 ]] && REQUEST_EXIT=1 ;;
      2) track_action "Piano consigliato" recommended_repair; pause_nav; [[ $? -eq 99 ]] && REQUEST_EXIT=1 ;;
      3) ubuntu_menu; rc=$?; (( rc==99 )) && REQUEST_EXIT=1 ;;
      4) pam_menu; rc=$?; (( rc==99 )) && REQUEST_EXIT=1 ;;
      5) display_manager_menu; rc=$?; (( rc==99 )) && REQUEST_EXIT=1 ;;
      6) gpu_menu; rc=$?; (( rc==99 )) && REQUEST_EXIT=1 ;;
      7) boot_fstab_menu; rc=$?; (( rc==99 )) && REQUEST_EXIT=1 ;;
      8) xfce_menu; rc=$?; (( rc==99 )) && REQUEST_EXIT=1 ;;
      9) session_menu; rc=$?; (( rc==99 )) && REQUEST_EXIT=1 ;;
      10) backup_rollback_menu; rc=$?; (( rc==99 )) && REQUEST_EXIT=1 ;;
      11) advanced_diagnostics; rc=$?; (( rc==99 )) && REQUEST_EXIT=1 ;;
      12) logs_menu; rc=$?; (( rc==99 )) && REQUEST_EXIT=1 ;;
      13) bootloader_menu; rc=$?; (( rc==99 )) && REQUEST_EXIT=1 ;;
      14) packages_menu; rc=$?; (( rc==99 )) && REQUEST_EXIT=1 ;;
      0) REQUEST_EXIT=1 ;;
      *) warn "Scelta non valida."; sleep 1 ;;
    esac
  done
}


# Avvio
os_preflight || exit 1
detect_user
detect_recovery_mode
log_debug "[START] version=$SCRIPT_VERSION dry_run=$DRY_RUN debug=$DEBUG_MODE recovery=$IN_RECOVERY user=$TARGET_USER storage=$([[ $TRANSIENT_STORAGE -eq 1 ]] && echo transient || echo persistent)"
main_menu
say
info "Uscita. Log: $LOG_FILE"
say "Debug: $DEBUG_LOG"
say "Backup: $BACKUP_DIR"
if (( REBOOT_REQUIRED )); then
  if (( DRY_RUN )); then warn "Le operazioni simulate richiederebbero/consiglierebbero un riavvio in esecuzione reale."; else warn "Almeno una modifica richiede o consiglia un riavvio."; fi
elif (( RELOGIN_REQUIRED )); then
  if (( DRY_RUN )); then info "Le modifiche simulate alla sessione richiederebbero un nuovo login, non necessariamente un riavvio."; else info "Per applicare la sessione predefinita, esci e rientra nella sessione grafica."; fi
fi
