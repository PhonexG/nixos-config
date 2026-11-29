{ lib, settings, ... }:

let
  u = settings.user;
  f = settings.fonts;
  t = settings.terminal;
  app = settings.appearance;

  # Форматує числа без зайвих нулів Nix toString (12.500000 -> 12.5, 10.000000 -> 10)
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
in
{
  home.activation.ensureKittyRuntimeConfs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/.cache"
    [ -f "$HOME/.cache/kitty-blur.conf" ] || printf '# Managed at runtime by blur-adjust.sh\n' > "$HOME/.cache/kitty-blur.conf"
    ${
      if settings.power.eco.disableKittyBlur then
        ''[ -f "$HOME/.cache/kitty-eco.conf" ] || printf '# Managed at runtime by toggle-eco\n' > "$HOME/.cache/kitty-eco.conf"''
      else
        ''printf '# Managed at runtime by toggle-eco (disabled in settings.nix)\n' > "$HOME/.cache/kitty-eco.conf"''
    }
  '';

  home.file = {
    ".local/bin/backup-system.sh" = {
      source = ../scripts/backup-system.sh;
      executable = true;
    };
    ".local/bin/blur-adjust.sh" = {
      source = ../scripts/blur-adjust.sh;
      executable = true;
    };
  };

  xdg.configFile = {
    # --------------------------------------------------------------------------
    # Kitty (усі параметри шрифту/розміру/blur керуються через settings.nix)
    # --------------------------------------------------------------------------
    "kitty/kitty.conf".text = ''
      # Active theme colors
      include ~/.config/themes/current/kitty.conf

      # --- Font Configuration (from /etc/nixos/settings.nix) ---
      font_family      ${f.terminal}
      bold_font        auto
      italic_font      auto
      bold_italic_font auto
      font_size        ${fmtNum f.sizes.terminal}
      modify_font      underline_position +3px
      modify_font      underline_thickness 1px
      modify_font      cell_height +2px

      # --- Window Layout & Energy-Friendly Rendering ---
      hide_window_decorations yes
      window_padding_width ${toString t.padding}
      confirm_os_window_close 0
      scrollback_lines ${toString t.scrollbackLines}
      copy_on_select clipboard
      repaint_delay 10
      input_delay 3
      sync_to_monitor yes

      # --- Transparency & Blur ---
      dynamic_background_opacity yes
      background_opacity ${fmtNum t.backgroundOpacity}
      background_blur ${toString t.backgroundBlur}

      # --- Cursor (stops blinking when idle -> saves GPU wakeups) ---
      cursor_shape ${t.cursorShape}
      cursor_blink_interval ${fmtNum t.cursorBlinkInterval}
      cursor_stop_blinking_after ${fmtNum t.cursorStopBlinkingAfter}

      # --- Remote Control & IPC ---
      allow_remote_control yes
      listen_on unix:/tmp/kitty-{kitty_pid}

      # --- Runtime overrides (blur-adjust.sh always takes priority over Eco Mode) ---
      include ~/.cache/kitty-eco.conf
      include ~/.cache/kitty-blur.conf
    '';
    "kitty/launch-actions.conf".source = ./dotfiles/kitty/launch-actions.conf;
    "kitty/open-actions.conf".source = ./dotfiles/kitty/open-actions.conf;

    # --------------------------------------------------------------------------
    # Fuzzel (шрифт, розмір та тема іконок з settings.nix)
    # --------------------------------------------------------------------------
    "fuzzel/fuzzel.ini".text = ''
      [main]
      include=~/.config/themes/current/fuzzel.ini
      font=${f.mono}:weight=medium:size=${fmtNum f.sizes.launcher}
      terminal=${u.terminal} -e
      prompt="   "
      icon-theme=${app.iconTheme}
      icons-enabled=yes
      fields=filename,name,generic,keywords
      match-mode=fuzzy
      lines=12
      width=40
      tabs=4
      horizontal-pad=20
      vertical-pad=12
      inner-pad=8
      line-height=22
      image-size-ratio=0.3
      layer=overlay
      anchor=center
      exit-on-keyboard-focus-loss=yes

      [dmenu]
      exit-immediately-if-empty=yes
    '';

    # --------------------------------------------------------------------------
    # Hyprlock, Swappy, Micro, Thunar, Rclone
    # --------------------------------------------------------------------------
    "hypr/hyprlock.conf".source = ./dotfiles/hypr/hyprlock.conf;
    "swappy/config".source = ./dotfiles/swappy/config;
    "micro/bindings.json".source = ./dotfiles/micro/bindings.json;
    "gtk-3.0/bookmarks".source = ./dotfiles/gtk-3.0/bookmarks;
    "Thunar/uca.xml".source = ./dotfiles/Thunar/uca.xml;

    "rclone/bisync-filters.txt".source = ./dotfiles/rclone/bisync-filters.txt;
    "rclone/rclone-autofix.sh" = {
      source = ./dotfiles/rclone/rclone-autofix.sh;
      executable = true;
    };

    # Маскувати дублюючі треї (керуються через popup у Ironbar)
    "autostart/nm-applet.desktop".text = "[Desktop Entry]\nHidden=true\n";
    "autostart/blueman.desktop".text = "[Desktop Entry]\nHidden=true\n";
  };

  xdg.dataFile."applications/micro.desktop".source = ./dotfiles/applications/micro.desktop;
}
