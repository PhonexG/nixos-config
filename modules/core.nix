{ lib, settings, ... }:

{
  # ----------------------------------------------------------------------------
  # Nix та автоматичне прибирання сховища
  # ----------------------------------------------------------------------------
  nix = {
    channel.enable = false;

    registry.nixpkgs.to = {
      type = "github";
      owner = "NixOS";
      repo = "nixpkgs";
      ref = "nixos-26.05";
    };

    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
    };

    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 7d";
    };
  };

  nixpkgs.config.allowUnfree = true;
  nixpkgs.flake = {
    setFlakeRegistry = false;
    setNixPath = false;
  };

  # ----------------------------------------------------------------------------
  # Мережа та модем
  # ----------------------------------------------------------------------------
  networking = {
    hostName = settings.system.hostName;
    networkmanager = {
      enable = true;
      wifi.powersave = false;
    };
    modemmanager.enable = lib.mkForce settings.features.wwan.enable;
  };

  # Надавати перевагу IPv4 над зламаним IPv6 у системному резолвері
  environment.etc."gai.conf".text = ''
    precedence ::ffff:0:0/96  100
  '';

  # Сумісність PKI/SSL для сторонніх бінарників та агентів
  security.pki.useCompatibleBundle = true;
  environment.sessionVariables = {
    SSL_CERT_FILE = "/etc/ssl/certs/ca-bundle.crt";
    SSL_CERT_DIR = "/etc/ssl/certs";
    NIX_SSL_CERT_FILE = "/etc/ssl/certs/ca-bundle.crt";
  };

  # ----------------------------------------------------------------------------
  # Локалізація та розкладка клавіатури
  # ----------------------------------------------------------------------------
  time.timeZone = settings.system.timeZone;

  i18n = {
    defaultLocale = settings.system.defaultLocale;
    extraLocaleSettings = {
      LC_ADDRESS = settings.system.extraLocale;
      LC_IDENTIFICATION = settings.system.extraLocale;
      LC_MEASUREMENT = settings.system.extraLocale;
      LC_MONETARY = settings.system.extraLocale;
      LC_NAME = settings.system.extraLocale;
      LC_NUMERIC = settings.system.extraLocale;
      LC_PAPER = settings.system.extraLocale;
      LC_TELEPHONE = settings.system.extraLocale;
      LC_TIME = settings.system.extraLocale;
    };
  };

  services.xserver.xkb = {
    layout = settings.keyboard.layout;
    variant = settings.keyboard.variant;
  };

  programs.git = {
    enable = true;
    config.safe.directory = "/etc/nixos";
  };
}
