#!/usr/bin/env bash
set -euo pipefail
umask 077

# Expose NixOS system paths so systemd can find the required utilities
export PATH="/run/current-system/sw/bin:/etc/profiles/per-user/${USER:-$(id -un)}/bin:$HOME/.nix-profile/bin:$PATH"

REMOTE="${RCLONE_REMOTE:-gdrive:}"
LOCAL="${RCLONE_LOCAL:-$HOME/GDriveOffline}"
FILTERS="${RCLONE_FILTERS:-$HOME/.config/rclone/bisync-filters.txt}"
CACHE_DIR="$HOME/.cache/rclone/bisync"
STATE_DIR="$HOME/.local/state/rclone"
LOG_FILE="$STATE_DIR/rclone-bisync.log"
SCRIPT_LOCK="$CACHE_DIR/rclone-bisync-wrapper.lock"

SYNC_ARGS=()
IS_DRY_RUN=false
IS_RESYNC=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run|-n)
      SYNC_ARGS+=(--dry-run)
      IS_DRY_RUN=true
      shift
      ;;
    --resync)
      SYNC_ARGS+=(--resync)
      IS_RESYNC=true
      shift
      ;;
    --resync-mode=*)
      SYNC_ARGS+=("$1")
      shift
      ;;
    --resync-mode)
      if [[ $# -lt 2 ]]; then
        printf 'Помилка: для %s потрібно вказати значення.\n' "$1" >&2
        exit 2
      fi
      SYNC_ARGS+=("$1" "$2")
      shift 2
      ;;
    *)
      printf 'Невідомий аргумент: %s. Дозволено лише --dry-run/-n, --resync та --resync-mode=... .\n' "$1" >&2
      exit 2
      ;;
  esac
done

mkdir -p "$CACHE_DIR" "$STATE_DIR"
touch "$LOG_FILE"
chmod 600 "$LOG_FILE"

log() {
  printf '%s\n' "$*" | tee -a "$LOG_FILE"
}

notify_error() {
  if command -v notify-send >/dev/null 2>&1; then
    notify-send -u critical "$1" "$2" || true
  fi
}

for tool in rclone flock tee mktemp curl stat mv rm grep; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Помилка: необхідна утиліта %s не встановлена.\n' "$tool" >&2
    exit 127
  fi
done

rotate_log_if_needed() {
  local max_bytes=10485760
  local log_size=0
  if [[ -f "$LOG_FILE" ]]; then
    log_size=$(stat -c%s -- "$LOG_FILE" 2>/dev/null || printf '0')
    if [[ "$log_size" =~ ^[0-9]+$ ]] && (( log_size > max_bytes )); then
      mv -f -- "$LOG_FILE" "$LOG_FILE.1"
      chmod 600 "$LOG_FILE.1" 2>/dev/null || true
    fi
  fi
  touch "$LOG_FILE"
  chmod 600 "$LOG_FILE"
}

has_live_rclone_bisync() {
  local pid_dir stat_line proc_state exe_base arg
  local -a cmd_args=()
  for pid_dir in /proc/[0-9]*; do
    [[ -r "$pid_dir/stat" && -r "$pid_dir/cmdline" ]] || continue
    stat_line=$(<"$pid_dir/stat" 2>/dev/null) || continue
    proc_state="${stat_line##*) }"
    proc_state="${proc_state%% *}"
    # Ignore zombie/dead processes (Z, X) so they do not block lock-file cleanup.
    [[ "$proc_state" == "Z" || "$proc_state" == "X" ]] && continue
    { mapfile -d '' -t cmd_args < "$pid_dir/cmdline"; } 2>/dev/null || continue
    [[ ${#cmd_args[@]} -gt 0 ]] || continue
    exe_base="${cmd_args[0]##*/}"
    if [[ "$exe_base" == "rclone" || "$exe_base" == ".rclone-wrapped" ]]; then
      for arg in "${cmd_args[@]:1}"; do
        if [[ "$arg" == "bisync" ]]; then
          return 0
        fi
      done
    fi
  done
  return 1
}

cleanup_stale_bisync_state() {
  local was_nullglob=0
  local -a stale_locks=() stale_errs=()
  shopt -q nullglob && was_nullglob=1
  shopt -s nullglob
  stale_locks=("$CACHE_DIR"/*.lck)
  stale_errs=("$CACHE_DIR"/*.lst-err)
  (( was_nullglob == 0 )) && shopt -u nullglob

  if (( ${#stale_locks[@]} == 0 && ${#stale_errs[@]} == 0 )); then
    return 0
  fi

  if has_live_rclone_bisync; then
    log "Увага: виявлено активний процес rclone bisync; файли блокування не видаляються."
    return 0
  fi

  if (( ${#stale_locks[@]} > 0 )); then
    log "Увага: активного процесу rclone bisync не знайдено; очищення застарілих lock-файлів: ${stale_locks[*]}"
    rm -f -- "${stale_locks[@]}"
  fi
  if (( ${#stale_errs[@]} > 0 )); then
    log "Увага: очищення застарілих файлів помилок (*.lst-err): ${stale_errs[*]}"
    rm -f -- "${stale_errs[@]}"
  fi
}

exec 9>"$SCRIPT_LOCK"
if flock -n -E 75 9; then
  :
else
  LOCK_CODE=$?
  if [[ $LOCK_CODE -eq 75 ]]; then
    log "--- $(date): rclone bisync already running, skipping ---"
    exit 0
  fi
  log "Помилка: не вдалося отримати блокування (Код: $LOCK_CODE)."
  exit "$LOCK_CODE"
fi

rotate_log_if_needed
cleanup_stale_bisync_state

# Do not create missing source directories or filters; their absence requires inspection.
if [[ ! -d "$LOCAL" ]]; then
  log "Помилка: локальна папка '$LOCAL' відсутня. Синхронізацію скасовано."
  exit 2
fi
if [[ ! -f "$FILTERS" || ! -r "$FILTERS" ]]; then
  log "Помилка: файл фільтрів '$FILTERS' відсутній або недоступний."
  exit 2
fi

# Keep the OAuth config private, including after token refresh.
CONFIG_FILE="${RCLONE_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/rclone/rclone.conf}"
if [[ -f "$CONFIG_FILE" ]]; then
  chmod 600 "$CONFIG_FILE"
fi

# Verify that the remote is configured.
REMOTE_NAME="${REMOTE%%:*}:"
if ! REMOTES=$(rclone listremotes 2>/dev/null); then
  log "Помилка: не вдалося прочитати конфігурацію rclone."
  exit 2
fi
if ! grep -Fxq -- "$REMOTE_NAME" <<< "$REMOTES"; then
  log "Помилка: remote '$REMOTE_NAME' не налаштований."
  exit 2
fi

# Automatic scheduled runs respect Eco Mode and low-battery guard (manual runs always execute).
if [[ "${RCLONE_AUTO_RUN:-0}" == "1" ]]; then
  if [[ "${RCLONE_SKIP_IN_ECO:-0}" == "1" ]] && [[ -f /run/eco-mode/active || -f /tmp/super_eco_active ]]; then
    log "--- $(date): Eco Mode активний, фонову синхронізацію пропущено ---"
    exit 0
  fi

  min_bat="${RCLONE_MIN_BATTERY_PCT:-0}"
  if [[ "$min_bat" =~ ^[0-9]+$ ]] && (( min_bat > 0 )); then
    for bat_dir in /sys/class/power_supply/BAT*; do
      [[ -f "$bat_dir/status" && -f "$bat_dir/capacity" ]] || continue
      bat_status="$(<"$bat_dir/status")"
      bat_cap="$(<"$bat_dir/capacity")"
      if [[ "$bat_status" == "Discharging" && "$bat_cap" =~ ^[0-9]+$ ]] && (( bat_cap <= min_bat )); then
        log "--- $(date): низький заряд батареї (${bat_cap}%), фонову синхронізацію пропущено ---"
        exit 0
      fi
      break
    done
  fi
fi

# No network: skip this run without altering bisync state.
if ! ping -c 1 -W 2 8.8.8.8 >/dev/null 2>&1 && ! curl -s --connect-timeout 2 --max-time 5 -I https://www.googleapis.com >/dev/null 2>&1; then
  log "--- $(date): немає мережі, синхронізацію пропущено ---"
  exit 0
fi

log "--- Запуск синхронізації: $(date) ---"

# Stale lock files were already cleaned under flock after checking live processes.
# --recover and --resilient recover state without bypassing bisync safeguards.
TEMP_RUN_LOG=$(mktemp "$STATE_DIR/rclone-run.XXXXXX")
trap 'rm -f "$TEMP_RUN_LOG"' EXIT

# Tuned bisync invocation
# Note: --remove-empty-dirs was removed because it conflicts with filters
# (e.g. **/bin/**, where rclone considers a directory empty, but rmdir fails with "directory not empty")
run_sync() {
  rclone bisync "$REMOTE" "$LOCAL" \
    --workdir "$CACHE_DIR" \
    --color NEVER \
    --log-level INFO \
    --drive-acknowledge-abuse \
    --filters-file "$FILTERS" \
    --compare size,modtime \
    --slow-hash-sync-only \
    --conflict-resolve newer \
    --conflict-loser num \
    --transfers 4 \
    --checkers 8 \
    --tpslimit 10 \
    --tpslimit-burst 10 \
    --timeout 5m \
    --contimeout 60s \
    --retries 5 \
    --low-level-retries 10 \
    --max-delete 50 \
    --max-lock 15m \
    --drive-chunk-size 64M \
    --fast-list \
    --recover \
    --resilient "${SYNC_ARGS[@]}"
}

# Pre-warm OAuth2 token after sleep before bisync runs strict listing march.
rclone about "$REMOTE" --timeout 15s --contimeout 10s >/dev/null 2>&1 || true

# Capture rclone's exit code separately from tee and inspect only this run's log.
if run_sync 2>&1 | tee -a "$LOG_FILE" "$TEMP_RUN_LOG"; then
  RUN_STATUS=("${PIPESTATUS[@]}")
else
  RUN_STATUS=("${PIPESTATUS[@]}")
fi
EXIT_CODE=${RUN_STATUS[0]}

if [[ $EXIT_CODE -ne 0 ]] && grep -q "Error is retryable without --resync" "$TEMP_RUN_LOG"; then
  log "Повторна спроба rclone bisync через 5с (retryable error)..."
  sleep 5
  rclone about "$REMOTE" --timeout 15s --contimeout 10s >/dev/null 2>&1 || true
  : > "$TEMP_RUN_LOG"
  if run_sync 2>&1 | tee -a "$LOG_FILE" "$TEMP_RUN_LOG"; then
    RUN_STATUS=("${PIPESTATUS[@]}")
  else
    RUN_STATUS=("${PIPESTATUS[@]}")
  fi
  EXIT_CODE=${RUN_STATUS[0]}
fi

if [[ ${RUN_STATUS[1]} -ne 0 ]]; then
  printf 'Помилка: не вдалося записати журнал rclone.\n' >&2
  if [[ $EXIT_CODE -ne 0 ]]; then
    exit "$EXIT_CODE"
  fi
  exit 1
fi

if [[ $EXIT_CODE -ne 0 ]]; then
  if grep -q "invalid_grant" "$TEMP_RUN_LOG"; then
    log "КРИТИЧНО: Google Drive токен OAuth застарів або відкликаний (invalid_grant)."
    notify_error "Rclone Google Drive" "Сесія Google Drive закінчилась! Виконайте rclone config reconnect '$REMOTE_NAME'."
  else
    log "ПОМИЛКА: rclone bisync завершився з помилкою (Код: $EXIT_CODE)."
    notify_error "rclone sync error" "Синхронізацію зупинено без автоматичного resync. Перевірте журнал: $LOG_FILE"
  fi
  # --resync can overwrite newer files and restore deleted ones.
  # If needed, first check manually with --resync-mode newer --dry-run.
  log "Автоматичний --resync вимкнено. Перед ручним відновленням перевірте журнал: $LOG_FILE"
  exit "$EXIT_CODE"
fi

if [[ "$IS_DRY_RUN" == true ]]; then
  log "Пробна синхронізація успішна. Файли не змінено."
elif [[ "$IS_RESYNC" == true ]]; then
  log "Пересинхронізація (--resync) успішна."
else
  log "Синхронізація успішна."
fi
