{ pkgs, ironbar }:

let
  lockToggle = pkgs.writeShellApplication {
    name = "lock-toggle";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.libnotify
      ironbar
    ];
    text = ''
      STATE_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/power-state"
      FLAG_FILE="$STATE_DIR/no-autolock"

      mkdir -p "$STATE_DIR"

      is_autolock_on() {
        [[ ! -e "$FLAG_FILE" ]]
      }

      sync_bar() {
        if is_autolock_on; then
          ironbar var set autolock_off false >/dev/null 2>&1 || true
        else
          ironbar var set autolock_off true >/dev/null 2>&1 || true
        fi
      }

      notify_state() {
        local body="$1"
        notify-send \
          -h string:x-canonical-private-synchronous:lock-toggle \
          -u low \
          -t 2500 \
          "Auto-Lock" \
          "$body" >/dev/null 2>&1 || true
      }

      set_on() {
        rm -f "$FLAG_FILE"
        sync_bar
        notify_state "ON — screen locks automatically on idle & sleep"
      }

      set_off() {
        touch "$FLAG_FILE"
        sync_bar
        notify_state "OFF — idle & sleep skip auto-lock (manual lock still works)"
      }

      case "''${1:-toggle}" in
        on)
          set_on
          ;;
        off)
          set_off
          ;;
        toggle)
          if is_autolock_on; then
            set_off
          else
            set_on
          fi
          ;;
        --sync)
          sync_bar
          ;;
        --status|status)
          if [[ "''${2:-}" == "--json" ]]; then
            if is_autolock_on; then
              printf '{"autolock":"on","enabled":true}\n'
            else
              printf '{"autolock":"off","enabled":false}\n'
            fi
          else
            if is_autolock_on; then
              printf 'on\n'
            else
              printf 'off\n'
            fi
          fi
          ;;
        *)
          printf 'Usage: lock-toggle [on|off|toggle|--status [--json]|--sync]\n' >&2
          exit 2
          ;;
      esac
    '';
  };

  screenAwake = pkgs.writeShellApplication {
    name = "screen-awake";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.libnotify
      ironbar
    ];
    text = ''
      STATE_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/power-state"
      FLAG_FILE="$STATE_DIR/keep-screen-on"

      mkdir -p "$STATE_DIR"

      is_awake_on() {
        [[ -e "$FLAG_FILE" ]]
      }

      sync_bar() {
        if is_awake_on; then
          ironbar var set screen_awake true >/dev/null 2>&1 || true
        else
          ironbar var set screen_awake false >/dev/null 2>&1 || true
        fi
      }

      notify_state() {
        local body="$1"
        notify-send \
          -h string:x-canonical-private-synchronous:screen-awake \
          -u low \
          -t 2500 \
          "Keep Screen On" \
          "$body" >/dev/null 2>&1 || true
      }

      set_on() {
        touch "$FLAG_FILE"
        sync_bar
        notify_state "ON — screen stays on (display blanking & suspend paused)"
      }

      set_off() {
        rm -f "$FLAG_FILE"
        sync_bar
        notify_state "OFF — normal display blanking restored"
      }

      case "''${1:-toggle}" in
        on)
          set_on
          ;;
        off)
          set_off
          ;;
        toggle)
          if is_awake_on; then
            set_off
          else
            set_on
          fi
          ;;
        --sync)
          sync_bar
          ;;
        --status|status)
          if [[ "''${2:-}" == "--json" ]]; then
            if is_awake_on; then
              printf '{"screen_awake":"on","active":true}\n'
            else
              printf '{"screen_awake":"off","active":false}\n'
            fi
          else
            if is_awake_on; then
              printf 'on\n'
            else
              printf 'off\n'
            fi
          fi
          ;;
        *)
          printf 'Usage: screen-awake [on|off|toggle|--status [--json]|--sync]\n' >&2
          exit 2
          ;;
      esac
    '';
  };

  caffeine = pkgs.writeShellApplication {
    name = "caffeine";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.libnotify
      pkgs.systemd
      ironbar
    ];
    text = ''
      STATE_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/power-state"
      FLAG_FILE="$STATE_DIR/caffeine-mode"
      LEGACY_FLAG_FILE="$STATE_DIR/llm-mode"
      UNIT_NAME="caffeine-keep-awake.service"
      LEGACY_UNIT_NAME="llm-keep-awake.service"
      RUN_FLAG=""

      mkdir -p "$STATE_DIR"

      is_unit_active() {
        systemctl --user is-active --quiet "$UNIT_NAME" 2>/dev/null \
          || systemctl --user is-active --quiet "$LEGACY_UNIT_NAME" 2>/dev/null
      }

      reconcile_state() {
        if [[ -e "$FLAG_FILE" || -e "$LEGACY_FLAG_FILE" ]]; then
          if ! is_unit_active; then
            rm -f "$FLAG_FILE" "$LEGACY_FLAG_FILE"
          fi
        fi

        local f pid
        shopt -s nullglob
        for f in "$STATE_DIR"/caffeine-run.* "$STATE_DIR"/llm-run.*; do
          pid="''${f##*.}"
          if ! [[ "$pid" =~ ^[0-9]+$ ]] || ! kill -0 "$pid" 2>/dev/null; then
            rm -f "$f"
          fi
        done
        shopt -u nullglob
      }

      has_active_runs() {
        local -a runs=()
        shopt -s nullglob
        runs=("$STATE_DIR"/caffeine-run.* "$STATE_DIR"/llm-run.*)
        shopt -u nullglob
        (( ''${#runs[@]} > 0 ))
      }

      is_persistent_on() {
        reconcile_state
        [[ -e "$FLAG_FILE" || -e "$LEGACY_FLAG_FILE" ]] && is_unit_active
      }

      is_any_active() {
        if is_persistent_on; then
          return 0
        fi
        has_active_runs
      }

      sync_bar() {
        if is_any_active; then
          ironbar var set caffeine_mode true >/dev/null 2>&1 || true
        else
          ironbar var set caffeine_mode false >/dev/null 2>&1 || true
        fi
      }

      notify_state() {
        local body="$1"
        notify-send \
          -h string:x-canonical-private-synchronous:caffeine \
          -u low \
          -t 2500 \
          "Caffeine Mode" \
          "$body" >/dev/null 2>&1 || true
      }

      cmd_on() {
        if ! systemctl --user is-active --quiet "$UNIT_NAME" 2>/dev/null; then
          systemd-run \
            --user \
            --unit=caffeine-keep-awake \
            --collect \
            --description="Caffeine Keep-Awake Inhibitor" \
            systemd-inhibit \
              --what=sleep:handle-lid-switch \
              --who="caffeine" \
              --why="Caffeine keep-awake mode" \
              --mode=block \
              sleep infinity >/dev/null
        fi
        rm -f "$LEGACY_FLAG_FILE"
        touch "$FLAG_FILE"
        sync_bar
        notify_state "ON — sleep & lid-suspend disabled"
      }

      cmd_off() {
        systemctl --user stop "$UNIT_NAME" "$LEGACY_UNIT_NAME" >/dev/null 2>&1 || true
        rm -f "$FLAG_FILE" "$LEGACY_FLAG_FILE"
        sync_bar
        notify_state "OFF — normal sleep restored"
      }

      cmd_run() {
        if (( $# == 0 )); then
          printf 'Usage: caffeine run <command> [args...]\n' >&2
          exit 2
        fi

        RUN_FLAG="$STATE_DIR/caffeine-run.$$"
        touch "$RUN_FLAG"
        sync_bar
        notify_state "Running inhibited: $1"

        cleanup_run() {
          if [[ -n "''${RUN_FLAG:-}" ]]; then
            rm -f "$RUN_FLAG"
            RUN_FLAG=""
          fi
          sync_bar
        }
        trap cleanup_run EXIT INT TERM

        local rc=0
        systemd-inhibit \
          --what=sleep:handle-lid-switch \
          --who="caffeine-run" \
          --why="Caffeine job: $1" \
          --mode=block \
          -- "$@" || rc=$?
        return "$rc"
      }

      case "''${1:-toggle}" in
        on)
          cmd_on
          ;;
        off)
          cmd_off
          ;;
        toggle)
          if is_persistent_on; then
            cmd_off
          else
            cmd_on
          fi
          ;;
        run)
          shift
          cmd_run "$@"
          ;;
        --sync)
          sync_bar
          ;;
        --status|status)
          if [[ "''${2:-}" == "--json" ]]; then
            if is_any_active; then
              printf '{"caffeine":"on","active":true}\n'
            else
              printf '{"caffeine":"off","active":false}\n'
            fi
          else
            if is_any_active; then
              printf 'on\n'
            else
              printf 'off\n'
            fi
          fi
          ;;
        *)
          printf 'Usage: caffeine [on|off|toggle|--status [--json]|--sync|run <cmd...>]\n' >&2
          exit 2
          ;;
      esac
    '';
  };

  llmMode = pkgs.writeShellApplication {
    name = "llm-mode";
    runtimeInputs = [ caffeine ];
    text = ''
      exec caffeine "$@"
    '';
  };
in
{
  inherit
    lockToggle
    screenAwake
    caffeine
    llmMode
    ;
}
