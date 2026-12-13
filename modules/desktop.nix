{ pkgs, settings, ... }:

let
  app = settings.appearance;
  sddm = import ./sddm-package.nix { inherit pkgs; };
  catppuccinSddm = pkgs.catppuccin-sddm.override {
    flavor = app.sddm.flavor;
    accent = app.sddm.accent;
  };
  bibataCursors = pkgs.runCommand "bibata-cursors-minimal" { } ''
    mkdir -p "$out/share/icons"
    cp -r "${pkgs.bibata-cursors}/share/icons/Bibata-Modern-Ice" "$out/share/icons/"
    cp -r "${pkgs.bibata-cursors}/share/icons/Bibata-Modern-Classic" "$out/share/icons/"
  '';
in
{
  programs.niri = {
    enable = true;
    useNautilus = false;
  };
  services.speechd.enable = false;

  # Дисплей-менеджер для Wayland-сесії Niri
  services.displayManager = {
    defaultSession = "niri";
    sddm = {
      enable = true;
      package = sddm;
      wayland.enable = true;
      theme = app.sddm.theme;
      settings = {
        General = {
          InputMethod = "";
          GreeterEnvironment = "XCURSOR_THEME=${app.cursor.sddmName},XCURSOR_SIZE=${toString app.cursor.size},XCURSOR_PATH=/run/current-system/sw/share/icons";
        };
        Users = {
          RememberLastUser = true;
          RememberLastSession = true;
          MinimumUid = 1000;
          MaximumUid = 60000;
        };
        Theme = {
          CursorTheme = app.cursor.sddmName;
          CursorSize = app.cursor.size;
        };
      };
    };
  };

  qt = {
    enable = true;
    platformTheme = "gnome";
    style = "adwaita-dark";
  };

  programs.dconf.enable = true;
  services.gnome.gnome-keyring.enable = true;

  # XDG portals для Niri та GTK-програм
  xdg.portal = {
    enable = true;
    extraPortals = [
      pkgs.xdg-desktop-portal-gnome
      pkgs.xdg-desktop-portal-gtk
    ];
    config = {
      common.default = [ "gtk" ];
      niri = {
        default = [
          "gnome"
          "gtk"
        ];
        "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
        "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
        "org.freedesktop.impl.portal.OpenURI" = [ "gtk" ];
        "org.freedesktop.impl.portal.AppChooser" = [ "gtk" ];
        "org.freedesktop.impl.portal.ScreenCast" = [ "gnome" ];
        "org.freedesktop.impl.portal.Screenshot" = [ "gnome" ];
        "org.freedesktop.impl.portal.Inhibit" = [ "gnome" ];
      };
    };
    xdgOpenUsePortal = true;
  };

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    QT_QPA_PLATFORM = "wayland;xcb";
    XCURSOR_THEME = app.cursor.name;
    XCURSOR_SIZE = toString app.cursor.size;
    _JAVA_AWT_WM_NONREPARENTING = "1";
  };

  # Компоненти графічної сесії та базові утиліти робочого столу
  environment.systemPackages =
    (with pkgs; [
      xwayland-satellite
      fuzzel
      swaynotificationcenter
      kitty
      wl-clipboard
      cliphist
      xdg-user-dirs
      mpvpaper
      grim
      slurp
      swappy
      loupe
      brightnessctl
      playerctl
      libnotify
      pavucontrol
      networkmanagerapplet
      imagemagick
      hyprlock
      swayidle
      polkit_gnome
      papirus-icon-theme
      adwaita-icon-theme
      gnome-themes-extra
    ])
    ++ [
      catppuccinSddm
      bibataCursors
    ];

  security.pam.services = {
    hyprlock = { };
    sddm.enableGnomeKeyring = true;
  };
}
