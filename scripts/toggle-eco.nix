{
  pkgs,
  settings ? import ../settings.nix,
}:

let
  eco = settings.power.eco;
  bat = settings.power.battery;
  defaultUser = settings.user.name;
in
pkgs.writeShellApplication {
  name = "toggle-eco";
  runtimeInputs = with pkgs; [
    coreutils
    gawk
    gnugrep
    brightnessctl
    util-linux
    libnotify
    swayosd
    bluez
    procps
    tlp
    sudo
  ];
  text = ''
    STATE_DIR="/run/eco-mode"
    STATE_FILE="$STATE_DIR/active"
    LOCK_FILE="/run/eco-mode.lock"
    LEGACY_STATE="/tmp/super_eco_active"

    TARGET_USER="''${SUDO_USER:-''${USER:-${defaultUser}}}"
    if [ "$TARGET_USER" = "root" ]; then
      TARGET_USER="${defaultUser}"
    fi
    TARGET_UID="$(id -u "$TARGET_USER")"
    TARGET_GID="$(id -g "$TARGET_USER")"
    TARGET_HOME="$(awk -F: -v u="$TARGET_USER" '$1 == u { print $6; exit }' /etc/passwd 2>/dev/null || true)"
    TARGET_HOME="''${TARGET_HOME:-/home/$TARGET_USER}"
    TARGET_RUNTIME="/run/user/$TARGET_UID"

    ECO_BRIGHTNESS="${toString eco.brightness}"
    ECO_CPU_EPP="${eco.cpuEpp}"
    ECO_CPU_BOOST="${if eco.cpuBoost then "1" else "0"}"
    ECO_CPU_MAX_FREQ_KHZ="$(( ${toString eco.cpuMaxFreqMhz} * 1000 ))"
    ECO_GPU_PERF="${eco.gpuPerfLevel}"
    ECO_ABM_LEVEL="${toString eco.abmLevel}"
    ECO_DISABLE_BT="${if eco.disableBluetoothIfUnused then "1" else "0"}"
    ECO_DISABLE_KITTY_BLUR="${if eco.disableKittyBlur then "1" else "0"}"

    BAT_GOV_AC="${bat.governorOnAc}"
    BAT_GOV_BAT="${bat.governorOnBat}"
    BAT_EPP_AC="${bat.eppOnAc}"
    BAT_EPP_BAT="${bat.eppOnBat}"
    BAT_BOOST_AC="${if bat.cpuBoostOnAc then "1" else "0"}"
    BAT_BOOST_BAT="${if bat.cpuBoostOnBat then "1" else "0"}"
    BAT_ABM_AC="${toString bat.abmOnAc}"
    BAT_ABM_BAT="${toString bat.abmOnBat}"

    is_active() {
      [ -f "$STATE_FILE" ] || [ -f "$LEGACY_STATE" ]
    }

    run_as_user() {
      if [ "$(id -u)" -eq "$TARGET_UID" ]; then
        XDG_RUNTIME_DIR="$TARGET_RUNTIME" \
        DBUS_SESSION_BUS_ADDRESS="unix:path=$TARGET_RUNTIME/bus" \
          "$@"
      else
        sudo -u "$TARGET_USER" \
          XDG_RUNTIME_DIR="$TARGET_RUNTIME" \
          DBUS_SESSION_BUS_ADDRESS="unix:path=$TARGET_RUNTIME/bus" \
          "$@"
      fi
    }

    sync_bar() {
      local val="false"
      if is_active; then
        val="true"
      fi
      # ironbar sits in user's profile PATH
      run_as_user env PATH="/etc/profiles/per-user/$TARGET_USER/bin:/run/current-system/sw/bin:$PATH" \
        ironbar var set eco_mode "$val" >/dev/null 2>&1 || true
    }

    show_osd() {
      local icon="$1"
      local text="$2"
      local sock="" wayland=""
      for sock in "$TARGET_RUNTIME"/wayland-[0-9]*; do
        [ -S "$sock" ] || continue
        wayland="$(basename "$sock")"
        break
      done

      if [ -n "$wayland" ]; then
        if run_as_user env \
          WAYLAND_DISPLAY="$wayland" \
          PATH="/etc/profiles/per-user/$TARGET_USER/bin:/run/current-system/sw/bin:$PATH" \
          swayosd-client --custom-icon "$icon" --custom-message "$text" >/dev/null 2>&1; then
          return 0
        fi
      fi

      run_as_user notify-send \
        -h string:x-canonical-private-synchronous:eco-mode \
        -a "Power Mode" \
        -i "$icon" \
        -t 2500 \
        "Power Mode" "$text" >/dev/null 2>&1 || true
    }

    is_on_ac() {
      local ps type online
      for ps in /sys/class/power_supply/*; do
        [ -f "$ps/type" ] || continue
        type="$(cat "$ps/type" 2>/dev/null || true)"
        if [ "$type" = "Mains" ] && [ -f "$ps/online" ]; then
          online="$(cat "$ps/online" 2>/dev/null || true)"
          [ "$online" = "1" ] && return 0
        fi
      done
      return 1
    }

    get_power() {
      local bat
      for bat in /sys/class/power_supply/BAT*; do
        if [ -f "$bat/power_now" ]; then
          awk '{printf "%.1f W", $1 / 1000000}' "$bat/power_now"
          return
        fi
      done

      for bat in /sys/class/power_supply/BAT*; do
        if [ -f "$bat/current_now" ] && [ -f "$bat/voltage_now" ]; then
          awk \
            -v c="$(cat "$bat/current_now")" \
            -v v="$(cat "$bat/voltage_now")" \
            'BEGIN {printf "%.1f W", (c * v) / 1000000000000}'
          return
        fi
      done

      echo "N/A"
    }

    set_governor() {
      local f
      for f in /sys/devices/system/cpu/cpufreq/policy*/scaling_governor; do
        [ -f "$f" ] || continue
        printf '%s\n' "$1" > "$f" 2>/dev/null || true
      done
    }

    set_epp() {
      local f
      for f in /sys/devices/system/cpu/cpufreq/policy*/energy_performance_preference; do
        [ -f "$f" ] || continue
        printf '%s\n' "$1" > "$f" 2>/dev/null || true
      done
    }

    set_boost() {
      local f
      if [ -f /sys/devices/system/cpu/cpufreq/boost ]; then
        printf '%s\n' "$1" > /sys/devices/system/cpu/cpufreq/boost 2>/dev/null || true
      fi
      for f in /sys/devices/system/cpu/cpu*/cpufreq/boost; do
        [ -f "$f" ] || continue
        printf '%s\n' "$1" > "$f" 2>/dev/null || true
      done
    }

    set_cpu_max_freq() {
      local target="$1"
      local policy min_f max_f clamped
      for policy in /sys/devices/system/cpu/cpufreq/policy*; do
        [ -f "$policy/scaling_max_freq" ] || continue
        max_f="$(cat "$policy/cpuinfo_max_freq" 2>/dev/null || echo 0)"
        min_f="$(cat "$policy/cpuinfo_min_freq" 2>/dev/null || echo 400000)"
        if [ "$target" = "max" ]; then
          clamped="$max_f"
        else
          clamped="$target"
          if [ "$max_f" -gt 0 ] && [ "$clamped" -gt "$max_f" ]; then
            clamped="$max_f"
          fi
          if [ "$clamped" -lt "$min_f" ]; then
            clamped="$min_f"
          fi
        fi
        [ "$clamped" -gt 0 ] && printf '%s\n' "$clamped" > "$policy/scaling_max_freq" 2>/dev/null || true
      done
    }

    set_gpu() {
      local card vendor node
      for card in /sys/class/drm/card[0-9]*; do
        [ -f "$card/device/vendor" ] || continue
        vendor="$(cat "$card/device/vendor" 2>/dev/null || true)"
        [ "$vendor" = "0x1002" ] || continue

        node="$card/device/power_dpm_force_performance_level"
        if [ -f "$node" ]; then
          printf '%s\n' "$1" > "$node" 2>/dev/null || true
        fi
      done
    }

    set_abm() {
      local level="$1"
      local node
      for node in /sys/class/drm/card*-eDP-*/amdgpu/panel_power_savings; do
        [ -f "$node" ] || continue
        printf '%s\n' "$level" > "$node" 2>/dev/null || true
      done
    }

    reload_kitty() {
      local pids="" sock="" used_ipc=0
      shopt -s nullglob
      for sock in /tmp/kitty /tmp/kitty-*; do
        [ -S "$sock" ] || continue
        used_ipc=1
        run_as_user env PATH="/etc/profiles/per-user/$TARGET_USER/bin:/run/current-system/sw/bin:$PATH" \
          kitty @ --to "unix:$sock" load-config >/dev/null 2>&1 || true
        run_as_user env PATH="/etc/profiles/per-user/$TARGET_USER/bin:/run/current-system/sw/bin:$PATH" \
          kitty @ --to "unix:$sock" set-background-opacity --all default >/dev/null 2>&1 || true
      done
      shopt -u nullglob

      if [ "$used_ipc" -eq 0 ]; then
        pids="$(pgrep -u "$TARGET_UID" -x kitty 2>/dev/null || true)"
        if [ -n "$pids" ]; then
          # shellcheck disable=SC2086
          kill -USR1 $pids 2>/dev/null || true
        fi
        pids="$(pgrep -u "$TARGET_UID" -x .kitty-wrapped 2>/dev/null || true)"
        if [ -n "$pids" ]; then
          # shellcheck disable=SC2086
          kill -USR1 $pids 2>/dev/null || true
        fi
      fi
    }

    set_kitty_eco() {
      [ "$ECO_DISABLE_KITTY_BLUR" = "1" ] || return 0
      local cache_dir="$TARGET_HOME/.cache"
      local eco_conf="$cache_dir/kitty-eco.conf"
      mkdir -p "$cache_dir"
      chown "$TARGET_UID:$TARGET_GID" "$cache_dir" 2>/dev/null || true

      if [ "$1" = "on" ]; then
        printf '# Managed automatically by toggle-eco (cleared on exit)\nbackground_blur 0\nbackground_opacity 0.96\n' > "$eco_conf"
      else
        printf '# Managed automatically by toggle-eco (inactive)\n' > "$eco_conf"
      fi
      chown "$TARGET_UID:$TARGET_GID" "$eco_conf" 2>/dev/null || true
      chmod 0644 "$eco_conf" 2>/dev/null || true

      reload_kitty
    }

    apply_eco_hw() {
      # 1. CPU: плавна енергоефективна стеля частоти + EPP power без стрибків до 4.6 GHz
      set_governor "powersave"
      set_epp "$ECO_CPU_EPP"
      set_boost "$ECO_CPU_BOOST"
      set_cpu_max_freq "$ECO_CPU_MAX_FREQ_KHZ"

      # 2. GPU: залишаємо "auto" (НЕ "low"), щоб 60 Hz і скролінг були ідеально плавними
      set_gpu "$ECO_GPU_PERF"

      # 3. Екран eDP: AMDGPU ABM лише якщо явно увімкнено (>= 0) у settings.nix
      if [ "$ECO_ABM_LEVEL" -ge 0 ]; then
        set_abm "$ECO_ABM_LEVEL"
      fi
    }

    require_root() {
      if [ "$(id -u)" -ne 0 ]; then
        printf 'Помилка: виконайте з sudo (sudo toggle-eco %s)\n' "$1" >&2
        exit 1
      fi
    }

    acquire_lock() {
      exec 9>"$LOCK_FILE"
      flock -n 9 || exit 0
    }

    enable_eco() {
      require_root "on"
      mkdir -p "$STATE_DIR"
      chmod 0755 "$STATE_DIR"

      # 1. Яскравість: змінювати лише якщо ECO_BRIGHTNESS > 0 у settings.nix
      if [ "$ECO_BRIGHTNESS" -gt 0 ]; then
        local cur_raw cur_max cur_pct
        cur_raw="$(brightnessctl -c backlight g 2>/dev/null || true)"
        cur_max="$(brightnessctl -c backlight m 2>/dev/null || true)"
        if [ -n "$cur_raw" ] && [ -n "$cur_max" ] && [ "$cur_max" -gt 0 ]; then
          if [ ! -f "$STATE_DIR/prev-brightness" ]; then
            printf '%s\n' "$cur_raw" > "$STATE_DIR/prev-brightness"
          fi
          cur_pct="$(( cur_raw * 100 / cur_max ))"
          if [ "$cur_pct" -gt "$ECO_BRIGHTNESS" ]; then
            brightnessctl -c backlight set "''${ECO_BRIGHTNESS}%" >/dev/null 2>&1 || true
          fi
        fi
      fi

      # 2. Bluetooth: вимкнути лише якщо увімкнено в settings.nix і немає підключених пристроїв
      if [ "$ECO_DISABLE_BT" = "1" ]; then
        if rfkill list bluetooth 2>/dev/null | grep -Fq "Soft blocked: no"; then
          local connected
          connected="$(bluetoothctl devices Connected 2>/dev/null || true)"
          if ! printf '%s\n' "$connected" | grep -Fq "Device "; then
            rfkill block bluetooth 2>/dev/null || true
            touch "$STATE_DIR/disabled-bt"
          fi
        fi
      fi

      # 3. Зберегти поточний ABM лише якщо Eco його змінює, та застосувати апаратний Eco-профіль
      if [ "$ECO_ABM_LEVEL" -ge 0 ]; then
        local abm_node
        for abm_node in /sys/class/drm/card*-eDP-*/amdgpu/panel_power_savings; do
          if [ -f "$abm_node" ] && [ ! -f "$STATE_DIR/prev-abm" ]; then
            cat "$abm_node" > "$STATE_DIR/prev-abm" 2>/dev/null || true
            break
          fi
        done
      fi
      apply_eco_hw

      # 4. Kitty blur off лише якщо явно увімкнено у settings.nix
      set_kitty_eco on

      touch "$STATE_FILE"
      chmod 0644 "$STATE_FILE"
      rm -f "$LEGACY_STATE"

      sync_bar
      show_osd "power-profile-power-saver-symbolic" "Eco Mode · ON"
    }

    disable_eco() {
      require_root "off"
      rm -f "$STATE_FILE" "$LEGACY_STATE"

      # 1. Відновити попередню яскравість лише якщо її змінював Eco Mode
      if [ -f "$STATE_DIR/prev-brightness" ]; then
        local prev_b
        prev_b="$(cat "$STATE_DIR/prev-brightness" 2>/dev/null || true)"
        if [ -n "$prev_b" ]; then
          brightnessctl -c backlight set "$prev_b" >/dev/null 2>&1 || true
        fi
      fi

      # 2. Відновити Bluetooth лише якщо саме Eco Mode його вимикав
      if [ -f "$STATE_DIR/disabled-bt" ]; then
        rfkill unblock bluetooth 2>/dev/null || true
      fi

      # 3. Відновити boost ПЕРЕД scaling_max_freq (важливо для amd-pstate-epp) + TLP профіль
      if is_on_ac; then
        set_boost "$BAT_BOOST_AC"
        set_governor "$BAT_GOV_AC"
        set_cpu_max_freq "max"
        set_epp "$BAT_EPP_AC"
        [ -f "$STATE_DIR/prev-abm" ] && set_abm "$BAT_ABM_AC"
      else
        set_boost "$BAT_BOOST_BAT"
        set_governor "$BAT_GOV_BAT"
        set_cpu_max_freq "max"
        set_epp "$BAT_EPP_BAT"
        [ -f "$STATE_DIR/prev-abm" ] && set_abm "$BAT_ABM_BAT"
      fi
      set_gpu "auto"
      tlp start >/dev/null 2>&1 || true

      # 4. Повернути blur у Kitty лише якщо Eco Mode його чіпав
      set_kitty_eco off

      rm -f "$STATE_DIR/prev-brightness" "$STATE_DIR/prev-abm" "$STATE_DIR/disabled-bt"

      sync_bar

      sleep 0.8
      show_osd "power-profile-balanced-symbolic" "Eco Mode · OFF"
    }

    reapply_eco() {
      is_active || exit 0
      require_root "--reapply"
      apply_eco_hw
    }

    case "''${1:-toggle}" in
      on)
        require_root "on"
        acquire_lock
        enable_eco
        ;;
      off)
        require_root "off"
        acquire_lock
        disable_eco
        ;;
      toggle)
        require_root "toggle"
        acquire_lock
        if is_active; then
          disable_eco
        else
          enable_eco
        fi
        ;;
      --reapply)
        require_root "--reapply"
        acquire_lock
        reapply_eco
        ;;
      --sync)
        sync_bar
        ;;
      --status|status)
        if [ "''${2:-}" = "--json" ]; then
          if is_active; then
            printf '{"eco":"on","active":true}\n'
          else
            printf '{"eco":"off","active":false}\n'
          fi
        else
          if is_active; then
            printf 'on\n'
          else
            printf 'off\n'
          fi
        fi
        ;;
      *)
        printf 'Usage: toggle-eco [toggle|on|off|--reapply|--status [--json]|--sync]\n' >&2
        exit 2
        ;;
    esac
  '';
}
