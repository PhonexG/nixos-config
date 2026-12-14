{
  pkgs,
  ironbar,
  controls,
}:

let
  sessionPower = pkgs.writeShellApplication {
    name = "session-power";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.hyprlock
      pkgs.jq
      pkgs.niri
      pkgs.procps
      pkgs.systemd
      pkgs.util-linux
      ironbar
      controls.lockToggle
      controls.screenAwake
      controls.caffeine
    ];
    text = ''
      ensure_niri_socket() {
        if [[ -n "''${NIRI_SOCKET:-}" && -S "$NIRI_SOCKET" ]]; then
          return 0
        fi
        local runtime_dir sock
        runtime_dir="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
        shopt -s nullglob
        for sock in "$runtime_dir"/niri.*.sock; do
          if [[ -S "$sock" ]]; then
            export NIRI_SOCKET="$sock"
            break
          fi
        done
        shopt -u nullglob
      }

      niri_action() {
        ensure_niri_socket
        niri msg action "$@" >/dev/null 2>&1 || true
      }

      is_caffeine_active() {
        [[ "$(caffeine --status)" == "on" ]]
      }

      is_autolock_on() {
        [[ "$(lock-toggle --status)" == "on" ]]
      }

      is_screen_awake() {
        [[ "$(screen-awake --status)" == "on" ]]
      }

      has_external_output() {
        ensure_niri_socket
        niri msg -j outputs 2>/dev/null | jq -e 'keys | any(. != "eDP-1")' >/dev/null 2>&1
      }

      sync_eco_bar() {
        if [[ -f /run/eco-mode/active || -f /tmp/super_eco_active ]]; then
          ironbar var set eco_mode true >/dev/null 2>&1 || true
        else
          ironbar var set eco_mode false >/dev/null 2>&1 || true
        fi
      }

      cmd_lock() {
        local sleep_mode=0
        if [[ "''${1:-}" == "--sleep" ]]; then
          sleep_mode=1
        fi

        if pgrep -x hyprlock >/dev/null 2>&1; then
          exit 0
        fi

        if (( sleep_mode == 1 )); then
          setsid -f hyprlock --immediate-render --no-fade-in </dev/null >/dev/null 2>&1
          for _ in 1 2 3 4 5 6 7 8; do
            if pgrep -x hyprlock >/dev/null 2>&1; then
              break
            fi
            sleep 0.05
          done
          sleep 0.35
        else
          exec hyprlock
        fi
      }

      case "''${1:-}" in
        idle-display-off)
          if is_screen_awake || is_caffeine_active || has_external_output; then
            exit 0
          fi
          if is_autolock_on; then
            cmd_lock --sleep
            niri_action power-off-monitors
          else
            niri_action power-off-monitors
          fi
          ;;
        idle-docked-display-off)
          if ! has_external_output || is_screen_awake || is_caffeine_active; then
            exit 0
          fi
          if is_autolock_on; then
            cmd_lock --sleep
            niri_action power-off-monitors
          else
            niri_action power-off-monitors
          fi
          ;;
        idle-caffeine-display-off|idle-llm-display-off)
          if is_caffeine_active && ! is_screen_awake; then
            niri_action power-off-monitors
          fi
          ;;
        resume-display)
          niri_action power-on-monitors
          ;;
        idle-suspend)
          if is_screen_awake || is_caffeine_active || has_external_output; then
            exit 0
          fi
          systemctl suspend
          ;;
        idle-docked-suspend)
          if ! has_external_output || is_screen_awake || is_caffeine_active; then
            exit 0
          fi
          systemctl suspend
          ;;
        before-sleep)
          if is_autolock_on; then
            cmd_lock --sleep
          fi
          ;;
        after-resume)
          niri_action power-on-monitors
          if command -v display-layout >/dev/null 2>&1; then
            display-layout apply >/dev/null 2>&1 || true
            (
              sleep 1.2
              display-layout apply >/dev/null 2>&1 || true
              niri_action power-on-monitors
              sleep 1.3
              display-layout apply >/dev/null 2>&1 || true
              niri_action power-on-monitors
            ) </dev/null >/dev/null 2>&1 &
          fi
          # Instant F6/F9 mute LED recovery after resume without killing child `pactl subscribe`
          systemctl --user kill --kill-whom=main -s USR1 audio-led-sync.service >/dev/null 2>&1 || true
          sync_eco_bar
          ;;
        lock)
          shift
          cmd_lock "$@"
          ;;
        lid-close)
          if has_external_output; then
            ensure_niri_socket
            for ext in $(niri msg -j outputs 2>/dev/null | jq -r 'keys[] | select(. != "eDP-1")' || true); do
              niri msg output "$ext" on >/dev/null 2>&1 || true
            done
            niri msg output eDP-1 off >/dev/null 2>&1 || true
          elif is_caffeine_active; then
            niri_action power-off-monitors
          fi
          ;;
        lid-open)
          ensure_niri_socket
          niri msg output eDP-1 on >/dev/null 2>&1 || true
          if command -v display-layout >/dev/null 2>&1; then
            display-layout apply >/dev/null 2>&1 || true
          fi
          niri_action power-on-monitors
          ;;
        sync-bar)
          caffeine --sync
          lock-toggle --sync
          screen-awake --sync
          sync_eco_bar
          ;;
        *)
          printf 'Usage: session-power {idle-display-off|idle-caffeine-display-off|resume-display|idle-suspend|before-sleep|after-resume|lock [--sleep]|lid-close|lid-open|sync-bar}\n' >&2
          exit 2
          ;;
      esac
    '';
  };

  ironbarSyncPower = pkgs.writeShellApplication {
    name = "ironbar-sync-power";
    runtimeInputs = [
      pkgs.coreutils
      ironbar
      sessionPower
    ];
    text = ''
      # Wait briefly for Ironbar's IPC socket after start/restart, then push power-state vars.
      for _ in 1 2 3 4 5 6 7 8 9 10; do
        if ironbar var get caffeine_mode >/dev/null 2>&1; then
          session-power sync-bar || true
          exit 0
        fi
        sleep 0.2
      done
    '';
  };
in
{
  inherit sessionPower ironbarSyncPower;
}
