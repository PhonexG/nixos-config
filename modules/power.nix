{
  lib,
  pkgs,
  settings,
  ...
}:

let
  bat = settings.power.battery;
  toggleEco = pkgs.callPackage ../scripts/toggle-eco.nix { inherit settings; };
  usbHidWake = pkgs.writeShellScript "usb-hid-wake" ''
    dev_dir="$1/.."
    if [ -w "$dev_dir/power/control" ]; then
      echo on > "$dev_dir/power/control"
    fi
    cur="$dev_dir"
    while [ -d "$cur" ]; do
      sub="$(basename "$(readlink -f "$cur/subsystem" 2>/dev/null || true)")"
      [ "$sub" = "usb" ] || break
      if [ -w "$cur/power/wakeup" ]; then
        echo enabled > "$cur/power/wakeup"
      fi
      cur="$(dirname "$cur")"
    done
  '';

  wwanDevice = lib.concatStringsSep " " (
    lib.optional (!settings.features.wwan.enable) "wwan"
  );
in
{
  # Драйвер HP BIOS WMI для читання параметрів через sysfs
  boot.kernelModules = [ "hp-bioscfg" ];

  # Якщо 5G WWAN модем вимкнений у settings.nix, блокуємо драйвер mtk_t7xx,
  # інакше модем лишається в стані active і зриває s2idle-сон з таймаутом (-110).
  boot.blacklistedKernelModules = lib.optional (!settings.features.wwan.enable) "mtk_t7xx";
  boot.extraModprobeConfig = lib.mkIf (!settings.features.wwan.enable) ''
    install mtk_t7xx /bin/false
  '';

  # ----------------------------------------------------------------------------
  # TLP — базове глибоке енергозбереження без втрати плавності
  # ----------------------------------------------------------------------------
  services.tlp = {
    enable = true;

    settings = {
      # CPU (amd-pstate-epp)
      CPU_SCALING_GOVERNOR_ON_AC = bat.governorOnAc;
      CPU_SCALING_GOVERNOR_ON_BAT = bat.governorOnBat;

      CPU_ENERGY_PERF_POLICY_ON_AC = bat.eppOnAc;
      CPU_ENERGY_PERF_POLICY_ON_BAT = bat.eppOnBat;

      CPU_BOOST_ON_AC = if bat.cpuBoostOnAc then 1 else 0;
      CPU_BOOST_ON_BAT = if bat.cpuBoostOnBat then 1 else 0;

      # Мережа та радіомодулі
      WIFI_PWR_ON_AC = "off";
      WIFI_PWR_ON_BAT = if bat.wifiPowerSaveOnBat then "on" else "off";
      WOL_DISABLE = "Y";

      # Аудіо
      SOUND_POWER_SAVE_ON_AC = 0;
      SOUND_POWER_SAVE_ON_BAT = 0;
      SOUND_POWER_SAVE_CONTROLLER = "N";

      # PCIe / USB / NVMe / SATA
      RUNTIME_PM_ON_AC = bat.runtimePmOnAc;
      RUNTIME_PM_ON_BAT = bat.runtimePmOnBat;

      USB_AUTOSUSPEND = 1;
      USB_EXCLUDE_AUDIO = 1; # Запобігає клацанням у USB-C навушниках/ЦАП
      USB_EXCLUDE_BTUSB = 1; # Запобігає затримкам та залипанням BT HID клавіатур/мишок
      USB_DENYLIST = "0e8d:223c 04d9:a09f"; # MediaTek MT7922 BT + Hator Pulsar mouse

      SATA_LINKPWR_ON_AC = "med_power_with_dipm";
      SATA_LINKPWR_ON_BAT = "med_power_with_dipm";

      PCIE_ASPM_ON_AC = "default";
      # "powersupersave" на AMD Rembrandt викликає PCIe AER UnsupReq на NVMe та ризик збоїв SMU/D3hot після s2idle
      PCIE_ASPM_ON_BAT = "default";

      AHCI_RUNTIME_PM_ON_AC = "auto";
      AHCI_RUNTIME_PM_ON_BAT = "auto";

      # Запис кешу диска рідше на батареї (NVMe довше спить; APST задано в hardware.nix)
      MAX_LOST_WORK_SECS_ON_AC = 15;
      MAX_LOST_WORK_SECS_ON_BAT = 60;

      # AMD GPU та екран: плавний DPM "auto" + адаптивна підсвітка ABM
      AMDGPU_ABM_LEVEL_ON_AC = bat.abmOnAc;
      AMDGPU_ABM_LEVEL_ON_BAT = bat.abmOnBat;

      RADEON_DPM_PERF_LEVEL_ON_AC = "auto";
      RADEON_DPM_PERF_LEVEL_ON_BAT = "auto";

      MEM_SLEEP_ON_AC = "s2idle";
      MEM_SLEEP_ON_BAT = "s2idle";
      NMI_WATCHDOG = 0;
    }
    // lib.optionalAttrs (wwanDevice != "") {
      DEVICES_TO_DISABLE_ON_BAT_NOT_IN_USE = wwanDevice;
      DEVICES_TO_DISABLE_ON_STARTUP = wwanDevice;
    };
  };

  # Запобігти хибним пробудженням s2idle та примусово дозволити runtime PM
  # для Realtek Ethernet і MediaTek 5G WWAN модему.
  networking.networkmanager.settings.connection."ethernet.wake-on-lan" = 0;

  services.udev.extraRules = ''
    # Realtek RTL8111/8168 Ethernet (r8169)
    ACTION=="add|bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10ec", ATTR{device}=="0x8168", TEST=="power/wakeup", ATTR{power/wakeup}="disabled"
    ACTION=="add|bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10ec", ATTR{device}=="0x8168", TEST=="power/control", ATTR{power/control}="auto"
    # MediaTek T700 5G WWAN modem (mtk_t7xx)
    ACTION=="add|bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x14c3", ATTR{device}=="0x4d75", TEST=="power/wakeup", ATTR{power/wakeup}="disabled"
    ACTION=="add|bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x14c3", ATTR{device}=="0x4d75", TEST=="power/control", ATTR{power/control}="auto"
    # MediaTek MT7922 Bluetooth USB adapter: disable autosuspend for low-latency HID
    ACTION=="add|bind", SUBSYSTEM=="usb", ATTR{idVendor}=="0e8d", ATTR{idProduct}=="223c", TEST=="power/control", ATTR{power/control}="on"
    # Після 85-tlp.rules: утримувати активний Eco Mode консистентним при підключенні/відключенні AC
    ACTION=="change", SUBSYSTEM=="power_supply", KERNEL!="hidpp_battery*", TEST=="/run/eco-mode/active", RUN+="${toggleEco}/bin/toggle-eco --reapply"
    # Дозволити пробудження зі сну (s2idle) кліком USB-мишки або клавіатури (включно через USB-хаб монітора)
    ACTION=="add|bind", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{bDeviceClass}=="09", TEST=="power/wakeup", ATTR{power/wakeup}="enabled"
    ACTION=="add|bind", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_interface", ATTR{bInterfaceClass}=="03", RUN+="${usbHidWake} /sys%p"
  '';

  # Повторно застосувати апаратний Eco Mode після виходу зі сну (якщо Eco був увімкнений)
  systemd.services.eco-mode-resume = {
    description = "Re-apply active Eco Mode hardware limits after resume";
    after = [
      "suspend.target"
      "tlp.service"
    ];
    wantedBy = [ "post-resume.target" ];
    unitConfig.ConditionPathExists = "/run/eco-mode/active";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${toggleEco}/bin/toggle-eco --reapply";
    };
  };

  # ----------------------------------------------------------------------------
  # Поведінка кришки, кнопок та сну
  # ----------------------------------------------------------------------------
  # Обхід бага systemd 260: після тривалого s2idle-сну WatchdogSec=3min може вбити
  # systemd-logind по SIGABRT при пробудженні, через що SDDM піднімає новий екран
  # входу на VT1 поверх активної сесії Niri/hyprlock на VT2.
  systemd.services.systemd-logind.serviceConfig.WatchdogSec = 0;

  services.logind.settings.Login = {
    HandleLidSwitch = "suspend";
    HandleLidSwitchExternalPower = "suspend";
    HandleLidSwitchDocked = "ignore";
    HoldoffTimeoutSec = "30s";
    HandlePowerKey = "suspend";
    HandleSuspendKey = "suspend";
    LidSwitchIgnoreInhibited = "no";
  };

  services.upower.enable = true;

  systemd.sleep.settings.Sleep = {
    AllowSuspend = "yes";
    AllowHibernation = "no";
    AllowHybridSleep = "no";
    AllowSuspendThenHibernate = "no";
  };

  # ----------------------------------------------------------------------------
  # Утиліти живлення та запуск toggle-eco без пароля
  # ----------------------------------------------------------------------------
  environment.systemPackages = [
    toggleEco
  ];

  security.sudo.extraRules = [
    {
      users = [ settings.user.name ];

      commands = [
        {
          command = "/run/current-system/sw/bin/toggle-eco";
          options = [ "NOPASSWD" ];
        }
        {
          command = "${toggleEco}/bin/toggle-eco";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];
}
