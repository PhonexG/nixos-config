#!/usr/bin/env bash
set -euo pipefail

INPUT_WALL="${1:-}"
NO_TRANSITION="${2:-}"
BASE="$HOME/.config/niri"
WALL_DIR="$BASE/wallpapers"
CACHE_DIR="$HOME/.cache/niri"
FRAMES_DIR="$CACHE_DIR/frames"
SCALED_DIR="$CACHE_DIR/scaled"
CURRENT_WALL="$WALL_DIR/current"
DEFAULT_WALL="$WALL_DIR/default.png"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
MPV_SOCK="$RUNTIME_DIR/mpvpaper-ipc.sock"

mkdir -p "$CACHE_DIR" "$FRAMES_DIR" "$SCALED_DIR" "$WALL_DIR"

is_video_wall() {
  case "${1,,}" in
    *.mp4|*.webm|*.mkv|*.gif) return 0 ;;
    *) return 1 ;;
  esac
}

mpvpaper_running() {
  pgrep -x mpvpaper >/dev/null 2>&1 || pgrep -x .mpvpaper-wrapp >/dev/null 2>&1
}

USE_TRANSITION=0
if [[ -n "$INPUT_WALL" ]]; then
  INPUT_WALL="${INPUT_WALL/#\~/$HOME}"
  if [[ -f "$INPUT_WALL" ]]; then
    INPUT_WALL="$(readlink -f "$INPUT_WALL" 2>/dev/null || realpath "$INPUT_WALL" 2>/dev/null || echo "$INPUT_WALL")"
  else
    notify-send "Wallpaper" "File not found: $INPUT_WALL" || true
    exit 1
  fi
  ln -sfn "$INPUT_WALL" "$CURRENT_WALL"
  WALL="$INPUT_WALL"
  [[ "$NO_TRANSITION" != "--no-transition" ]] && USE_TRANSITION=1
elif [[ -e "$CURRENT_WALL" ]]; then
  WALL="$(readlink -f "$CURRENT_WALL" 2>/dev/null || echo "$CURRENT_WALL")"
else
  WALL="$DEFAULT_WALL"
fi

if [[ ! -f "$WALL" ]]; then
  if command -v magick >/dev/null 2>&1; then
    magick -size 2560x1440 gradient:'#0f172a-#312e81' \
      -fill 'rgba(255,255,255,0.08)' -draw 'circle 2100,260 2500,260' \
      -fill 'rgba(255,255,255,0.06)' -draw 'circle 360,1180 760,1180' "$DEFAULT_WALL"
    WALL="$DEFAULT_WALL"
  else
    notify-send "Wallpaper" "No wallpaper found" || true
    exit 1
  fi
fi

if ! command -v mpvpaper >/dev/null 2>&1; then
  notify-send "Wallpaper" "mpvpaper is not installed yet (run nixos-rebuild switch)" || true
  exit 1
fi

# Ensure legacy swww-daemon is never running alongside mpvpaper
pkill -x swww-daemon 2>/dev/null || true
pkill -x .swww-daemon-wr 2>/dev/null || true

stop_mpvpaper() {
  pkill -x mpvpaper 2>/dev/null || true
  pkill -x .mpvpaper-wrapp 2>/dev/null || true
  for _ in {1..20}; do
    mpvpaper_running || break
    sleep 0.01
  done
  rm -f "$MPV_SOCK" 2>/dev/null || true
}

start_mpvpaper_daemon() {
  local initial_wall="$1"
  rm -f "$MPV_SOCK" 2>/dev/null || true
  # Single unified engine for both static images (0.0% idle CPU) and hardware-decoded VAAPI videos
  mpvpaper -f -p -l background \
    -o "no-audio loop-file=inf image-display-duration=inf keep-open=yes hwdec=vaapi profile=fast panscan=1.0 load-scripts=no osc=no osd-level=0 sub=no input-ipc-server=$MPV_SOCK" \
    '*' "$initial_wall" >/dev/null 2>&1 || true
}

mpv_ipc_switch() {
  python3 - "$MPV_SOCK" "$1" <<'PY'
import json, socket, sys, time

sock_path, wall = sys.argv[1], sys.argv[2]
with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
    s.settimeout(1.2)
    s.connect(sock_path)
    s.sendall((json.dumps({"command": ["loadfile", wall, "replace"]}) + "\n").encode())
    s.sendall(b'{"command":["set_property","pause",false]}\n')
    buf = b""
    deadline = time.monotonic() + 1.2
    while time.monotonic() < deadline:
        try:
            chunk = s.recv(4096)
        except socket.timeout:
            break
        if not chunk:
            break
        buf += chunk
        while b"\n" in buf:
            line, buf = buf.split(b"\n", 1)
            try:
                msg = json.loads(line.decode("utf-8", "ignore"))
                if msg.get("event") == "playback-restart":
                    sys.exit(0)
            except Exception:
                pass
PY
}

