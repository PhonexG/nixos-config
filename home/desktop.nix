{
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
  f = settings.fonts;

  fmtNum =
    n:
    let
      s = toString n;
      parts = lib.splitString "." s;
      trimZeros = frac: if lib.hasSuffix "0" frac then trimZeros (lib.removeSuffix "0" frac) else frac;
    in
    if lib.length parts == 2 then
      let
        frac = trimZeros (lib.elemAt parts 1);
      in
      if frac == "" then lib.elemAt parts 0 else "${lib.elemAt parts 0}.${frac}"
    else
      s;

  ironbar = import ./ironbar-package.nix { inherit pkgs; };
  swayosd = import ./swayosd-package.nix { inherit pkgs; };
  wallTransition = import ./wall-transition { inherit pkgs; };

  osdWatcher = pkgs.writeShellApplication {
    name = "desktop-osd-watch";
    runtimeInputs = [
      pkgs.python3
      pkgs.pulseaudio
      pkgs.systemd
      pkgs.wireplumber
      swayosd
    ];
    text = ''
      exec python3 ${./dotfiles/swayosd/watch.py}
    '';
  };

  openZen = pkgs.writeShellApplication {
    name = "open-zen";
    runtimeInputs = [
      pkgs.jq
      pkgs.niri
      pkgs.procps
    ];
    text = ''
      browser="${u.browser}"
      win_info="$(niri msg -j windows 2>/dev/null | jq -r --arg b "$browser" 'first(.[] | select(.app_id == $b)) // empty')"
      if [ -n "$win_info" ]; then
        win_id="$(printf '%s' "$win_info" | jq -r '.id')"
        win_ws="$(printf '%s' "$win_info" | jq -r '.workspace_id // empty')"
        cur_ws_info="$(niri msg -j workspaces 2>/dev/null | jq -r 'first(.[] | select(.is_focused)) // empty')"
        cur_ws_id="$(printf '%s' "$cur_ws_info" | jq -r '.id // empty')"
        cur_ws_idx="$(printf '%s' "$cur_ws_info" | jq -r '.idx // empty')"

        if [ -n "$cur_ws_idx" ] && [ "$win_ws" != "$cur_ws_id" ]; then
          niri msg action move-window-to-workspace --window-id "$win_id" --focus false "$cur_ws_idx"
        fi
        exec niri msg action focus-window --id "$win_id"
      fi

      if ! pgrep -x "$browser" >/dev/null 2>&1; then
        exec "$browser"
      fi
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
    /* Bottom-center OSD (font & size managed in /etc/nixos/settings.nix) */
    window#osd {
        min-width: 180px;
        border-radius: 6px;
        border: 1px solid #3b4252;
        background: #252a34;
        box-shadow: none;
    }

    window#osd #container {
        margin: 4px 8px;
    }

    window#osd image,
    window#osd label {
        color: #cfd6e2;
    }

    window#osd label {
        font-family: "${f.mono}", monospace;
        font-size: ${toString f.sizes.osd}px;
        min-width: 32px;
    }

    window#osd progressbar {
        min-width: 96px;
        min-height: 3px;
        background: transparent;
        border: none;
    }

    window#osd trough,
    window#osd progress {
        min-width: 0;
        min-height: 3px;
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
            accel-speed ${fmtNum desk.mouse.accelSpeed}
        }

        trackpoint {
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

        struts {
        }
    }

    // Service autostart (Ironbar, SwayNC, SwayOSD, cliphist run as systemd user services)
    spawn-at-startup "dbus-update-activation-environment" "--systemd" "WAYLAND_DISPLAY" "XDG_CURRENT_DESKTOP"
    spawn-at-startup "bash" "-c" "~/.config/niri/scripts/apply-wallpaper.sh"

    workspace "main"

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
        match app-id=r#"^org\.wezfurlong\.wezterm$"#
        default-column-width {}
    }

    window-rule {
        match app-id=r#"firefox$"# title="^Picture-in-Picture$"
        open-floating true
    }

    window-rule {
        match app-id=r#"^(nmtui-float|nm-connection-editor|\.blueman-manager-wrapped|blueman-manager)$"#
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
        Mod+Shift+Q { close-window; }
        Mod+Shift+E { quit; }
        Mod+E hotkey-overlay-title="<span foreground='#88a4d4'>Apps</span> · Files (Thunar)" { spawn "thunar"; }
        Mod+D hotkey-overlay-title="<span foreground='#88a4d4'>Menu</span> · App Launcher" { spawn "~/.config/niri/scripts/menu-control.sh" "launcher"; }
        Mod+F { fullscreen-window; }
        Mod+Space { toggle-window-floating; }

        Mod+Ctrl+Alt+B hotkey-overlay-title="<span foreground='#88c0d0'>UI</span> · Toggle Top Bar" { spawn-sh "~/.config/ironbar/controls.sh bar-toggle"; }
        Mod+X hotkey-overlay-title="<span foreground='#ebcb8b'>Power</span> · Power Menu" { spawn "~/.config/niri/scripts/menu-control.sh" "power"; }
        Mod+Alt+L hotkey-overlay-title="<span foreground='#ebcb8b'>Power</span> · Lock Screen" { spawn "~/.config/niri/scripts/lock.sh"; }
        Mod+Alt+K hotkey-overlay-title="<span foreground='#ebcb8b'>Power</span> · Toggle Auto-Lock" { spawn "lock-toggle" "toggle"; }
        Mod+Alt+C hotkey-overlay-title="<span foreground='#ebcb8b'>Power</span> · Toggle Caffeine" { spawn "caffeine" "toggle"; }
        Mod+Alt+D hotkey-overlay-title="<span foreground='#ebcb8b'>Power</span> · Toggle Screen Awake" { spawn "screen-awake" "toggle"; }
        Mod+W hotkey-overlay-title="<span foreground='#88a4d4'>Menu</span> · Wallpaper Picker" { spawn "~/.config/niri/scripts/menu-control.sh" "wallpaper"; }
        Mod+Shift+T hotkey-overlay-title="<span foreground='#88a4d4'>Menu</span> · Theme Switcher" { spawn "/etc/nixos/scripts/theme-switcher.sh"; }
        Mod+B hotkey-overlay-title="<span foreground='#88a4d4'>Apps</span> · Browser (Zen)" { spawn "open-zen"; }
        Mod+N hotkey-overlay-title="<span foreground='#88a4d4'>Menu</span> · Notifications" { spawn "swaync-client" "-t"; }
        Mod+C hotkey-overlay-title="<span foreground='#88a4d4'>Menu</span> · Clipboard History" { spawn "~/.config/niri/scripts/menu-control.sh" "clipboard"; }

        Mod+Ctrl+M hotkey-overlay-title="<span foreground='#ebcb8b'>Power</span> · Toggle Eco Mode" { spawn "sudo" "toggle-eco"; }
        Mod+Shift+R hotkey-overlay-title="<span foreground='#88c0d0'>UI</span> · Reload Session" { spawn "~/.config/niri/scripts/reload-session.sh"; }

        XF86AudioMicMute     allow-when-locked=true hotkey-overlay-title=null { spawn-sh "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"; }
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

        Print       hotkey-overlay-title="<span foreground='#a3be8c'>Shot</span> · Area to Clipboard" { spawn-sh "grim -g \"$(slurp)\" - | wl-copy && notify-send \"Screenshot\" \"Area copied to clipboard\""; }
        Shift+Print hotkey-overlay-title="<span foreground='#a3be8c'>Shot</span> · Area to Swappy" { spawn-sh "grim -g \"$(slurp)\" - | swappy -f -"; }
        Mod+Print   hotkey-overlay-title="<span foreground='#a3be8c'>Shot</span> · Fullscreen Save + Copy" { spawn-sh "grim - | wl-copy && grim ~/Pictures/Screen_$(date +'%Y-%m-%d_%H-%M-%S').png && notify-send \"Screenshot\" \"Saved to ~/Pictures\""; }

        Mod+Escape allow-inhibiting=false { toggle-keyboard-shortcuts-inhibit; }
        Mod+Shift+P { power-off-monitors; }
    }

    include "${u.homeDirectory}/.config/themes/current/niri.kdl"
  '';
in
{
  home.packages = [
    ironbar
    wallTransition
    openZen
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
    package = swayosd;
    topMargin = 0.85;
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
    "ironbar/speaker-status.sh" = {
      source = ./dotfiles/ironbar/speaker-status.sh;
      executable = true;
    };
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
