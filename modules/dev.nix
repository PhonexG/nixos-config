{
  lib,
  pkgs,
  settings,
  ...
}:

let
  dockerCfg = settings.features.docker;
in
{
  # Контейнери (Docker вмикається/вимикається у /etc/nixos/settings.nix)
  virtualisation = {
    containers.enable = dockerCfg.enable;
    docker = lib.mkIf dockerCfg.enable {
      enable = true;
      enableOnBoot = dockerCfg.enableOnBoot;
      package = pkgs.docker_29;
      autoPrune = {
        enable = true;
        dates = "weekly";
      };
    };
  };

  users.users.${settings.user.name}.extraGroups = lib.optional dockerCfg.enable "docker";

  # Підтримка сторонніх динамічних бінарників та AppImage
  services.envfs.enable = false;
  programs.appimage = {
    enable = true;
    binfmt = true;
  };
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      # GIO / GLib
      glib

      # Audio
      alsa-lib

      # Graphics, Wayland, and Vulkan
      vulkan-loader
      libxkbcommon
      wayland
      mesa
      libGL
      libglvnd

      # X11 fallback
      libx11
      libxcomposite
      libxcursor
      libxdamage
      libxext
      libxfixes
      libxi
      libxrandr
      libxcb

      # Electron / Chromium GUI libraries
      nspr
      nss
      atk
      at-spi2-atk
      at-spi2-core
      cups
      dbus
      cairo
      gtk3
      pango
      libgbm
      libdrm
      expat

      # Base system libraries
      fontconfig
      freetype
      stdenv.cc.cc
      zlib
      openssl
    ];
  };

  # Інструменти розробки керуються у /etc/nixos/settings.nix
  environment.systemPackages = settings.packages.dev pkgs;
}
