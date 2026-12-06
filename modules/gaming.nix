{
  lib,
  pkgs,
  settings,
  ...
}:

let
  gameRun = pkgs.writeShellApplication {
    name = "game-run";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gamemode
      pkgs.gamescope
      pkgs.jq
      pkgs.mangohud
      pkgs.niri
    ];
    text = ''
      set -euo pipefail

      fsr_mode=""
      use_hud=0
      use_vrr=0

      while [ "$#" -gt 0 ]; do
        case "$1" in
          --fsr)
            fsr_mode="quality"
            shift
            ;;
          --fsr-balanced)
            fsr_mode="balanced"
            shift
            ;;
          --hud)
            use_hud=1
            shift
            ;;
          --vrr)
            use_vrr=1
            shift
            ;;
          --)
            shift
            break
            ;;
          *)
            break
            ;;
        esac
      done

      if [ "$#" -eq 0 ]; then
        printf 'Usage: game-run [--fsr|--fsr-balanced] [--hud] [--vrr] -- <command> [args...]\n' >&2
        exit 2
      fi

      out_w=1920
      out_h=1080
      hz=60

      focused_json="$(niri msg -j focused-output 2>/dev/null || true)"
      if [ -n "$focused_json" ] && [ "$focused_json" != "null" ]; then
        w="$(printf '%s' "$focused_json" | jq -r '.logical.width // empty' 2>/dev/null || true)"
        h="$(printf '%s' "$focused_json" | jq -r '.logical.height // empty' 2>/dev/null || true)"
        r="$(printf '%s' "$focused_json" | jq -r 'if .current_mode != null then (.modes[.current_mode].refresh_rate / 1000 | round) else empty end' 2>/dev/null || true)"
        if [ -n "$w" ] && [ -n "$h" ]; then
          out_w="$w"
          out_h="$h"
        fi
        if [ -n "$r" ] && [ "$r" -gt 0 ] 2>/dev/null; then
          hz="$r"
        fi
      fi

      ren_w="$out_w"
      ren_h="$out_h"
      extra_args=()

      case "$fsr_mode" in
        quality)
          ren_w=$(( ((out_w * 77 / 100) / 2) * 2 ))
          ren_h=$(( ((out_h * 77 / 100) / 2) * 2 ))
          extra_args+=( -F fsr --fsr-sharpness 2 )
          ;;
        balanced)
          ren_w=$(( ((out_w * 67 / 100) / 2) * 2 ))
          ren_h=$(( ((out_h * 67 / 100) / 2) * 2 ))
          extra_args+=( -F fsr --fsr-sharpness 2 )
          ;;
      esac

      if [ "$use_vrr" -eq 1 ]; then
        extra_args+=( --adaptive-sync )
      fi

      if [ "$use_hud" -eq 1 ]; then
        export MANGOHUD=1
      fi

      exec gamemoderun gamescope -f --force-grab-cursor \
        -W "$out_w" -H "$out_h" \
        -w "$ren_w" -h "$ren_h" \
        -r "$hz" \
        "''${extra_args[@]}" \
        -- "$@"
    '';
  };
in
{
  config = lib.mkIf settings.features.gaming.enable {
    programs.steam = {
      enable = true;
      gamescopeSession.enable = false;
    };

    programs.gamescope = {
      enable = true;
      capSysNice = true;
    };

    programs.gamemode = {
      enable = true;
      settings = {
        general = {
          renice = 10;
          desiredgov = "performance";
        };
        gpu = {
          apply_gpu_optimisations = "accept-responsibility";
          gpu_device = 1;
          amd_performance_level = "high";
        };
      };
    };

    users.users.${settings.user.name}.extraGroups = [ "gamemode" ];

    environment.systemPackages = [
      pkgs.mangohud
      gameRun
    ];
  };
}
