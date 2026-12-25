# NixOS workstation (Niri + Rail Dark)

Personal NixOS 25.11 (Xantusia) flake configuration for an HP EliteBook 665 G11 (AMD Ryzen 5 7535U, Radeon 680M, 32 GB RAM, 1920x1200 60 Hz display). The desktop runs Niri on Wayland with a vertical Ironbar rail, Fuzzel, Kitty, SwayNC, SwayOSD, and Hyprlock. Common options live in a single settings file so fonts, packages, power limits, and desktop behavior change in one place.

![Main desktop with Niri tiling, vertical Ironbar, Kitty with fastfetch, and Neovim](docs/media/desktop.png)

## Video walkthrough

Click the preview to open the full 30 fps clip ([`docs/media/demo.mp4`](docs/media/demo.mp4)).

[![Desktop walkthrough showing Niri tiling, column resizing, Fuzzel, and Ironbar](docs/media/demo-preview.gif)](docs/media/demo.mp4)

## Screenshots

| Application launcher (Fuzzel) | Ironbar battery popup |
| --- | --- |
| ![Fuzzel launcher over tiled desktop](docs/media/launcher.png) | ![Ironbar battery telemetry popup](docs/media/power-popup.png) |

![Neovim with Nordic theme editing settings.nix next to the repository tree](docs/media/terminal-nvim.png)

## Stack

| Layer | Components |
| --- | --- |
| OS and config | NixOS 25.11 (flakes), Home Manager, Linux 6.12 |
| Compositor and login | Niri (Wayland), SDDM (Wayland, Catppuccin Mocha Mauve), xwayland-satellite |
| Panel and OSD | Ironbar (left rail), SwayNC, SwayOSD (passive watcher), Hyprlock, swayidle |
| Launcher and files | Fuzzel, Thunar, File Roller, cliphist, grim + slurp + swappy |
| Terminal and shell | Kitty, Fish, Starship, Atuin, Carapace, Zoxide, eza, bat, fzf |
| Editor and browser | Neovim (lazy.nvim + Nix-packaged plugins and LSPs), Micro, Zen Browser |
| Audio and power | PipeWire + WirePlumber + RNNoise mic filter, TLP, custom `toggle-eco` |

## Central settings facade

Nearly every recurring option lives in [`settings.nix`](settings.nix). System and Home Manager modules read from it via `specialArgs` and `extraSpecialArgs`, so routine edits do not require hunting through individual files.

Sections inside `settings.nix`:

- `system`, `user`, `keyboard` — hostname, locale, timezone, default browser, terminal, editor, XKB layout, repeat delay and rate.
- `appearance` and `fonts` — active theme folder, GTK/icon/cursor themes, SDDM variant, font families, and explicit font sizes for Kitty, Fuzzel, Ironbar, SwayNC, and SwayOSD.
- `terminal` and `desktop` — Kitty opacity, blur, idle cursor-blink timeout, Niri gaps, touchpad and mouse settings, VRR mode, browser RAM pre-warming.
- `performance` — boot menu timeout, `systemd-initrd`, silent boot, `/tmp` on tmpfs, `dbus-broker`, systemd start/stop timeouts, and zram sizing.
- `power` — idle display/suspend timers, baseline TLP parameters, and Eco Mode thresholds.
- `features` — toggles for Docker (socket-activated by default), Bluetooth boot state, 5G WWAN/ModemManager, PipeWire RNNoise, and battery-aware `rclone` bisync.
- `packages` — grouped lists (`apps`, `cli`, `dev`, `extra`, plus `includeZenBrowser`).

Open the file directly from Fish with `settings`, then run `rebuild` to stage changes and switch generations.

## Repository layout