wait_mpv_cold_ready() {
  python3 - "$MPV_SOCK" <<'PY'
import os, socket, sys, time

sock_path = sys.argv[1]
deadline = time.monotonic() + 1.5
while time.monotonic() < deadline:
    if os.path.exists(sock_path):
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.settimeout(0.06)
                s.connect(sock_path)
                s.sendall(b'{"command":["get_property","vo-configured"]}\n')
                if '"data":true' in s.recv(512).decode("utf-8", "ignore"):
                    sys.exit(0)
        except Exception:
            pass
    time.sleep(0.015)
PY
}

TRANS_PID=""
READY_FILE="$RUNTIME_DIR/wall-transition-ready.$$"
cleanup_transition() {
  rm -f "$READY_FILE" 2>/dev/null || true
  if [[ -n "$TRANS_PID" ]]; then
    kill -USR1 "$TRANS_PID" 2>/dev/null || true
  fi
}
trap cleanup_transition EXIT

if [[ "$USE_TRANSITION" -eq 1 ]] && command -v wall-transition >/dev/null 2>&1; then
  pkill -x wall-transition 2>/dev/null || true
  rm -f "$READY_FILE"
  wall-transition --ready-file "$READY_FILE" >/dev/null 2>&1 &
  TRANS_PID=$!
  # Wait until slashes + lightning fully cover the screen (~360ms)
  for _ in {1..60}; do
    [[ -f "$READY_FILE" ]] && break
    kill -0 "$TRANS_PID" 2>/dev/null || break
    sleep 0.01
  done
fi

# Use fast display-resolution (1920x1200) cached image for static wallpapers so 4K/34MB files switch in ~25ms
PLAY_WALL="$WALL"
if ! is_video_wall "$WALL"; then
  SCALED_WALL="$SCALED_DIR/$(basename "$WALL").jpg"
  if [[ -f "$SCALED_WALL" && "$SCALED_WALL" -nt "$WALL" ]]; then
    PLAY_WALL="$SCALED_WALL"
  elif command -v magick >/dev/null 2>&1; then
    ( nice -n 19 magick "$WALL" -auto-orient -resize '1920x1200^' -gravity center -extent '1920x1200' -quality 94 "$SCALED_WALL.tmp" 2>/dev/null \
      && mv -f "$SCALED_WALL.tmp" "$SCALED_WALL" ) >/dev/null 2>&1 &
  fi
fi

if mpvpaper_running && [[ -S "$MPV_SOCK" ]]; then
  # Unified IPC swap: exact playback-restart event for BOTH static images and videos
  if ! mpv_ipc_switch "$PLAY_WALL" 2>/dev/null; then
    stop_mpvpaper
    start_mpvpaper_daemon "$PLAY_WALL"
    [[ -n "$TRANS_PID" ]] && wait_mpv_cold_ready 2>/dev/null || true
  fi
else
  stop_mpvpaper
  start_mpvpaper_daemon "$PLAY_WALL"
  [[ -n "$TRANS_PID" ]] && wait_mpv_cold_ready 2>/dev/null || true
fi

# Give Niri 2 frames (~33ms) to composite the new mpvpaper buffer before opening the cleave
[[ -n "$TRANS_PID" ]] && sleep 0.035

# Open the cleave immediately revealing the new wallpaper
if [[ -n "$TRANS_PID" ]]; then
  kill -USR1 "$TRANS_PID" 2>/dev/null || true
  TRANS_PID=""
fi
rm -f "$READY_FILE" 2>/dev/null || true

# Update lockscreen (hyprlock) wallpaper cache in background
if is_video_wall "$WALL"; then
  FRAME_CACHE="$FRAMES_DIR/$(basename "$WALL").png"
  if [[ -f "$FRAME_CACHE" ]]; then
    ln -sfn "$FRAME_CACHE" "$CACHE_DIR/current_wallpaper"
  elif command -v ffmpeg >/dev/null 2>&1; then
    ( nice -n 19 ffmpeg -y -v error -i "$WALL" -frames:v 1 "$FRAME_CACHE" 2>/dev/null \
      && ln -sfn "$FRAME_CACHE" "$CACHE_DIR/current_wallpaper" ) >/dev/null 2>&1 &
  fi
else
  ln -sfn "$WALL" "$CACHE_DIR/current_wallpaper"
fi

# Silently prune orphaned scaled/frame cache entries whose source wallpaper was deleted
(
  shopt -s nullglob
  for f in "$SCALED_DIR"/*.jpg; do
    base="${f##*/}"
    orig="${base%.jpg}"
    [[ -f "$HOME/Pictures/Wallpapers/$orig" || -f "$HOME/Pictures/wallpapers/$orig" || -f "$WALL_DIR/$orig" ]] || rm -f "$f"
  done
  for f in "$FRAMES_DIR"/*.png; do
    base="${f##*/}"
    orig="${base%.png}"
    [[ -f "$HOME/Pictures/Wallpapers/$orig" || -f "$HOME/Pictures/wallpapers/$orig" || -f "$WALL_DIR/$orig" ]] || rm -f "$f"
  done
) >/dev/null 2>&1 &
