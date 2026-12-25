{
  config,
  lib,
  pkgs,
  settings,
  ...
}:

let
  u = settings.user;
  kb = settings.keyboard;
  desk = settings.desktop;
  app = settings.appearance;
  ui = app.ui;
  f = settings.fonts;

  ironbar = import ./ironbar-package.nix { inherit pkgs; };
  swayosdPkg = import ./swayosd-package.nix { inherit pkgs; };
  wallTransition = import ./wall-transition { inherit pkgs; };

  screenshotAnnotate = pkgs.writeShellApplication {
    name = "screenshot-annotate";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.niri
      pkgs.satty
      pkgs.wl-clipboard
    ];
    text = ''
      mkdir -p "$HOME/Pictures/Screenshots"
      if ! wl-paste --list-types 2>/dev/null | grep -qx 'image/png'; then
        niri msg action screenshot-screen --write-to-disk false >/dev/null 2>&1 || true
        for _ in 1 2 3 4 5 6 7 8 9 10; do
          wl-paste --list-types 2>/dev/null | grep -qx 'image/png' && break
          sleep 0.05
        done
      fi
      wl-paste --type image/png | satty \
        --filename - \
        --default-hide-toolbars \
        --output-filename "$HOME/Pictures/Screenshots/Screenshot_$(date +'%Y-%m-%d_%H-%M-%S').png" \
        --copy-command wl-copy \
        --early-exit \
        --actions-on-enter save-to-clipboard,exit
    '';
  };

  screenshotRegionClipboard = pkgs.writeShellApplication {
    name = "screenshot-region-clipboard";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.niri
    ];
    text = ''
      set -euo pipefail
      tmp="''${XDG_RUNTIME_DIR:-/tmp}/niri-clip-shot-$$.png"
      rm -f "$tmp"
      (
        for _ in $(seq 1 1200); do
          if [ -s "$tmp" ]; then
            sleep 0.2
            rm -f "$tmp"
            exit 0
          fi
          sleep 0.1
        done
        rm -f "$tmp"
      ) </dev/null >/dev/null 2>&1 &
      exec niri msg action screenshot --path "$tmp"
    '';
  };

  osdWatcher = pkgs.writeShellApplication {
    name = "desktop-osd-watch";
    runtimeInputs = [
      pkgs.python3
      pkgs.pulseaudio
      pkgs.systemd
      pkgs.wireplumber
      pkgs.swayosd
    ];
    text = ''
      exec python3 ${./dotfiles/swayosd/watch.py}
    '';
  };

  displayLayout = pkgs.writeShellApplication {
    name = "display-layout";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
      pkgs.niri
    ];
    text = ''
      set -euo pipefail

      INTERNAL="eDP-1"

      is_lid_closed() {
        local state_file
        for state_file in /proc/acpi/button/lid/*/state; do
          [ -r "$state_file" ] || continue
          if grep -qi 'closed' "$state_file"; then
            return 0
          fi
        done
        return 1
      }

      apply_layout() {
        local outputs_json ext internal_on ext_on ext_width ext_x ext_y int_x int_y
        outputs_json="$(niri msg -j outputs 2>/dev/null || printf '{}')"
        ext="$(printf '%s' "$outputs_json" | jq -r --arg i "$INTERNAL" 'keys[] | select(. != $i)' | head -n1 || true)"
        internal_on="$(printf '%s' "$outputs_json" | jq -r --arg i "$INTERNAL" '.[$i].current_mode != null')"

        if [ -z "$ext" ]; then
          if [ "$internal_on" != "true" ]; then
            niri msg output "$INTERNAL" on >/dev/null 2>&1 || true
          fi
          int_x="$(printf '%s' "$outputs_json" | jq -r --arg i "$INTERNAL" '.[$i].logical.x // 0')"
          int_y="$(printf '%s' "$outputs_json" | jq -r --arg i "$INTERNAL" '.[$i].logical.y // 0')"
          if [ "$int_x" != "0" ] || [ "$int_y" != "0" ]; then
            niri msg output "$INTERNAL" position set 0 0 >/dev/null 2>&1 || true
          fi
          return 0
        fi

        ext_on="$(printf '%s' "$outputs_json" | jq -r --arg o "$ext" '.[$o].current_mode != null')"
        if is_lid_closed; then
          if [ "$ext_on" != "true" ]; then
            niri msg output "$ext" on >/dev/null 2>&1 || true
          fi
          if [ "$internal_on" = "true" ]; then
            niri msg output "$INTERNAL" off >/dev/null 2>&1 || true
          fi
          return 0
        fi

        if [ "$ext_on" = "true" ] && [ "$internal_on" = "true" ]; then
          ext_width="$(printf '%s' "$outputs_json" | jq -r --arg o "$ext" '.[$o].logical.width // 0')"
          ext_x="$(printf '%s' "$outputs_json" | jq -r --arg o "$ext" '.[$o].logical.x // 0')"
          ext_y="$(printf '%s' "$outputs_json" | jq -r --arg o "$ext" '.[$o].logical.y // 0')"
          int_x="$(printf '%s' "$outputs_json" | jq -r --arg i "$INTERNAL" '.[$i].logical.x // 0')"
          int_y="$(printf '%s' "$outputs_json" | jq -r --arg i "$INTERNAL" '.[$i].logical.y // 0')"

          if [ "$ext_width" -gt 0 ] 2>/dev/null; then
            if [ "$ext_x" != "0" ] || [ "$ext_y" != "0" ]; then
              niri msg output "$ext" position set 0 0 >/dev/null 2>&1 || true
            fi
            if [ "$int_x" != "$ext_width" ] || [ "$int_y" != "0" ]; then
              niri msg output "$INTERNAL" position set "$ext_width" 0 >/dev/null 2>&1 || true
            fi
          fi
        fi
      }

      case "''${1:-apply}" in
        apply)
          apply_layout
          ;;
        watch)
          apply_layout
          niri msg -j event-stream 2>/dev/null | while IFS= read -r line; do
            case "$line" in
              *OutputsChanged*|*WorkspacesChanged*)
                sleep 0.2
                apply_layout
                ;;
            esac
          done
          ;;
        *)
          printf 'Usage: display-layout {apply|watch}\n' >&2
          exit 2
          ;;
      esac
    '';
  };

  projectorMode = pkgs.writeShellApplication {
    name = "projector-mode";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.fuzzel
      pkgs.jq
      pkgs.libnotify
      pkgs.niri
      pkgs.util-linux
    ];
    text = ''
      set -euo pipefail

      INTERNAL="eDP-1"
      RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/tmp}"
      WATCH_PID_FILE="$RUNTIME_DIR/projector-watch.pid"

      stop_watcher() {
        if [ -f "$WATCH_PID_FILE" ]; then
          local old_pid
          old_pid="$(cat "$WATCH_PID_FILE" 2>/dev/null || true)"
          if [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
            kill "$old_pid" 2>/dev/null || true
          fi
          rm -f "$WATCH_PID_FILE"
        fi
      }

      start_unplug_watcher() {
        local target="$1"
        stop_watcher
        setsid -f "$0" _watch "$target" </dev/null >/dev/null 2>&1
      }

      if [ "''${1:-}" = "_watch" ]; then
        target="''${2:-}"
        [ -n "$target" ] || exit 0
        printf '%s\n' "$$" > "$WATCH_PID_FILE"
        trap 'rm -f "$WATCH_PID_FILE"' EXIT
        niri msg -j event-stream 2>/dev/null | while IFS= read -r line; do
          case "$line" in
            *WorkspacesChanged*|*OutputsChanged*)
              ext_alive="$(niri msg -j outputs 2>/dev/null | jq -r --arg o "$target" 'if has($o) and .[$o].current_mode != null then "yes" else "no" end' 2>/dev/null || printf 'no')"
              if [ "$ext_alive" != "yes" ]; then
                niri msg output "$INTERNAL" on >/dev/null 2>&1 || true
                notify-send "Display" "Зовнішній екран відключено — повернено $INTERNAL" || true
                exit 0
              fi
              ;;
          esac
        done
        exit 0
      fi

      outputs_json="$(niri msg -j outputs 2>/dev/null || printf '{}')"
      internal_on="$(printf '%s' "$outputs_json" | jq -r --arg i "$INTERNAL" '.[$i].current_mode != null')"
      ext="$(printf '%s' "$outputs_json" | jq -r --arg i "$INTERNAL" 'keys[] | select(. != $i)' | head -n1 || true)"

      if [ -z "$ext" ]; then
        stop_watcher
        if [ "$internal_on" != "true" ]; then
          niri msg output "$INTERNAL" on >/dev/null 2>&1 || true
          notify-send "Display" "Увімкнено екран ноутбука ($INTERNAL)" || true
        else
          notify-send "Display" "Зовнішній дисплей не підключено" || true
        fi
        exit 0
      fi

      ext_on="$(printf '%s' "$outputs_json" | jq -r --arg o "$ext" '.[$o].current_mode != null')"
      ext_res="$(printf '%s' "$outputs_json" | jq -r --arg o "$ext" '
        .[$o] as $d |
        if $d.current_mode != null then
          "\($d.modes[$d.current_mode].width)x\($d.modes[$d.current_mode].height)"
        elif ($d.modes | length) > 0 then
          "\($d.modes[0].width)x\($d.modes[0].height)"
        else
          ""
        end
      ')"

      current_state="extend"
      if [ "$ext_on" = "true" ] && [ "$internal_on" != "true" ]; then
        current_state="external-only"
      elif [ "$ext_on" != "true" ] && [ "$internal_on" = "true" ]; then
        current_state="laptop-only"
      fi

      mark() {
        if [ "$current_state" = "$1" ]; then
          printf '  ●'
        fi
      }

      mode="''${1:-menu}"
      if [ "$mode" = "menu" ]; then
        prompt="Display ($ext"
        [ -n "$ext_res" ] && prompt="$prompt · $ext_res"
        prompt="$prompt)  "

        items=(
          "󰍹  Extend (Розширений)$(mark extend)"
          "󰐨  External Only (Тільки зовнішній)$(mark external-only)"
          "󰌢  Laptop Only (Тільки ноутбук)$(mark laptop-only)"
        )
        if [ "$current_state" = "extend" ]; then
          items+=(
            "󰁔  Move Window → $ext"
            "󰹑  Move Workspace → $ext"
          )
        fi

        choice="$(printf '%s\n' "''${items[@]}" | fuzzel --dmenu --prompt "$prompt" --width 42 --lines "''${#items[@]}" || true)"
        case "$choice" in
          *Extend*) mode="extend" ;;
          *External\ Only*) mode="external-only" ;;
          *Laptop\ Only*) mode="laptop-only" ;;
          *Move\ Window*) mode="move-window" ;;
          *Move\ Workspace*) mode="move-workspace" ;;
          *) exit 0 ;;
        esac
      fi

      case "$mode" in
        extend)
          stop_watcher
          niri msg output "$INTERNAL" on >/dev/null 2>&1 || true
          niri msg output "$ext" on >/dev/null 2>&1 || true
          if command -v display-layout >/dev/null 2>&1; then
            display-layout apply >/dev/null 2>&1 || true
          fi
          notify-send "Display" "Розширений екран ($ext зліва)" || true
          ;;
        external-only|projector-only)
          niri msg output "$ext" on >/dev/null 2>&1 || true
          niri msg output "$ext" position auto >/dev/null 2>&1 || true
          niri msg output "$INTERNAL" off >/dev/null 2>&1 || true
          start_unplug_watcher "$ext"
          notify-send "Display" "Тільки зовнішній екран ($ext)" || true
          ;;
        laptop-only)
          stop_watcher
          niri msg output "$INTERNAL" on >/dev/null 2>&1 || true
          niri msg output "$ext" off >/dev/null 2>&1 || true
          notify-send "Display" "Тільки ноутбук ($INTERNAL)" || true
          ;;
        move-window)
          niri msg action move-window-to-monitor "$ext" >/dev/null 2>&1 || true
          notify-send "Display" "Вікно перенесено на $ext" || true
          ;;
        move-workspace)
          niri msg action move-workspace-to-monitor "$ext" >/dev/null 2>&1 || true
          notify-send "Display" "Робочий стіл перенесено на $ext" || true
          ;;
      esac
    '';
  };

  browserPreload = pkgs.writeShellApplication {
    name = "browser-preload";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
    ];
    text = ''
      # Pre-warm browser binaries and profile startup files into Linux RAM page cache
      # (oneshot, 0% idle CPU, zero hidden windows or extra workspaces).
      bin_path="$(command -v "${u.browser}" 2>/dev/null || true)"
      if [ -n "$bin_path" ]; then
        real_bin="$(readlink -f "$bin_path" 2>/dev/null || printf '%s' "$bin_path")"
        lib_dir="$(dirname "$real_bin")/../lib"
        if [ -d "$lib_dir" ]; then
          find -L "$lib_dir" -maxdepth 3 -type f \
            \( -name 'libxul.so' -o -name 'omni.ja' -o -name 'libmoz*.so' -o -name 'zen-bin' \) \
            -exec cat {} + >/dev/null 2>&1 || true
        fi
      fi

      for base in "$HOME/.config/zen" "$HOME/.cache/zen"; do
        [ -d "$base" ] || continue
        find "$base" -maxdepth 3 -type f \
          \( -name 'places.sqlite' -o -name 'favicons.sqlite' -o -name 'sessionstore.jsonlz4' \
             -o -name 'xulstore.json' -o -name 'prefs.js' -o -name 'cookies.sqlite' \
             -o -path '*/startupCache/*' \) \
          -exec cat {} + >/dev/null 2>&1 || true
      done
    '';
  };

  swayosdCss = pkgs.writeText "swayosd-style.css" ''
    /* Bottom-center OSD (tokens managed in /etc/nixos/settings.nix) */
    window#osd {
        min-width: 140px;
        border-radius: ${toString ui.radius}px;
        border: ${toString ui.borderWidth}px solid #3b4252;
        background: #252a34;
        box-shadow: none;
    }

    window#osd #container {
        margin: 6px 12px;
    }

    window#osd image,
    window#osd label {
        color: #cfd6e2;
    }

    window#osd image {
        -gtk-icon-size: ${toString ui.osdIconSize}px;
        min-width: ${toString ui.osdIconSize}px;
        min-height: ${toString ui.osdIconSize}px;
    }

    window#osd label {
        font-family: "${f.mono}", monospace;
        font-size: ${toString f.sizes.osd}px;
        min-width: 26px;
    }

    window#osd progressbar {
        min-width: 76px;
        min-height: 4px;
        background: transparent;
        border: none;
    }

    window#osd trough,
    window#osd progress {
        min-width: 0;
        min-height: 4px;
        border-radius: 999px;
        border: none;
        padding: 0;
        margin: 0;
        box-shadow: none;
        background-image: none;
    }

    window#osd trough {
        background: #3b4252;
    }

    window#osd progress {
        background: #88a4d4;
    }

    window#osd progressbar:disabled,
    window#osd image:disabled {
        opacity: 0.5;
    }
  '';

  vrrBlock =
    if desk.vrr == "on-demand" then
      ''
        output "eDP-1" {
            variable-refresh-rate on-demand=true
        }
      ''
    else if desk.vrr == "on" then
      ''
        output "eDP-1" {
            variable-refresh-rate
        }
      ''
    else
      "";

  niriConfig = ''
    // Generated from /etc/nixos/settings.nix + /etc/nixos/home/desktop.nix

    input {
        keyboard {
            xkb {
                layout "${kb.layout}"
                ${lib.optionalString (kb.variant != "") ''variant "${kb.variant}"''}
                options "${kb.options}"
            }

            repeat-delay ${toString kb.repeatDelay}
            repeat-rate ${toString kb.repeatRate}

            numlock
        }

        touchpad {
            ${lib.optionalString desk.touchpad.tap "tap"}
            ${lib.optionalString desk.touchpad.dwt "dwt"}
            ${lib.optionalString desk.touchpad.naturalScroll "natural-scroll"}
        }

        mouse {
            accel-profile "${desk.mouse.accelProfile}"
            accel-speed ${builtins.toJSON desk.mouse.accelSpeed}
            scroll-factor ${builtins.toJSON desk.mouse.scrollFactor}
        }

        focus-follows-mouse max-scroll-amount="0%"
        disable-power-key-handling
    }

    ${vrrBlock}

    switch-events {
        lid-close { spawn "session-power" "lid-close"; }
        lid-open { spawn "session-power" "lid-open"; }
    }

    cursor {
        xcursor-theme "${app.cursor.name}"
        xcursor-size ${toString app.cursor.size}
    }

    layout {
        gaps ${toString desk.gaps}
        center-focused-column "never"

        preset-column-widths {
            proportion 0.33333
            proportion 0.5
            proportion 0.66667
        }

        default-column-width { proportion 0.5; }
    }

    // Service autostart (Ironbar, SwayNC, SwayOSD, cliphist run as systemd user services)
    spawn-at-startup "dbus-update-activation-environment" "--systemd" "WAYLAND_DISPLAY" "XDG_CURRENT_DESKTOP"
    spawn-at-startup "bash" "-c" "~/.config/niri/scripts/apply-wallpaper.sh"

    hotkey-overlay {
        skip-at-startup
        hide-not-bound
    }

    screenshot-path "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png"

    animations {
        window-open {
            off
        }
    }

    window-rule {
        match app-id=r#"^(firefox|zen-beta|zen)$"# title="^Picture-in-Picture$"
        open-floating true
    }

    window-rule {
        match app-id=r#"^(nmtui-float|nm-connection-editor|\.blueman-manager-wrapped|blueman-manager|com\.saivert\.pwvucontrol|pwvucontrol)$"#
        open-floating true
    }

    window-rule {
        match app-id=r#"^kitty$"#
        focus-ring {
            off
        }
        border {
            off
        }
    }

    binds {
        Mod+Shift+Slash { show-hotkey-overlay; }

        // --- Core applications and menus ---
        Mod+Return hotkey-overlay-title="<span foreground='#88a4d4'>Apps</span> · Terminal (Kitty)" { spawn "${u.terminal}"; }
        Mod+Q { close-window; }
        Mod+Shift+E { quit; }
        Mod+E hotkey-overlay-title="<span foreground='#88a4d4'>Apps</span> · Files (Thunar)" { spawn "thunar"; }
        Mod+D hotkey-overlay-title="<span foreground='#88a4d4'>Menu</span> · App Launcher" { spawn "~/.config/niri/scripts/menu-control.sh" "launcher"; }
        Mod+F { fullscreen-window; }

        Mod+Ctrl+Alt+B hotkey-overlay-title="<span foreground='#88c0d0'>UI</span> · Toggle Side Bar" { spawn-sh "~/.config/ironbar/controls.sh bar-toggle"; }
        Mod+X hotkey-overlay-title="<span foreground='#ebcb8b'>Power</span> · Power Menu" { spawn "~/.config/niri/scripts/menu-control.sh" "power"; }
        Mod+Alt+L hotkey-overlay-title="<span foreground='#ebcb8b'>Power</span> · Lock Screen" { spawn "~/.config/niri/scripts/lock.sh"; }
        Mod+Alt+K hotkey-overlay-title="<span foreground='#ebcb8b'>Power</span> · Toggle Auto-Lock" { spawn "lock-toggle" "toggle"; }
        Mod+Alt+C hotkey-overlay-title="<span foreground='#ebcb8b'>Power</span> · Toggle Caffeine (No Sleep / Lid)" { spawn "caffeine" "toggle"; }
        Mod+Alt+D hotkey-overlay-title="<span foreground='#ebcb8b'>Power</span> · Toggle Keep Screen On" { spawn "screen-awake" "toggle"; }
        Mod+W hotkey-overlay-title="<span foreground='#88a4d4'>Menu</span> · Wallpaper Picker" { spawn "~/.config/niri/scripts/menu-control.sh" "wallpaper"; }
        Mod+Shift+T hotkey-overlay-title="<span foreground='#88a4d4'>Menu</span> · Theme Switcher" { spawn "~/.config/niri/scripts/menu-control.sh" "theme"; }
        Mod+B hotkey-overlay-title="<span foreground='#88a4d4'>Apps</span> · Browser (Zen)" { spawn "${u.browser}"; }
        Mod+N hotkey-overlay-title="<span foreground='#88a4d4'>Menu</span> · Notifications" { spawn "swaync-client" "-t"; }
        Mod+Shift+C hotkey-overlay-title="<span foreground='#88a4d4'>Menu</span> · Clipboard History" { spawn "~/.config/niri/scripts/menu-control.sh" "clipboard"; }

        Mod+Ctrl+M hotkey-overlay-title="<span foreground='#ebcb8b'>Power</span> · Toggle Eco Mode" { spawn "sudo" "toggle-eco"; }
        Mod+Shift+R hotkey-overlay-title="<span foreground='#88c0d0'>UI</span> · Reload Session" { spawn "~/.config/niri/scripts/reload-session.sh"; }

        Mod+C                      allow-when-locked=true hotkey-overlay-title="<span foreground='#ebcb8b'>Audio</span> · Toggle Microphone Mute" { spawn-sh "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"; }
        XF86AudioMicMute           allow-when-locked=true hotkey-overlay-title=null { spawn-sh "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"; }
        Shift+XF86AudioRaiseVolume allow-when-locked=true hotkey-overlay-title=null { spawn-sh "wpctl set-volume -l 1 @DEFAULT_AUDIO_SOURCE@ 5%+"; }
        Shift+XF86AudioLowerVolume allow-when-locked=true hotkey-overlay-title=null { spawn-sh "wpctl set-volume @DEFAULT_AUDIO_SOURCE@ 5%-"; }
        XF86AudioRaiseVolume allow-when-locked=true hotkey-overlay-title=null { spawn-sh "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"; }
        XF86AudioLowerVolume allow-when-locked=true hotkey-overlay-title=null { spawn-sh "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"; }
        XF86AudioMute        allow-when-locked=true hotkey-overlay-title=null { spawn-sh "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"; }

        XF86AudioPlay        allow-when-locked=true hotkey-overlay-title=null { spawn-sh "playerctl play-pause"; }
        XF86AudioPause       allow-when-locked=true hotkey-overlay-title=null { spawn-sh "playerctl play-pause"; }
        XF86AudioStop        allow-when-locked=true hotkey-overlay-title=null { spawn-sh "playerctl stop"; }
        XF86AudioPrev        allow-when-locked=true hotkey-overlay-title=null { spawn-sh "playerctl previous"; }
        XF86AudioNext        allow-when-locked=true hotkey-overlay-title=null { spawn-sh "playerctl next"; }

        XF86MonBrightnessUp   allow-when-locked=true hotkey-overlay-title=null { spawn "brightnessctl" "s" "5%+"; }
        XF86MonBrightnessDown allow-when-locked=true hotkey-overlay-title=null { spawn "brightnessctl" "s" "5%-"; }

        Mod+O repeat=false { toggle-overview; }

        Mod+Left  { focus-column-left; }
        Mod+Down  { focus-window-down; }
        Mod+Up    { focus-window-up; }
        Mod+Right { focus-column-right; }
        Mod+H     { focus-column-left; }
        Mod+J     { focus-window-down; }
        Mod+K     { focus-window-up; }
        Mod+L     { focus-column-right; }

        Mod+Ctrl+Left  { move-column-left; }
        Mod+Ctrl+Down  { move-window-down; }
        Mod+Ctrl+Up    { move-window-up; }
        Mod+Ctrl+Right { move-column-right; }
        Mod+Ctrl+H     { move-column-left; }
        Mod+Ctrl+J     { move-window-down; }
        Mod+Ctrl+K     { move-window-up; }
        Mod+Ctrl+L     { move-column-right; }

        Mod+Home { focus-column-first; }
        Mod+End  { focus-column-last; }
        Mod+Ctrl+Home { move-column-to-first; }
        Mod+Ctrl+End  { move-column-to-last; }

        Mod+Shift+Left  { focus-monitor-left; }
        Mod+Shift+Down  { focus-monitor-down; }
        Mod+Shift+Up    { focus-monitor-up; }
        Mod+Shift+Right { focus-monitor-right; }
        Mod+Shift+H     { focus-monitor-left; }
        Mod+Shift+J     { focus-monitor-down; }
        Mod+Shift+K     { focus-monitor-up; }
        Mod+Shift+L     { focus-monitor-right; }

        Mod+Shift+Ctrl+Left  { move-column-to-monitor-left; }
        Mod+Shift+Ctrl+Down  { move-column-to-monitor-down; }
        Mod+Shift+Ctrl+Up    { move-column-to-monitor-up; }
        Mod+Shift+Ctrl+Right { move-column-to-monitor-right; }
        Mod+Shift+Ctrl+H     { move-column-to-monitor-left; }
        Mod+Shift+Ctrl+J     { move-column-to-monitor-down; }
        Mod+Shift+Ctrl+K     { move-column-to-monitor-up; }
        Mod+Shift+Ctrl+L     { move-column-to-monitor-right; }

        Mod+Page_Down      { focus-workspace-down; }
        Mod+Page_Up        { focus-workspace-up; }
        Mod+U              { focus-workspace-down; }
        Mod+I              { focus-workspace-up; }
        Mod+Ctrl+Page_Down { move-column-to-workspace-down; }
        Mod+Ctrl+Page_Up   { move-column-to-workspace-up; }
        Mod+Ctrl+U         { move-column-to-workspace-down; }
        Mod+Ctrl+I         { move-column-to-workspace-up; }

        Mod+Shift+Page_Down { move-workspace-down; }
        Mod+Shift+Page_Up   { move-workspace-up; }
        Mod+Shift+U         { move-workspace-down; }
        Mod+Shift+I         { move-workspace-up; }

        Mod+WheelScrollDown      cooldown-ms=150 { focus-workspace-down; }
        Mod+WheelScrollUp        cooldown-ms=150 { focus-workspace-up; }
        Mod+Ctrl+WheelScrollDown cooldown-ms=150 { move-column-to-workspace-down; }
        Mod+Ctrl+WheelScrollUp   cooldown-ms=150 { move-column-to-workspace-up; }

        Mod+WheelScrollRight      { focus-column-right; }
        Mod+WheelScrollLeft       { focus-column-left; }
        Mod+Ctrl+WheelScrollRight { move-column-right; }
        Mod+Ctrl+WheelScrollLeft  { move-column-left; }

        Mod+Shift+WheelScrollDown      { focus-column-right; }
        Mod+Shift+WheelScrollUp        { focus-column-left; }
        Mod+Ctrl+Shift+WheelScrollDown { move-column-right; }
        Mod+Ctrl+Shift+WheelScrollUp   { move-column-left; }

        Mod+1 { focus-workspace 1; }
        Mod+2 { focus-workspace 2; }
        Mod+3 { focus-workspace 3; }
        Mod+4 { focus-workspace 4; }
        Mod+5 { focus-workspace 5; }
        Mod+6 { focus-workspace 6; }
        Mod+7 { focus-workspace 7; }
        Mod+8 { focus-workspace 8; }
        Mod+9 { focus-workspace 9; }

        Mod+Shift+1 { move-column-to-workspace 1; }
        Mod+Shift+2 { move-column-to-workspace 2; }
        Mod+Shift+3 { move-column-to-workspace 3; }
        Mod+Shift+4 { move-column-to-workspace 4; }
        Mod+Shift+5 { move-column-to-workspace 5; }
        Mod+Shift+6 { move-column-to-workspace 6; }
        Mod+Shift+7 { move-column-to-workspace 7; }
        Mod+Shift+8 { move-column-to-workspace 8; }
        Mod+Shift+9 { move-column-to-workspace 9; }

        Mod+BracketLeft  { consume-or-expel-window-left; }
        Mod+BracketRight { consume-or-expel-window-right; }
        Mod+Comma        { consume-window-into-column; }
        Mod+Period       { expel-window-from-column; }

        Mod+R            { switch-preset-column-width; }
        Mod+Shift+A      { switch-preset-column-width-back; }
        Mod+Ctrl+Shift+R { switch-preset-window-height; }
        Mod+Ctrl+R       { reset-window-height; }

        Mod+M { maximize-window-to-edges; }
        Mod+Ctrl+F { expand-column-to-available-width; }
        Mod+Ctrl+C { center-visible-columns; }

        Mod+Minus { set-column-width "-10%"; }
        Mod+Equal { set-column-width "+10%"; }
        Mod+Shift+Minus { set-window-height "-10%"; }
        Mod+Shift+Equal { set-window-height "+10%"; }

        Mod+Alt+Equal hotkey-overlay-title="<span foreground='#88c0d0'>UI</span> · Blur Up" { spawn "/etc/nixos/scripts/blur-adjust.sh" "up"; }
        Mod+Alt+Minus hotkey-overlay-title="<span foreground='#88c0d0'>UI</span> · Blur Down" { spawn "/etc/nixos/scripts/blur-adjust.sh" "down"; }
        Mod+Alt+0     hotkey-overlay-title="<span foreground='#88c0d0'>UI</span> · Toggle Blur" { spawn "/etc/nixos/scripts/blur-adjust.sh" "toggle"; }

        Mod+V       { toggle-window-floating; }
        Mod+Shift+V { switch-focus-between-floating-and-tiling; }

        Print           hotkey-overlay-title="<span foreground='#a3be8c'>Shot</span> · Region → Clipboard" { spawn "screenshot-region-clipboard"; }
        Shift+Print     hotkey-overlay-title="<span foreground='#a3be8c'>Shot</span> · Region → Save + Copy" { screenshot; }
        Ctrl+Print      hotkey-overlay-title="<span foreground='#a3be8c'>Shot</span> · Annotate in Satty" { spawn "screenshot-annotate"; }
        Mod+Print       hotkey-overlay-title="<span foreground='#a3be8c'>Shot</span> · Fullscreen → Clipboard" { screenshot-screen write-to-disk=false; }
        Mod+Shift+Print hotkey-overlay-title="<span foreground='#a3be8c'>Shot</span> · Fullscreen → Save + Copy" { screenshot-screen; }
        Alt+Print       hotkey-overlay-title="<span foreground='#a3be8c'>Shot</span> · Window → Clipboard" { screenshot-window write-to-disk=false; }
        Alt+Shift+Print hotkey-overlay-title="<span foreground='#a3be8c'>Shot</span> · Window → Save + Copy" { screenshot-window; }

        Mod+Escape allow-inhibiting=false { toggle-keyboard-shortcuts-inhibit; }
        Mod+P hotkey-overlay-title="<span foreground='#88c0d0'>UI</span> · Display / Projector" { spawn "~/.config/niri/scripts/menu-control.sh" "display"; }
        Mod+Shift+P { power-off-monitors; }
    }

    include "${u.homeDirectory}/.config/themes/current/niri.kdl"
  '';