```text
/etc/nixos/
├── flake.nix                  # Inputs (nixpkgs 25.11, home-manager, zen-browser) and outputs
├── settings.nix               # Single settings facade for the whole system
├── configuration.nix          # Top-level NixOS entrypoint
├── hardware-configuration.nix # Machine-specific filesystems and initrd modules
├── docs/media/                # Screenshots and walkthrough video for this README
├── modules/
│   ├── default.nix            # Module aggregator
│   ├── boot.nix               # systemd-boot, systemd-initrd, tmpfs /tmp, zram, timeouts, dbus-broker
│   ├── core.nix               # Nix settings, GC, NetworkManager, locales, SSL certs, git
│   ├── user.nix               # Primary user account and groups
│   ├── hardware.nix           # AMD microcode, Mesa, kernel power and NVMe parameters
│   ├── power.nix              # TLP, udev PCI PM rules, Eco Mode resume/AC hooks, logind
│   ├── audio.nix              # PipeWire, RNNoise filter chain, HP F6/F9 mute LED sync
│   ├── storage.nix            # udisks2, GVFS, Thunar, archive tools, dirty writeback tuning
│   ├── desktop.nix            # Niri, SDDM, XDG portals, desktop utilities
│   ├── fonts.nix              # Font packages and fontconfig defaults
│   ├── clipboard.nix          # cliphist text/image systemd user services and clip-clear
│   ├── terminal.nix           # Fish shell, aliases, generation helpers, rebuild wrapper
│   ├── packages.nix           # User GUI/CLI packages from settings.nix
│   ├── dev.nix                # Docker, nix-ld, development toolchains
│   └── sync.nix               # Battery- and Eco-aware rclone bisync timer
├── home/
│   ├── oni.nix                # Home Manager entrypoint
│   ├── desktop.nix            # Generated Niri config, Ironbar/SwayNC/SwayOSD services, window scripts
│   ├── apps.nix               # Generated Kitty and Fuzzel configs, user dotfiles
│   ├── theming.nix            # Active theme symlinks, GTK/dconf, Ironbar/SwayNC font wrappers
│   ├── neovim.nix             # Neovim with Nix-pinned plugins, Treesitter, and LSP servers
│   ├── power.nix              # Aggregates session power controls and swayidle
│   ├── power/                 # controls.nix, session.nix, idle.nix
│   ├── themes/rail-dark/      # Theme files for Niri, Ironbar, SwayNC, Kitty, Fuzzel, Starship
│   └── dotfiles/              # Helper scripts and static app configs
└── scripts/
    ├── toggle-eco.nix         # Smooth Eco Mode controller (CPU/ABM/brightness/BT/Kitty/Ironbar)
    ├── theme-switcher.sh      # Live theme switcher across Niri, Ironbar, SwayNC, Kitty, Fish
    ├── blur-adjust.sh         # Runtime Kitty opacity and blur adjustment
    └── backup-system.sh       # System backup helper
```

## Boot, shutdown, and runtime tuning

`modules/boot.nix` trims startup and shutdown waits while keeping 5 bootable generations:

- `boot.initrd.systemd.enable = true` runs stage-1 initialization in parallel, and `systemd-boot` timeout sits at 2 seconds.
- `NetworkManager-wait-online` is disabled so boot never stalls for 30 seconds looking for Wi-Fi.
- `/` mounts with `noatime` to skip access-time writes on the NVMe drive.
- `/tmp` lives on tmpfs (capped at 25% of RAM), which speeds up temporary I/O and avoids SSD wear; its contents clear on reboot.
- `dbus-broker` replaces `dbus-daemon` for lower overhead.
- Systemd timeouts drop from the 90-second default to 15s for startup, 8s for system shutdown, and 5s for user session services, so logout and reboot finish quickly even if a background app hangs.
- zram swap (`zstd`, 25% of RAM — 7.66 GiB) pairs with `vm.page-cluster = 0` and `vm.vfs_cache_pressure = 50`.
- Docker uses socket activation (`enableOnBoot = false`), Bluetooth starts powered off, and ModemManager stays disabled when `features.wwan.enable` is `false`.

## Battery life and Eco Mode

Power tuning operates at two layers: a quiet everyday baseline and an on-demand Eco Mode that stays smooth at 60 Hz.

### Baseline profile

- Kernel flags in `modules/hardware.nix` enable `amd_pstate=active`, disable the NMI/softlockup watchdog (`nowatchdog`, `nmi_watchdog=0`), and allow deep NVMe APST sleep (`nvme_core.default_ps_max_latency_us=100000`).
- TLP runs `powersave` with `balance_power` EPP on battery, `PCIE_ASPM_ON_BAT = powersupersave`, `AMDGPU_ABM_LEVEL_ON_BAT = 2`, 60-second dirty writeback batching, USB autosuspend (excluding USB audio), and HDA codec power saving.
- Custom udev rules put the unused Realtek Ethernet NIC and MediaTek 5G modem into runtime `auto` suspend and disable their wakeups so `s2idle` stays quiet overnight.
- Kitty stops cursor blinking after 10 seconds of inactivity, SwayOSD reacts passively to events instead of polling, and `rclone-bisync` runs at idle CPU/IO priority every 20 minutes and skips runs below 20% battery.

