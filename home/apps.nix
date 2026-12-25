{ lib, settings, ... }:

let
  u = settings.user;
  f = settings.fonts;
  t = settings.terminal;
  app = settings.appearance;
in
{
  home.activation.ensureKittyRuntimeConfs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/.cache" "$HOME/Pictures/Screenshots"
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
      font_size        ${builtins.toJSON f.sizes.terminal}
      modify_font      underline_position +3px
      modify_font      underline_thickness 1px
      symbol_map U+e000-U+e00a,U+ea60-U+ebeb,U+e0a0-U+e0c8,U+e0ca,U+e0cc-U+e0d7,U+e200-U+e2a9,U+e300-U+e3e3,U+e5fa-U+e6b7,U+e700-U+e8ef,U+ed00-U+efc1,U+f000-U+f2ff,U+f000-U+f2e0,U+f300-U+f381,U+f400-U+f533,U+f0001-U+f1af0 Symbols Nerd Font Mono

      # --- Window Layout & Energy-Friendly Rendering ---
      hide_window_decorations yes
      window_padding_width ${toString t.padding}
      placement_strategy center
      confirm_os_window_close 0
      scrollback_lines ${toString t.scrollbackLines}
      copy_on_select clipboard
      repaint_delay 10
      input_delay 3
      sync_to_monitor yes

      # --- Transparency & Blur ---
      dynamic_background_opacity yes
      background_opacity ${builtins.toJSON t.backgroundOpacity}
      background_blur ${toString t.backgroundBlur}

      # --- Cursor (stops blinking when idle -> saves GPU wakeups) ---
      cursor_shape ${t.cursorShape}
      cursor_blink_interval ${builtins.toJSON t.cursorBlinkInterval}
      cursor_stop_blinking_after ${builtins.toJSON t.cursorStopBlinkingAfter}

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
      font=${f.mono}:weight=medium:size=${builtins.toJSON f.sizes.launcher}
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
    # Hyprlock, Micro, Thunar, Rclone
    # --------------------------------------------------------------------------
    "hypr/hyprlock.conf".source = ./dotfiles/hypr/hyprlock.conf;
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

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/plain" = "micro.desktop";
      "text/markdown" = "obsidian.desktop";
      "text/x-nix" = "micro.desktop";
      "text/x-shellscript" = "kitty-open.desktop";
      "application/x-shellscript" = "kitty-open.desktop";
      "text/x-sh" = "kitty-open.desktop";
      "application/x-sh" = "kitty-open.desktop";
      "text/x-python" = "micro.desktop";
      "text/x-c" = "micro.desktop";
      "text/x-c++" = "micro.desktop";
      "text/x-rust" = "micro.desktop";
      "text/x-yaml" = "micro.desktop";
      "text/x-toml" = "micro.desktop";
      "application/json" = "micro.desktop";
      "application/xml" = "micro.desktop";
      "text/css" = "micro.desktop";
      "text/x-sql" = "micro.desktop";
      "text/x-diff" = "micro.desktop";
      "text/x-makefile" = "micro.desktop";
      "text/x-cmake" = "micro.desktop";
      "text/csv" = "micro.desktop";
      "application/javascript" = "micro.desktop";
      "text/javascript" = "micro.desktop";
      "text/x-ini" = "micro.desktop";
      "text/x-log" = "micro.desktop";

      "text/html" = "zen-beta.desktop";
      "x-scheme-handler/http" = "zen-beta.desktop";
      "x-scheme-handler/https" = "zen-beta.desktop";
      "x-scheme-handler/about" = "zen-beta.desktop";
      "x-scheme-handler/unknown" = "zen-beta.desktop";
      "x-scheme-handler/mailto" = "zen-beta.desktop";
      "x-scheme-handler/chrome" = "zen-beta.desktop";
      "application/x-extension-htm" = "zen-beta.desktop";
      "application/x-extension-html" = "zen-beta.desktop";
      "application/x-extension-shtml" = "zen-beta.desktop";
      "application/xhtml+xml" = "zen-beta.desktop";
      "application/x-extension-xhtml" = "zen-beta.desktop";
      "application/x-extension-xht" = "zen-beta.desktop";
      "application/pdf" = "zen-beta.desktop";

      "x-scheme-handler/tg" = "org.telegram.desktop.desktop";
      "x-scheme-handler/tonsite" = "org.telegram.desktop.desktop";
      "x-scheme-handler/antigravity" = "antigravity.desktop";
      "x-scheme-handler/discord" = "vesktop.desktop";

      "inode/directory" = "thunar.desktop";
      "application/x-trash" = "thunar.desktop";

      "application/vnd.openxmlformats-officedocument.wordprocessingml.document" = "wordcraft.desktop";
      "application/vnd.openxmlformats-officedocument.presentationml.presentation" = "ai.storyteller.deckcraft.desktop";
      "application/vnd.openxmlformats-officedocument.presentationml.template" = "ai.storyteller.deckcraft.desktop";
      "application/vnd.openxmlformats-officedocument.presentationml.slideshow" = "ai.storyteller.deckcraft.desktop";
      "application/x-deckcraft" = "ai.storyteller.deckcraft.desktop";

      # Зображення (GNOME Loupe / GTK4 GPU: векторний зум для SVG/SVGZ + PNG, JPEG, WebP, GIF, HEIF/HEIC, AVIF, JXL, JP2, QOI, DDS, EXR, ICO, TIFF, BMP, TGA тощо)
      "image/png" = "org.gnome.Loupe.desktop";
      "image/jpeg" = "org.gnome.Loupe.desktop";
      "image/jpg" = "org.gnome.Loupe.desktop";
      "image/pjpeg" = "org.gnome.Loupe.desktop";
      "image/webp" = "org.gnome.Loupe.desktop";
      "image/gif" = "org.gnome.Loupe.desktop";
      "image/apng" = "org.gnome.Loupe.desktop";
      "image/bmp" = "org.gnome.Loupe.desktop";
      "image/x-bmp" = "org.gnome.Loupe.desktop";
      "image/avif" = "org.gnome.Loupe.desktop";
      "image/heif" = "org.gnome.Loupe.desktop";
      "image/heic" = "org.gnome.Loupe.desktop";
      "image/jxl" = "org.gnome.Loupe.desktop";
      "image/jp2" = "org.gnome.Loupe.desktop";
      "image/qoi" = "org.gnome.Loupe.desktop";
      "image/x-qoi" = "org.gnome.Loupe.desktop";
      "image/x-dds" = "org.gnome.Loupe.desktop";
      "image/x-exr" = "org.gnome.Loupe.desktop";
      "image/tiff" = "org.gnome.Loupe.desktop";
      "image/svg+xml" = "org.gnome.Loupe.desktop";
      "image/svg+xml-compressed" = "org.gnome.Loupe.desktop";
      "image/vnd.microsoft.icon" = "org.gnome.Loupe.desktop";
      "image/x-icon" = "org.gnome.Loupe.desktop";
      "image/x-ico" = "org.gnome.Loupe.desktop";
      "image/x-icns" = "org.gnome.Loupe.desktop";
      "image/x-win-bitmap" = "org.gnome.Loupe.desktop";
      "image/x-tga" = "org.gnome.Loupe.desktop";
      "image/x-targa" = "org.gnome.Loupe.desktop";
      "image/x-portable-anymap" = "org.gnome.Loupe.desktop";
      "image/x-portable-bitmap" = "org.gnome.Loupe.desktop";
      "image/x-portable-graymap" = "org.gnome.Loupe.desktop";
      "image/x-portable-pixmap" = "org.gnome.Loupe.desktop";
      "image/x-xbitmap" = "org.gnome.Loupe.desktop";
      "image/x-xpixmap" = "org.gnome.Loupe.desktop";

      # Відео (Celluloid / libmpv + FFmpeg: усі популярні та рідкісні контейнери й кодеки)
      "video/mp4" = "io.github.celluloid_player.Celluloid.desktop";
      "video/x-m4v" = "io.github.celluloid_player.Celluloid.desktop";
      "video/x-matroska" = "io.github.celluloid_player.Celluloid.desktop";
      "application/x-matroska" = "io.github.celluloid_player.Celluloid.desktop";
      "video/webm" = "io.github.celluloid_player.Celluloid.desktop";
      "video/quicktime" = "io.github.celluloid_player.Celluloid.desktop";
      "video/x-msvideo" = "io.github.celluloid_player.Celluloid.desktop";
      "video/msvideo" = "io.github.celluloid_player.Celluloid.desktop";
      "video/x-avi" = "io.github.celluloid_player.Celluloid.desktop";
      "video/mpeg" = "io.github.celluloid_player.Celluloid.desktop";
      "video/mp2t" = "io.github.celluloid_player.Celluloid.desktop";
      "video/ogg" = "io.github.celluloid_player.Celluloid.desktop";
      "video/x-ogm+ogg" = "io.github.celluloid_player.Celluloid.desktop";
      "video/x-theora+ogg" = "io.github.celluloid_player.Celluloid.desktop";
      "video/x-flv" = "io.github.celluloid_player.Celluloid.desktop";
      "video/flv" = "io.github.celluloid_player.Celluloid.desktop";
      "video/x-ms-wmv" = "io.github.celluloid_player.Celluloid.desktop";
      "video/x-ms-asf" = "io.github.celluloid_player.Celluloid.desktop";
      "video/3gpp" = "io.github.celluloid_player.Celluloid.desktop";
      "video/3gpp2" = "io.github.celluloid_player.Celluloid.desktop";
      "video/dv" = "io.github.celluloid_player.Celluloid.desktop";
      "video/divx" = "io.github.celluloid_player.Celluloid.desktop";
      "video/x-fli" = "io.github.celluloid_player.Celluloid.desktop";
      "video/x-flc" = "io.github.celluloid_player.Celluloid.desktop";
      "video/vnd.rn-realvideo" = "io.github.celluloid_player.Celluloid.desktop";
      "application/vnd.rn-realmedia" = "io.github.celluloid_player.Celluloid.desktop";

      # Аудіо (Celluloid)
      "audio/mpeg" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/mp3" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/mp4" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/m4a" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/x-m4a" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/flac" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/x-flac" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/ogg" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/x-vorbis+ogg" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/opus" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/wav" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/x-wav" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/aac" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/x-aac" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/webm" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/x-ms-wma" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/x-matroska" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/x-ape" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/x-wavpack" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/ac3" = "io.github.celluloid_player.Celluloid.desktop";
      "audio/vnd.dts" = "io.github.celluloid_player.Celluloid.desktop";
    };
    associations.added = {
      "text/plain" = [
        "micro.desktop"
        "dev.zed.Zed.desktop"
      ];
      "text/markdown" = [
        "obsidian.desktop"
        "dev.zed.Zed.desktop"
        "micro.desktop"
      ];
      "text/x-nix" = [
        "micro.desktop"
        "dev.zed.Zed.desktop"
      ];
      "text/x-python" = [
        "nvim.desktop"
        "micro.desktop"
        "dev.zed.Zed.desktop"
      ];
      "text/x-c" = [
        "micro.desktop"
        "dev.zed.Zed.desktop"
      ];
      "text/x-c++" = [
        "micro.desktop"
        "dev.zed.Zed.desktop"
      ];
      "text/x-rust" = [
        "micro.desktop"
        "dev.zed.Zed.desktop"
      ];
      "text/x-yaml" = [
        "micro.desktop"
        "dev.zed.Zed.desktop"
      ];
      "text/x-toml" = [
        "micro.desktop"
        "dev.zed.Zed.desktop"
      ];
      "application/json" = [
        "micro.desktop"
        "dev.zed.Zed.desktop"
      ];
    };
  };
}
