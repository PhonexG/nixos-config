{ ... }:

{
  # AMD Ryzen / Radeon: оновлення мікрокоду, прошивок та стандартний стек Mesa.
  hardware.cpu.amd.updateMicrocode = true;
  hardware.enableRedistributableFirmware = true;

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  # Енергоефективні параметри ядра для AMD Rembrandt + NVMe:
  # - nowatchdog / nmi_watchdog=0: прибирає зайві таймерні переривання CPU
  # - amd_pstate=active: гарантує апаратний режим amd-pstate-epp
  # - nvme_core.default_ps_max_latency_us: дозволяє глибокий сон NVMe APST
  boot.kernelParams = [
    "nowatchdog"
    "nmi_watchdog=0"
    "amd_pstate=active"
    "nvme_core.default_ps_max_latency_us=100000"
  ];

  # Xorg не використовується — Wayland обслуговує Niri, X11-програми працюють
  # через xwayland-satellite.
}
