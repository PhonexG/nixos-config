#!/usr/bin/env bash
set -euo pipefail

THEMES_DIR="/etc/nixos/home/themes"
CURRENT_LINK="$HOME/.config/themes/current"

usage() {
  cat <<'EOF'
Usage:
  theme-switcher.sh [--menu]
  theme-switcher.sh --apply <theme>
  theme-switcher.sh <theme>
  theme-switcher.sh --list
EOF
}

discover_themes() {
  [[ -d "$THEMES_DIR" ]] || return 0
  local dir name
  for dir in "$THEMES_DIR"/*/; do
    [[ -d "$dir" ]] || continue
    name="${dir%/}"
    name="${name##*/}"
    case "$name" in
      ""|default|legacy|.*) continue ;;
    esac
    printf '%s\n' "$name"
  done | sort -u
}

is_swaync_running() {
  pgrep -x swaync >/dev/null 2>&1 \
    || pgrep -x '.swaync-wrapped' >/dev/null 2>&1 \
    || pgrep -x '.swaync-wrappe' >/dev/null 2>&1 \
    || pgrep -f '(^|/)(\.)?swaync(-wrapped)?([[:space:]]|$)' >/dev/null 2>&1
}

reload_swaync() {
  if is_swaync_running; then
    if command -v swaync-client >/dev/null 2>&1; then
      swaync-client -sw -R >/dev/null 2>&1 || true
      swaync-client -sw -rs >/dev/null 2>&1 || true
    fi
  elif command -v swaync >/dev/null 2>&1 && [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
    nohup swaync >/dev/null 2>&1 &
    disown || true
    sleep 0.3
  fi
}

find_ironbar_pids() {
  {
    pgrep -x ironbar 2>/dev/null || true
    pgrep -x '.ironbar-wrappe' 2>/dev/null || true
  } | sort -u
}

kill_ironbar() {
  pkill -x ironbar >/dev/null 2>&1 || true
  pkill -x '.ironbar-wrappe' >/dev/null 2>&1 || true
}

restart_ironbar() {
  local restarted=0
  if command -v systemctl >/dev/null 2>&1 && systemctl --user cat ironbar.service >/dev/null 2>&1; then
    systemctl --user set-environment LC_NUMERIC=en_US.UTF-8 LC_TIME=en_US.UTF-8 LC_MESSAGES=en_US.UTF-8 >/dev/null 2>&1 || true
    if systemctl --user restart ironbar.service >/dev/null 2>&1; then
      restarted=1
      sleep 0.3
    fi
  fi

  if (( restarted == 0 )); then
    kill_ironbar
    for _ in {1..20}; do
      [[ -z "$(find_ironbar_pids)" ]] && break
      sleep 0.05
    done
    if command -v ironbar >/dev/null 2>&1 && [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
      IRONBAR_LOG="${IRONBAR_LOG:-error}" \
      IRONBAR_FILE_LOG="${IRONBAR_FILE_LOG:-error}" \
      LC_NUMERIC="en_US.UTF-8" \
      LC_TIME="en_US.UTF-8" \
      LC_MESSAGES="en_US.UTF-8" \
      nohup ironbar >/dev/null 2>&1 &
      disown || true
      sleep 0.3
    fi
  fi

  # Guarantee at most a single ironbar process is running.
  local -a pids=()
  mapfile -t pids < <(find_ironbar_pids)
  if (( ${#pids[@]} > 1 )); then
    kill_ironbar
    for _ in {1..20}; do
      [[ -z "$(find_ironbar_pids)" ]] && break
      sleep 0.05
    done
    if command -v systemctl >/dev/null 2>&1 && systemctl --user restart ironbar.service >/dev/null 2>&1; then
      :
    elif command -v ironbar >/dev/null 2>&1 && [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
      IRONBAR_LOG="${IRONBAR_LOG:-error}" \
      IRONBAR_FILE_LOG="${IRONBAR_FILE_LOG:-error}" \
      LC_NUMERIC="en_US.UTF-8" \
      LC_TIME="en_US.UTF-8" \
      LC_MESSAGES="en_US.UTF-8" \
      nohup ironbar >/dev/null 2>&1 &
      disown || true
    fi
  fi

  if command -v ironbar >/dev/null 2>&1; then
    "$HOME/.config/ironbar/controls.sh" wifi-sync >/dev/null 2>&1 || true
    "$HOME/.config/ironbar/controls.sh" bt-sync >/dev/null 2>&1 || true
    command -v session-power >/dev/null 2>&1 && session-power sync-bar >/dev/null 2>&1 || true
  fi
}

reload_kitty() {
  local pids="" sock="" used_ipc=0
  if command -v kitty >/dev/null 2>&1; then
    shopt -s nullglob
    for sock in /tmp/kitty /tmp/kitty-*; do
      [[ -S "$sock" ]] || continue
      used_ipc=1
      kitty @ --to "unix:$sock" load-config >/dev/null 2>&1 || true
    done
    shopt -u nullglob
  fi

  if (( used_ipc == 0 )); then
    if pids="$(pidof kitty 2>/dev/null)" && [[ -n "$pids" ]]; then
      # shellcheck disable=SC2086
      kill -SIGUSR1 $pids 2>/dev/null || true
    fi
    pkill -USR1 -x .kitty-wrapped >/dev/null 2>&1 || true
    pkill -USR1 -x kitty >/dev/null 2>&1 || true
  fi
}

apply_theme() {
  local theme="$1"
  local theme_dir="$THEMES_DIR/$theme"

  if [[ -z "$theme" || "$theme" == *"/"* || "$theme" == "default" || "$theme" == "legacy" ]]; then
    printf 'Invalid theme name: %s\n' "$theme" >&2
    exit 1
  fi

  if [[ ! -d "$theme_dir" ]]; then
    printf 'Theme not found: %s\n' "$theme_dir" >&2
    command -v notify-send >/dev/null 2>&1 && notify-send 'Theme' "Theme not found: $theme" >/dev/null 2>&1 || true
    exit 1
  fi

  # Update ~/.config/themes/current only when switching to a different theme directory
  # (all component configs are managed by Home Manager and import/point to themes/current).
  local current_real="" target_real=""
  current_real="$(readlink -f "$CURRENT_LINK" 2>/dev/null || true)"
  target_real="$(readlink -f "$theme_dir" 2>/dev/null || printf '%s' "$theme_dir")"
  if [[ "$current_real" != "$target_real" ]]; then
    mkdir -p "$HOME/.config/themes"
    ln -sfn "$theme_dir" "$CURRENT_LINK"
  fi

  # 1) Niri
  if command -v niri >/dev/null 2>&1; then
    niri msg action load-config-file >/dev/null 2>&1 || true
  fi

  # 2) Ironbar
  restart_ironbar

  # 3) Fuzzel reads include=~/.config/themes/current/fuzzel.ini on next launch.

  # 4) Kitty
  reload_kitty

  # 5) Starship reads STARSHIP_CONFIG=$HOME/.config/themes/current/starship.toml on next prompt.

  # 6) Fish universal reload signal
  if command -v fish >/dev/null 2>&1; then
    fish -c 'set -U __theme_reload_ts (date +%s)' >/dev/null 2>&1 || true
  fi

  # 7) Hyprlock reads source = ~/.config/themes/current/hyprlock.conf on next lock.

  # 8) SwayNC
  reload_swaync

  if command -v notify-send >/dev/null 2>&1; then
    notify-send 'Theme' "Applied $theme" >/dev/null 2>&1 || true
  fi
}

select_theme_menu() {
  local themes choice
  themes="$(discover_themes)"
  if [[ -z "$themes" ]]; then
    command -v notify-send >/dev/null 2>&1 && notify-send 'Theme' 'No themes found in /etc/nixos/home/themes' >/dev/null 2>&1 || true
    exit 0
  fi

  choice="$(printf '%s\n' "$themes" | fuzzel --dmenu --prompt 'Theme  ' || true)"
  [[ -n "${choice:-}" ]] || exit 0
  apply_theme "$choice"
}

case "${1:-}" in
  ""|--menu)
    select_theme_menu
    ;;
  --list)
    discover_themes
    ;;
  --apply)
    if [[ $# -lt 2 || -z "${2:-}" ]]; then
      usage >&2
      exit 1
    fi
    apply_theme "$2"
    ;;
  -h|--help)
    usage
    ;;
  *)
    apply_theme "$1"
    ;;
esac
