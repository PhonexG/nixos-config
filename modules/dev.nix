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

  # Підтримка сторонніх динамічних бінарників
  services.envfs.enable = false;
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
      xorg.libX11
      xorg.libXcomposite
      xorg.libXcursor
      xorg.libXdamage
      xorg.libXext
      xorg.libXfixes
      xorg.libXi
      xorg.libXrandr
      xorg.libxcb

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
