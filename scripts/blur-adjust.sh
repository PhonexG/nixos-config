#!/usr/bin/env bash
set -euo pipefail

# Frosted blur step presets (Step 0..4)
BLUR_STEPS=(0 16 32 48 64)
OPACITY_STEPS=("1.00" "0.94" "0.91" "0.88" "0.82")

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}"
RUNTIME_KITTY_BLUR="$CACHE_DIR/kitty-blur.conf"
USER_KITTY_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/kitty/kitty.conf"
PREV_FILE="${XDG_RUNTIME_DIR:-/tmp}/blur-adjust.prev"

action="${1:-status}"

read_current_blur() {
  local val=""
  local src
  for src in "$RUNTIME_KITTY_BLUR" "$USER_KITTY_CONF"; do
    if [[ -f "$src" ]]; then
      val="$(awk '/^[[:space:]]*background_blur[[:space:]]+/ { val=$2 } END { print val }' "$src")"
      if [[ "$val" =~ ^[0-9]+$ ]]; then
        printf '%s\n' "$val"
        return 0
      fi
    fi
  done
  printf '32\n'
}

blur_to_step() {
  local b="${1:-32}"
  if (( b <= 0 )); then
    printf '0\n'
  elif (( b <= 16 )); then
    printf '1\n'
  elif (( b <= 32 )); then
    printf '2\n'
  elif (( b <= 48 )); then
    printf '3\n'
  else
    printf '4\n'
  fi
}

cur_blur="$(read_current_blur)"
cur_step="$(blur_to_step "$cur_blur")"

case "$action" in
  status|--status)
    cur_opacity="${OPACITY_STEPS[$cur_step]}"
    printf 'Step %d: blur=%spx opacity=%s\n' "$cur_step" "${BLUR_STEPS[$cur_step]}" "$cur_opacity"
    exit 0
    ;;
  up|+)
    next_step=$(( cur_step < 4 ? cur_step + 1 : 4 ))
    ;;
  down|-)
    next_step=$(( cur_step > 0 ? cur_step - 1 : 0 ))
    ;;
  toggle)
    if (( cur_blur > 0 )); then
      printf '%s\n' "$cur_step" > "$PREV_FILE"
      next_step=0
    else
      saved_step=2
      if [[ -f "$PREV_FILE" ]]; then
        raw_saved="$(tr -d '[:space:]' < "$PREV_FILE" 2>/dev/null || true)"
        if [[ "$raw_saved" =~ ^[1-4]$ ]]; then
          saved_step="$raw_saved"
        fi
      fi
      next_step="$saved_step"
    fi
    ;;
  reset)
    mkdir -p "$CACHE_DIR"
    printf '# Managed live by blur-adjust.sh (reset to settings.nix defaults)\n' > "$RUNTIME_KITTY_BLUR"
    rm -f "$PREV_FILE"
    next_step=""
    ;;
  *)
    printf 'Usage: %s {up|+|down|-|toggle|reset|status|--status}\n' "$0" >&2
    exit 2
    ;;
esac

if [[ -n "${next_step:-}" ]]; then
  blur="${BLUR_STEPS[$next_step]}"
  opacity="${OPACITY_STEPS[$next_step]}"
  mkdir -p "$CACHE_DIR"
  cat > "$RUNTIME_KITTY_BLUR" <<EOF
# Managed live by blur-adjust.sh (does not modify /etc/nixos)
background_opacity ${opacity}
background_blur ${blur}
EOF
fi

# Live reload running Kitty instances via IPC (avoids SIGUSR1 + IPC race condition)
used_ipc=0
shopt -s nullglob
for sock in /tmp/kitty /tmp/kitty-*; do
  [[ -S "$sock" ]] || continue
  used_ipc=1
  kitty @ --to "unix:$sock" load-config >/dev/null 2>&1 || true
  if [[ -n "${opacity:-}" ]]; then
    kitty @ --to "unix:$sock" set-background-opacity --all "$opacity" >/dev/null 2>&1 || true
  else
    kitty @ --to "unix:$sock" set-background-opacity --all default >/dev/null 2>&1 || true
  fi
done
shopt -u nullglob

if (( used_ipc == 0 )); then
  if pids="$(pidof kitty 2>/dev/null)" && [[ -n "$pids" ]]; then
    # shellcheck disable=SC2086
    kill -SIGUSR1 $pids 2>/dev/null || pkill -USR1 -x .kitty-wrapped 2>/dev/null || pkill -USR1 -x kitty 2>/dev/null || true
  else
    pkill -USR1 -x .kitty-wrapped 2>/dev/null || pkill -USR1 -x kitty 2>/dev/null || true
  fi
fi

if [[ -n "${next_step:-}" ]]; then
  printf 'Step %d: blur=%spx opacity=%s\n' "$next_step" "$blur" "$opacity"
else
  printf 'Reset to settings.nix defaults\n'
fi