in
{
  home.packages = [
    ironbar
    wallTransition
    displayLayout
    projectorMode
    screenshotAnnotate
    screenshotRegionClipboard
  ];

  home.file.".config/niri/scripts" = {
    source = ./dotfiles/niri/scripts;
    recursive = true;
    executable = true;
  };

  # ----------------------------------------------------------------------------
  # Прогрів бібліотек і профілю браузера в ОЗП на старті (0% CPU у простої)
  # ----------------------------------------------------------------------------
  systemd.user.services.browser-preload = lib.mkIf desk.preloadBrowser {
    Unit = {
      Description = "Pre-warm browser libraries and profile in RAM page cache";
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${browserPreload}/bin/browser-preload";
      Environment = [ "PATH=/run/current-system/sw/bin:/etc/profiles/per-user/${u.name}/bin" ];
      Nice = 19;
      IOSchedulingClass = "idle";
      CPUSchedulingPolicy = "idle";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.services.niri-display-layout = {
    Unit = {
      Description = "Keep external monitor positioned left of internal display and handle clamshell";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
      X-Restart-Triggers = [ "${config.xdg.configFile."swaync/style.css".source}" ];
    };
    Service = {
      ExecStart = "${displayLayout}/bin/display-layout watch";
      Restart = "on-failure";
      RestartSec = 2;
      TimeoutStopSec = 3;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.services.polkit-gnome-authentication-agent-1 = {
    Unit = {
      Description = "PolicyKit Authentication Agent (GNOME)";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
      X-Restart-Triggers = [ "${config.xdg.configFile."swaync/style.css".source}" ];
    };
    Service = {
      ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
      Restart = "on-failure";
      RestartSec = 2;
      TimeoutStopSec = 3;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # ----------------------------------------------------------------------------
  # Ironbar (панель)
  # ----------------------------------------------------------------------------
  systemd.user.services.ironbar = {
    Unit = {
      Description = "Ironbar desktop panel";
      After = [
        "graphical-session-pre.target"
        "graphical-session.target"
        "pipewire-pulse.service"
      ];
      PartOf = [
        "graphical-session.target"
        "pipewire-pulse.service"
      ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
      X-Restart-Triggers = [ "${config.xdg.configFile."ironbar/style.css".source}" ];
    };
    Service = {
      ExecStart = "${ironbar}/bin/ironbar";
      Environment = [
        "IRONBAR_LOG=error"
        "IRONBAR_FILE_LOG=error"
        "LC_NUMERIC=en_US.UTF-8"
        "LC_TIME=en_US.UTF-8"
        "LC_MESSAGES=en_US.UTF-8"
      ];
      Restart = "on-failure";
      RestartSec = 2;
      KillMode = "control-group";
      TimeoutStopSec = 3;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # ----------------------------------------------------------------------------
  # SwayNC (сповіщення)
  # ----------------------------------------------------------------------------
  systemd.user.services.swaync = {
    Unit = {
      Description = "Swaync notification daemon";
      Documentation = "https://github.com/ErikReider/SwayNotificationCenter";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
      X-Restart-Triggers = [ "${config.xdg.configFile."swaync/style.css".source}" ];
    };
    Service = {
      Type = "dbus";
      BusName = "org.freedesktop.Notifications";
      ExecStart = "${pkgs.swaynotificationcenter}/bin/swaync";
      Restart = "on-failure";
      RestartSec = 2;
      TimeoutStopSec = 3;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # ----------------------------------------------------------------------------
  # SwayOSD (пасивний індикатор гучності/яскравості, 0% фонових пробуджень)
  # ----------------------------------------------------------------------------
  services.swayosd = {
    enable = true;
    package = swayosdPkg;
    topMargin = 0.92;
    stylePath = "${swayosdCss}";
  };

  systemd.user.services.swayosd.Service = {
    Environment = [ "LC_MESSAGES=en_US.UTF-8" ];
    TimeoutStopSec = 3;
  };

  systemd.user.services.desktop-osd = {
    Unit = {
      Description = "Volume and brightness OSD observer";
      After = [
        "graphical-session-pre.target"
        "graphical-session.target"
        "swayosd.service"
      ];
      Wants = [ "swayosd.service" ];
      PartOf = [ "graphical-session.target" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
      X-Restart-Triggers = [ "${config.xdg.configFile."swaync/style.css".source}" ];
    };
    Service = {
      ExecStart = "${osdWatcher}/bin/desktop-osd-watch";
      Restart = "on-failure";
      RestartSec = 2;
      KillMode = "control-group";
      TimeoutStopSec = 3;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # ----------------------------------------------------------------------------
  # Конфіги та скрипти робочого столу
  # ----------------------------------------------------------------------------
  xdg.configFile = {
    "niri/config.kdl".text = niriConfig;
    "niri/wallpapers/default.png".source = ./dotfiles/niri/default.png;

    "ironbar/panel-status.py".source = ./dotfiles/ironbar/panel-status.py;
    "ironbar/notifications.py".source = ./dotfiles/ironbar/notifications.py;
    "ironbar/battery-status.sh" = {
      source = ./dotfiles/ironbar/battery-status.sh;
      executable = true;
    };
    "ironbar/controls.sh" = {
      source = ./dotfiles/ironbar/controls.sh;
      executable = true;
    };

    "swayosd/config.toml".source = ./dotfiles/swayosd/config.toml;
    "swayosd/style.css".source = swayosdCss;
  };
}
