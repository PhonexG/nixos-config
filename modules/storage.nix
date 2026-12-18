{ pkgs, ... }:

{
  services.udisks2 = {
    enable = true;
    mountOnMedia = true;
  };

  services.gvfs.enable = true;
  services.tumbler.enable = true;

  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (subject.isInGroup("wheel") && (
        action.id == "org.freedesktop.udisks2.filesystem-mount" ||
        action.id == "org.freedesktop.udisks2.filesystem-mount-system" ||
        action.id == "org.freedesktop.udisks2.filesystem-unmount-others"
      )) {
        return polkit.Result.YES;
      }
    });
  '';

  boot.supportedFilesystems = [
    "ntfs"
    "exfat"
    "btrfs"
  ];

  boot.kernel.sysctl = {
    "vm.dirty_background_bytes" = 16 * 1024 * 1024; # 16 MB
    "vm.dirty_bytes" = 48 * 1024 * 1024; # 48 MB
  };

  # Standard Thunar without source patches.
  programs.thunar = {
    enable = true;
    plugins = with pkgs; [
      thunar-archive-plugin
      thunar-volman
    ];
  };

  environment.systemPackages = with pkgs; [
    # GUI archive manager
    file-roller

    # Archive formats
    _7zz
    unrar
    unzip
    zip

    # Thumbnails for videos, WebP, SVG, HEIF/AVIF, and PDF in Thunar (tumbler)
    ffmpegthumbnailer
    webp-pixbuf-loader
    librsvg
    libheif
    poppler

    # Storage devices and filesystems
    xfce4-exo
    ntfs3g
    exfatprogs
    dosfstools
    usbutils
    pciutils
  ];
}
