{ lib, settings, ... }:

let
  perf = settings.performance;
in
{
  # ----------------------------------------------------------------------------
  # Завантажувач та швидкий запуск
  # ----------------------------------------------------------------------------
  boot = {
    loader = {
      timeout = perf.bootTimeoutSeconds;
      systemd-boot = {
        enable = true;
        configurationLimit = perf.configurationLimit;
      };
      efi.canTouchEfiVariables = true;
    };

    initrd = {
      systemd.enable = perf.systemdInitrd;
      verbose = !perf.silentBoot;
    };

    consoleLogLevel = if perf.silentBoot then 3 else 4;

    kernelParams = lib.optionals perf.silentBoot [
      "quiet"
      "udev.log_level=3"
    ];

    tmp = {
      useTmpfs = perf.tmpOnTmpfs;
      tmpfsSize = perf.tmpfsSize;
      cleanOnBoot = !perf.tmpOnTmpfs;
    };
  };

  # Менше зайвих записів метаданих на NVMe (швидше + глибший сон SSD)
  fileSystems."/".options = [ "noatime" ];

  # Не чекати Wi-Fi до 30с під час завантаження ноутбука
  systemd.services.NetworkManager-wait-online.enable = false;

  # ----------------------------------------------------------------------------
  # Швидке закриття та запуск systemd-сервісів (було 90s за замовчуванням)
  # ----------------------------------------------------------------------------
  systemd.settings.Manager = {
    DefaultTimeoutStartSec = perf.serviceStartTimeout;
    DefaultTimeoutStopSec = perf.serviceStopTimeout;
    DefaultDeviceTimeoutSec = perf.serviceStartTimeout;
  };

  systemd.user.extraConfig = ''
    DefaultTimeoutStartSec=${perf.serviceStartTimeout}
    DefaultTimeoutStopSec=${perf.userServiceStopTimeout}
  '';

  # ----------------------------------------------------------------------------
  # Швидший та легший D-Bus (dbus-broker)
  # ----------------------------------------------------------------------------
  services.dbus.implementation = lib.mkIf perf.dbusBroker "broker";

  # ----------------------------------------------------------------------------
  # Пам'ять (zram + оптимальний VM sysctl)
  # ----------------------------------------------------------------------------
  zramSwap = {
    enable = perf.zram.enable;
    algorithm = perf.zram.algorithm;
    memoryPercent = perf.zram.memoryPercent;
  };

  boot.kernel.sysctl = {
    "vm.swappiness" = perf.zram.swappiness;
    "vm.page-cluster" = 0; # Оптимально для zram (без зайвого read-ahead)
    "vm.vfs_cache_pressure" = 50; # Довше тримає кеш каталогів/inode в ОЗП
    "vm.watermark_boost_factor" = 0;
    "vm.watermark_scale_factor" = 125;
  };

  # ----------------------------------------------------------------------------
  # Обмеження журналів, coredump та пропуск генерації важкої HTML-документації
  # ----------------------------------------------------------------------------
  services.journald.extraConfig = ''
    SystemMaxUse=200M
  '';

  systemd.coredump.settings.Coredump = {
    Storage = "external";
    Compress = "yes";
    ProcessSizeMax = "512M";
    ExternalSizeMax = "512M";
    MaxUse = "1G";
    KeepFree = "5G";
  };

  documentation.nixos.enable = false;
  documentation.man.cache.enable = false;
}
