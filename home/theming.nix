{
  config,
  lib,
  settings,
  ...
}:

let
  homeDir = config.home.homeDirectory;
  app = settings.appearance;
  ui = app.ui;
  f = settings.fonts;
  barSz = f.sizes.bar;
  barSm = lib.max 8 (barSz - 1);
  barTitle = barSz + 1;
  barIcon = ui.barIconSize;
  notifSz = f.sizes.notifications;
  notifSm = lib.max 8 (notifSz - 1);
  notifTitle = notifSz + 1;
in
{
  xdg.enable = true;

  home.file = {
    ".local/bin/theme-switcher.sh" = {
      source = ../scripts/theme-switcher.sh;
      executable = true;
    };
    ".icons/default/index.theme".text = ''
      [Icon Theme]
      Name=Default
      Comment=Default Cursor Theme
      Inherits=${app.cursor.name}
    '';
  };

  xdg.configFile = {
    "themes/current".source = config.lib.file.mkOutOfStoreSymlink "/etc/nixos/home/themes/${app.theme}";

    # Ironbar: конфіг теми + CSS-обгортка з розміром шрифту із settings.nix
    "ironbar/config.toml".source =
      config.lib.file.mkOutOfStoreSymlink "${homeDir}/.config/themes/current/ironbar.toml";
    "ironbar/style.css".text = ''
      @import url("file://${homeDir}/.config/themes/current/ironbar.css");

      /* Facade overrides from /etc/nixos/settings.nix */
      * {
          font-family: "${f.mono}", monospace;
          font-size: ${toString barSz}px;
      }

      #bar {
          min-width: ${toString ui.barWidth}px;
      }

      #bar .bar-icon > button > label,
      #bar .bar-icon > button > box > label,
      #bar .bar-icon > revealer > button > label,
      #bar .bar-icon > revealer > button > box > label,
      #bar .item-speaker > label,
      #bar .item-speaker > box > label {
          font-family: "Symbols Nerd Font Mono", "${f.mono}", monospace;
          font-size: ${toString barIcon}px;
      }

      #bar popover .popup,
      .popup,
      #bar popover .popup-volume,
      .popup-volume,
      #bar popover .popup-wifi,
      .popup-wifi,
      #bar popover .popup-bluetooth,
      .popup-bluetooth {
          border-radius: ${toString ui.radius}px;
          border-width: ${toString ui.borderWidth}px;
          padding: ${toString ui.popupPadding}px;
      }

      #bar popover .popup label,
      .popup label {
          font-family: "${f.mono}", monospace;
          font-size: ${toString barSz}px;
      }

      #bar popover .popup .stats,
      .popup .stats {
          font-family: "JetBrainsMono Nerd Font Mono", "${f.mono}", monospace;
          font-size: ${toString barSm}px;
      }

      #bar #clock-btn label,
      #bar popover .popup .status-message,
      .popup .status-message,
      #bar popover .popup .popup-toggle-btn,
      .popup .popup-toggle-btn,
      #bar popover .popup .popup-toggle-btn label,
      .popup .popup-toggle-btn label,
      #bar popover .popup .popup-footer-btn,
      .popup .popup-footer-btn,
      #bar popover .popup .popup-footer-btn label,
      .popup .popup-footer-btn label,
      #bar popover .popup-volume dropdown > button,
      .popup-volume dropdown > button,
      #bar popover .popup-volume dropdown > button label,
      .popup-volume dropdown > button label,
      #bar popover .popup-volume scale value,
      .popup-volume scale value,
      #bar popover .popup-volume .app-box > label,
      .popup-volume .app-box > label {
          font-size: ${toString barSm}px;
      }

      #bar popover .popup .popup-list-item label,
      .popup .popup-list-item label {
          font-size: ${toString barSz}px;
      }

      #bar popover .popup .popup-header .popup-title,
      #bar popover .popup .popup-title,
      .popup .popup-header .popup-title,
      .popup .popup-title {
          font-size: ${toString barTitle}px;
      }
    '';

    # SwayNC: конфіг теми + CSS-обгортка з розміром шрифту із settings.nix
    "swaync/config.json".source =
      config.lib.file.mkOutOfStoreSymlink "${homeDir}/.config/themes/current/swaync.json";
    "swaync/style.css".text = ''
      @import url("file://${homeDir}/.config/themes/current/swaync.css");

      /* Facade overrides from /etc/nixos/settings.nix */
      * {
          font-family: "${f.mono}", "Symbols Nerd Font Mono", "Symbols Nerd Font", "${f.emoji}", sans-serif;
          font-size: ${toString notifSz}px;
      }

      .summary,
      .body {
          font-size: ${toString notifSz}px;
      }

      .time {
          font-size: ${toString notifSm}px;
      }

      .widget-title > label {
          font-size: ${toString notifTitle}px;
      }
    '';

    # GTK 3 & GTK 4
    "gtk-3.0/gtk.css".text = ''
      @import url("file://${homeDir}/.config/themes/current/gtk.css");
    '';
    "gtk-4.0/gtk.css".text = ''
      @import url("file://${homeDir}/.config/themes/current/gtk.css");
    '';
    "gtk-3.0/settings.ini".text = ''
      [Settings]
      gtk-theme-name=${app.gtkTheme}
      gtk-icon-theme-name=${app.iconTheme}
      gtk-application-prefer-dark-theme=1
      gtk-cursor-theme-name=${app.cursor.name}
      gtk-cursor-theme-size=${toString app.cursor.size}
      gtk-font-name=${f.gtk}
    '';
    "gtk-4.0/settings.ini".text = ''
      [Settings]
      gtk-theme-name=${app.gtkTheme}
      gtk-icon-theme-name=${app.iconTheme}
      gtk-application-prefer-dark-theme=1
      gtk-cursor-theme-name=${app.cursor.name}
      gtk-cursor-theme-size=${toString app.cursor.size}
      gtk-font-name=${f.gtk}
    '';

    # XFCE / Thunar xsettings
    "xfce4/xfconf/xfce-perchannel-xml/xsettings.xml".text = ''
      <?xml version="1.1" encoding="UTF-8"?>

      <channel name="xsettings" version="1.0">
        <property name="Net" type="empty">
          <property name="IconThemeName" type="string" value="${app.iconTheme}"/>
          <property name="ThemeName" type="string" value="${app.gtkTheme}"/>
        </property>
        <property name="Gtk" type="empty">
          <property name="CursorThemeName" type="string" value="${app.cursor.name}"/>
          <property name="CursorThemeSize" type="int" value="${toString app.cursor.size}"/>
          <property name="FontName" type="string" value="${f.gtk}"/>
        </property>
      </channel>
    '';

    # Fish та Starship
    "fish/config.fish".source = ./dotfiles/fish/config.fish;
    "starship.toml".source =
      config.lib.file.mkOutOfStoreSymlink "${homeDir}/.config/themes/current/starship.toml";
  };

  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    gtk-theme = app.gtkTheme;
    icon-theme = app.iconTheme;
    cursor-theme = app.cursor.name;
    cursor-size = app.cursor.size;
    font-name = f.gtk;
  };
}