### Smooth Eco Mode (`Mod+Ctrl+M` or `eco`)

Older power-saving scripts often forced AMD GPUs into `power_dpm_force_performance_level = low`, which caused visible 60 Hz scrolling and animation hitching. `scripts/toggle-eco.nix` avoids that:

- Keeps GPU DPM on `auto` so compositing stays fluid and the GPU drops to deep sleep between frames.
- Sets CPU EPP to `power`, disables high-voltage turbo boost spikes, and caps frequency at 2800 MHz (configurable in `settings.nix`). Heavy compiles take longer while Eco Mode is active, while browsers, editors, and terminal work remain responsive.
- Raises AMD Adaptive Backlight Management (ABM) to level 3 and lowers brightness to 25% only if it is currently higher. It saves the raw backlight value first so exit restores the exact level.
- Turns off Bluetooth only when no device is connected, disables Kitty background blur via `~/.cache/kitty-eco.conf`, and pauses automatic `rclone` syncs.
- Re-applies hardware limits automatically via a post-TLP udev rule and `eco-mode-resume.service` if AC power changes or the laptop resumes from suspend while Eco Mode is active.
- On exit, re-enables CPU boost before restoring `scaling_max_freq` (required by `amd-pstate-epp`), returns TLP defaults, restores exact brightness and Kitty blur, and clears the Ironbar badge.

## Desktop and keybindings

At login, a one-shot user service (`browser-preload.service`, idle CPU/IO priority) reads Zen Browser's core libraries (`libxul.so`, `omni.ja`) and profile startup files into the Linux page cache. Closing Zen with `Mod+Q` exits the browser cleanly without leaving hidden workspaces or burning battery, and `Mod+B` either pulls an already open window to the current workspace or launches a warm instance from RAM.

| Shortcut | Action |
| --- | --- |
| `Mod+Return` | Open Kitty terminal |
| `Mod+D` | Fuzzel application launcher |
| `Mod+B` | Focus, pull, or launch Zen Browser |
| `Mod+E` | Open Thunar file manager |
| `Mod+Q` | Close window |
| `Mod+O` | Toggle Niri workspace overview |
| `Mod+Ctrl+M` | Toggle Eco Mode |
| `Mod+Alt+L` | Lock screen (Hyprlock) |
| `Mod+Alt+C` / `Mod+Alt+D` | Toggle Caffeine / Keep Screen Awake |
| `Mod+Alt+K` | Toggle auto-lock on sleep |
| `Mod+X` | Power menu |
| `Mod+N` / `Mod+Shift+C` | Notification center / Clipboard history |
| `Mod+C` | Toggle microphone mute (also Keychron K8 mic key) |
| `Mod+W` / `Mod+Shift+T` | Wallpaper picker / Live theme switcher |
| `Mod+Alt+=` / `-` / `0` | Increase, decrease, or toggle Kitty opacity/blur |
| `Mod+Shift+R` | Reload desktop session services |
| `Print` / `Shift+Print` / `Mod+Print` | Area to clipboard / Swappy editor / Fullscreen save + copy |

## Usage

Clone into `/etc/nixos` (keep your own `hardware-configuration.nix`) and switch:

```bash
git clone git@github.com:PhonexG/nixos-config.git /etc/nixos
sudo nixos-rebuild switch --flake /etc/nixos#nixos
```

After initial setup, edit `settings.nix` and apply changes with:

```bash
rebuild
```

Useful Fish aliases defined in `modules/terminal.nix`:

| Command | Effect |
| --- | --- |
| `settings` | Open `/etc/nixos/settings.nix` in the configured editor |
| `rebuild` | Stage `/etc/nixos` in git and run `sudo nixos-rebuild switch --flake /etc/nixos#nixos` |
| `drybuild` / `bootbuild` | Dry-run build or stage next generation for reboot |
| `eco` / `ecostat` | Toggle Eco Mode or print current state (`toggle-eco --status --json` also supported) |
| `nixpin` / `nixpins` / `nixunpin` | Pin or unpin the active system generation against garbage collection |
| `nixswitch <gen>` | Switch directly to an existing system generation |
| `nixclean` | Run `sudo nix-collect-garbage -d` |
