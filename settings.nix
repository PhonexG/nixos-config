# ==============================================================================
#  ЦЕНТРАЛЬНИЙ ФАСАД КОНФІГУРАЦІЇ NIXOS (/etc/nixos/settings.nix)
#  Змінюй шрифти, розміри, пакети, тему, автозапуск, батарею та Eco Mode тут.
#  Після змін виконай у терміналі: rebuild
# ==============================================================================
{
  # ----------------------------------------------------------------------------
  # 1. Система та локалізація
  # ----------------------------------------------------------------------------
  system = {
    hostName = "nixos";
    stateVersion = "25.11";
    timeZone = "Europe/Kyiv";
    defaultLocale = "en_US.UTF-8";
    extraLocale = "uk_UA.UTF-8";
  };

  # ----------------------------------------------------------------------------
  # 2. Користувач та базові програми
  # ----------------------------------------------------------------------------
  user = {
    name = "oni";
    description = "oni";
    homeDirectory = "/home/oni";
    editor = "micro";
    terminal = "kitty";
    browser = "zen-beta";
  };

  # ----------------------------------------------------------------------------
  # 3. Клавіатура
  # ----------------------------------------------------------------------------
  keyboard = {
    layout = "us,ua";
    variant = "";
    options = "grp:alt_shift_toggle,compose:ralt";
    repeatDelay = 250;
    repeatRate = 50;
  };

  # ----------------------------------------------------------------------------
  # 4. Зовнішній вигляд (тема, курсор, іконки, SDDM)
  # ----------------------------------------------------------------------------
  appearance = {
    theme = "rail-dark"; # Папка у /etc/nixos/home/themes/
    gtkTheme = "Adwaita-dark";
    iconTheme = "Papirus-Dark";

    cursor = {
      name = "Bibata-Modern-Ice";
      sddmName = "Bibata-Modern-Classic";
      size = 24;
    };

    sddm = {
      flavor = "mocha";
      accent = "mauve";
      theme = "catppuccin-mocha-mauve";
    };

    ui = {
      barWidth = 34; # Ширина лівої панелі Ironbar (px)
      barIconSize = 13; # Розмір іконок на панелі Ironbar (px)
      osdIconSize = 13; # Розмір іконок у компактному SwayOSD (px)
      radius = 8; # Єдиний радіус вікон/попапів/OSD/карток (px)
      radiusSmall = 6; # Внутрішні кнопки/рядки/поля (px)
      borderWidth = 1; # Єдина товщина рамок (px)
      popupPadding = 10; # Внутрішній відступ попапів/карток (px)
    };
  };

  # ----------------------------------------------------------------------------
  # 5. Шрифти та розміри (автоматично застосовуються в Kitty, Fuzzel, Ironbar,
  #    SwayNC, SwayOSD, GTK та fontconfig)
  # ----------------------------------------------------------------------------
  fonts = {
    mono = "JetBrainsMono Nerd Font";
    sans = "Noto Sans";
    serif = "Noto Serif";
    emoji = "Noto Color Emoji";
    terminal = "FantasqueSansM Nerd Font Mono";
    gtk = "Noto Sans 10";

    sizes = {
      terminal = 12.5; # Kitty (pt)
      launcher = 11.5; # Fuzzel (pt)
      bar = 11; # Ironbar (px)
      notifications = 12; # SwayNC (px)
      osd = 11; # SwayOSD (px)
    };

    packages =
      pkgs: with pkgs; [
        nerd-fonts.jetbrains-mono
        nerd-fonts.fantasque-sans-mono
        nerd-fonts.symbols-only
        noto-fonts
        corefonts
        vista-fonts
      ];
  };

  # ----------------------------------------------------------------------------
  # 6. Термінал (Kitty)
  # ----------------------------------------------------------------------------
  terminal = {
    padding = 1;
    scrollbackLines = 10000;
    cursorShape = "beam";
    cursorBlinkInterval = 0.5;
    # Зупиняє блимання курсора після 10с бездіяльності (0 зайвих пробуджень GPU)
    cursorStopBlinkingAfter = 10;
    backgroundOpacity = 0.91;
    backgroundBlur = 32;
  };

  # ----------------------------------------------------------------------------
  # 7. Робочий стіл (Niri)
  # ----------------------------------------------------------------------------
  desktop = {
    gaps = 8;
    preloadBrowser = true; # Прогріває бібліотеки й профіль браузера в ОЗП на старті (швидкий запуск без зайвого workspace)
    vrr = "off"; # "off" | "on-demand" | "on" (eDP-1 підтримує 40-60 Hz)

    touchpad = {
      tap = true;
      dwt = true;
      naturalScroll = true;
    };

    mouse = {
      accelProfile = "flat";
      accelSpeed = 0.0;
      scrollFactor = 1.25;
    };
  };

  # ----------------------------------------------------------------------------
  # 8. Швидкість запуску, вимкнення та загальна швидкодія
  # ----------------------------------------------------------------------------
  performance = {
    bootTimeoutSeconds = 2; # Меню systemd-boot (було 5с)
    configurationLimit = 5;
    silentBoot = true; # Тихий запуск без зайвого тексту в консоль
    systemdInitrd = true; # Паралельний systemd stage-1 (швидший старт)
    tmpOnTmpfs = true; # /tmp в ОЗП (32 ГБ RAM) — швидше і менше зносу SSD
    tmpfsSize = "25%";
    dbusBroker = true; # Швидший та легший D-Bus замість dbus-daemon
    serviceStartTimeout = "15s"; # Було 90s
    serviceStopTimeout = "8s"; # Швидке вимкнення/перезавантаження (було 90s)
    userServiceStopTimeout = "5s"; # Швидкий вихід із сесії (було 90s)

    zram = {
      enable = true;
      memoryPercent = 25;
      swappiness = 60; # Оптимально для zram із vm.page-cluster = 0
    };
  };

  # ----------------------------------------------------------------------------
  # 9. Батарея, простої та плавний Eco Mode
  # ----------------------------------------------------------------------------
  power = {
    idle = {
      displayOffSeconds = 600; # 10 хв до вимкнення екрана
      suspendSeconds = 1200; # 20 хв до сну
      caffeineDisplayOffSeconds = 2700; # 45 хв у режимі Caffeine
      dockedDisplayOffSeconds = 2700; # 45 хв до вимкнення екрана з підключеним монітором
      dockedSuspendSeconds = 5400; # 90 хв до сну з підключеним монітором
    };

    # Базовий профіль TLP (працює завжди, навіть без Eco Mode)
    battery = {
      governorOnAc = "powersave";
      governorOnBat = "powersave";
      eppOnAc = "balance_performance";
      eppOnBat = "balance_power";
      cpuBoostOnAc = true;
      cpuBoostOnBat = true;
      abmOnAc = 0; # AMD Adaptive Backlight Management (0..4)
      abmOnBat = 2; # Помітна економія підсвітки без помітної втрати якості
      wifiPowerSaveOnBat = false; # Безпечно для MediaTek MT7922 (можна true для тесту)
      runtimePmOnAc = "auto";
      runtimePmOnBat = "auto";
    };

    # Eco Mode (Mod+Ctrl+M або `sudo toggle-eco`):
    # Плавний 60 Hz UI + енергоефективний CPU-профіль без прихованих побічних дій
    eco = {
      brightness = 0; # 0 = не чіпати яскравість (1..100 = знизити до % і відновити при виході)
      cpuEpp = "power"; # Максимально ощадливий EPP
      cpuBoost = false; # Вимикає високовольтні стрибки до 4.6 GHz (лишає плавні ~2.8-2.9 GHz)
      cpuMaxFreqMhz = 2800; # Стеля частоти CPU в Eco Mode (МГц)
      gpuPerfLevel = "auto"; # ВАЖЛИВО: "auto" (НЕ "low") — жодних лагів 60fps + глибокий сон GPU між кадрами
      abmLevel = -1; # -1 = не змінювати ABM екрана (0..4 = примусовий рівень ABM в Eco Mode)
      disableBluetoothIfUnused = false; # true = вимикати BT якщо немає підключених пристроїв
      disableKittyBlur = false; # true = вимикати GPU-blur у Kitty в Eco Mode
      pauseRclone = false; # true = призупиняти фоновий rclone bisync у Eco Mode
    };
  };

  # ----------------------------------------------------------------------------
  # 10. Модулі та фонові сервіси
  # ----------------------------------------------------------------------------
  features = {
    docker = {
      enable = true;
      enableOnBoot = false; # Запускається лише за запитом (socket activation)
    };

    bluetooth = {
      enable = true;
      powerOnBoot = false; # Економить батарею на старті (вмикається в 1 клік у панелі)
    };

    wwan = {
      enable = false; # Вимикає ModemManager і тримає невикористаний 5G модем у сні
    };

    noiseSuppression = {
      enable = true; # RNNoise шумоподавлення для вбудованого мікрофона
      vadThreshold = 50.0;
    };

    rcloneSync = {
      enable = true;
      remote = "gdrive:";
      localDir = "%h/GDriveOffline";
      interval = "20m"; # Було 10m — менше пробуджень батареї
      onBootDelay = "3m";
      skipBelowBatteryPercent = 20; # Не запускати авто-синк при заряді <= 20% від батареї
    };

    gaming = {
      enable = true;
    };
  };

  # ----------------------------------------------------------------------------
  # 11. Пакети — додавай або видаляй програми прямо тут!
  # ----------------------------------------------------------------------------
  packages = {
    includeZenBrowser = true;

    # Графічні програми та мультимедіа
    apps =
      pkgs: with pkgs; [
        telegram-desktop
        vesktop
        obsidian
        (mpv.override {
          youtubeSupport = false;
          scripts = [
            mpvScripts.uosc
            mpvScripts.thumbfast
            mpvScripts.mpris
          ];
        })
      ];

    # Утиліти командного рядка
    cli =
      pkgs: with pkgs; [
        micro
        nix-output-monitor
        btop
        fastfetch
        eza
        bat
        fd
        ripgrep
        jq
        atuin
        nix-your-shell
        ouch
        libsecret
      ];

    # Інструменти розробки
    dev =
      pkgs: with pkgs; [
        python3
        gcc
        gnumake
        pkg-config
        ruff
        docker-compose
        lazydocker
      ];

    # Швидкий слот для будь-яких додаткових пакетів
    extra = pkgs: [ ];
  };
}
