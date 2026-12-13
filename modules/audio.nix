{
  lib,
  pkgs,
  settings,
  ...
}:

let
  ns = settings.features.noiseSuppression;
  bt = settings.features.bluetooth;

  audioLedSync = pkgs.writeShellApplication {
    name = "audio-led-sync";
    runtimeInputs = [
      pkgs.wireplumber
      pkgs.pipewire
      pkgs.pulseaudio
      pkgs.jq
      pkgs.gawk
      pkgs.coreutils
    ];
    text = ''
      last_rnnoise_id=""
      last_raw_mic_id=""

      find_node_id() {
        local node_name="$1"
        pw-dump 2>/dev/null | jq -r --arg name "$node_name" '
          .[]
          | select(.type == "PipeWire:Interface:Node" and .info.props["node.name"] == $name)
          | .id
        ' | head -n1 || true
      }

      # Work around PipeWire 1.4 filter-chain virtual source ignoring mute/volume
      # until Props.params is explicitly poked once per node instance.
      unlock_rnnoise() {
        local id
        id="$(find_node_id "rnnoise_source")"

        if [ -n "$id" ] && [ "$id" != "$last_rnnoise_id" ]; then
          if pw-cli s "$id" Props '{ params: [ "monitor.channel-volumes", true ] }' >/dev/null 2>&1; then
            last_rnnoise_id="$id"
          fi
        fi
      }

      # Keep the raw ALC236 internal mic unmuted (otherwise rnnoise_source gets
      # silence) and below 0.45 so the noisy +10/+20/+30 dB hardware Mic Boost
      # stays at 0 dB.
      ensure_raw_mic_healthy() {
        local id out vol
        id="$(find_node_id "alsa_input.pci-0000_e5_00.6.analog-stereo")"
        [ -n "$id" ] || return 0
        [ "$id" != "$last_raw_mic_id" ] || return 0

        out="$(wpctl get-volume "$id" 2>/dev/null)" || return 0
        if [[ "$out" == *"[MUTED]"* ]]; then
          wpctl set-mute "$id" 0 >/dev/null 2>&1 || true
        fi

        vol="$(printf '%s\n' "$out" | awk '{print $2}')"
        if [ -n "$vol" ] && awk -v v="$vol" 'BEGIN { exit !(v > 0.45) }'; then
          wpctl set-volume "$id" 0.35 >/dev/null 2>&1 || true
        fi

        last_raw_mic_id="$id"
      }

      sync_led() {
        local target="$1"
        local led="$2"
        [ -w "$led" ] || return 0

        local out state cur
        out="$(wpctl get-volume "$target" 2>/dev/null)" || return 0
        if [[ "$out" == *"[MUTED]"* ]]; then
          state=1
        else
          state=0
        fi

        cur="$(cat "$led" 2>/dev/null || true)"
        if [ "$cur" != "$state" ]; then
          printf '%s\n' "$state" > "$led" 2>/dev/null || true
        fi
      }

      sync_all() {
        sync_led "@DEFAULT_AUDIO_SINK@" "/sys/class/leds/hda::mute/brightness"
        sync_led "@DEFAULT_AUDIO_SOURCE@" "/sys/class/leds/hda::micmute/brightness"
      }

      # Allow instant LED resync on resume via SIGUSR1 without tight idle polling.
      trap 'sync_all' USR1

      for _ in 1 2 3 4 5; do
        unlock_rnnoise
        ensure_raw_mic_healthy
        if [ -n "$last_rnnoise_id" ] && [ -n "$last_raw_mic_id" ]; then
          break
        fi
        sleep 1
      done

      sync_all

      # Event-driven via pactl subscribe; 60s fallback avoids 5s wakeups while
      # still self-healing LEDs if resume happened without SIGUSR1.
      while true; do
        if IFS= read -r -t 60 line; then
          case "$line" in
            *"'new' on source "*|*" on server "*)
              unlock_rnnoise
              ensure_raw_mic_healthy
              sync_all
              ;;
            *" on sink "*|*" on source "*)
              sync_all
              ;;
          esac
        else
          rc=$?
          if [ "$rc" -gt 128 ]; then
            sync_all
          else
            break
          fi
        fi
      done < <(pactl subscribe)
    '';
  };
in
{
  # HP EliteBook 665 G11 (ALC236 SSID 103c:8c82): quirk для LED індикаторів F6/F9
  # та коректний power_save контролера HDA.
  boot.extraModprobeConfig = ''
    options snd_hda_intel model=,103c:8c81 power_save=1 power_save_controller=Y
    options btusb enable_autosuspend=0
  '';

  # Відв'язати LED F6/F9 від тригера внутрішньої карти ALSA, щоб PipeWire-скрипт
  # синхронізував їх для всіх виходів/входів (динаміки, USB-C, Bluetooth).
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="leds", KERNEL=="hda::mute|hda::micmute", ATTR{trigger}="none", RUN+="${pkgs.coreutils}/bin/chgrp audio /sys%p/brightness", RUN+="${pkgs.coreutils}/bin/chmod 0664 /sys%p/brightness"
  '';

  systemd.user.services.audio-led-sync = {
    description = "Sync F6/F9 mute LEDs with active PipeWire default sink and source";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    after = [
      "pipewire.service"
      "pipewire-pulse.service"
      "wireplumber.service"
    ];
    wants = [
      "pipewire-pulse.service"
      "wireplumber.service"
    ];
    serviceConfig = {
      ExecStart = "${audioLedSync}/bin/audio-led-sync";
      Restart = "always";
      RestartSec = 2;
      TimeoutStopSec = 3;
    };
  };

  security.rtkit.enable = true;

  services.pipewire = {
    alsa.support32Bit = true;

    wireplumber.extraConfig."50-audio-switching" = {
      "wireplumber.settings" = {
        "node.restore-default-targets" = false;
        "node.stream.restore-target" = false;
        "linking.follow-default-target" = true;
        "bluetooth.autoswitch-to-headset-profile" = false;
        "bluetooth.use-persistent-storage" = false;
        "device.routes.default-sink-volume" = 0.343;
      };

      "wireplumber.components" = [
        {
          name = "custom/auto-switch.lua";
          type = "script/lua";
          provides = "custom.auto-switch";
        }
      ];

      "wireplumber.profiles" = {
        main = {
          "custom.auto-switch" = "required";
        };
      };

      "monitor.alsa.rules" = [
        {
          matches = [
            { "node.name" = "alsa_output.pci-0000_e5_00.6.analog-stereo"; }
          ];
          actions = {
            update-props = {
              "priority.session" = 1000;
              "priority.driver" = 1000;
            };
          };
        }
        {
          matches = [
            { "node.name" = "~alsa_output\\.pci-0000_e5_00\\.1\\..*"; }
          ];
          actions = {
            update-props = {
              "priority.session" = 1100;
              "priority.driver" = 1100;
            };
          };
        }
        {
          matches = [
            { "node.name" = "~alsa_output\\.usb-.*"; }
          ];
          actions = {
            update-props = {
              "priority.session" = 1200;
              "priority.driver" = 1200;
            };
          };
        }
        {
          matches = [
            { "node.name" = "alsa_input.pci-0000_e5_00.6.analog-stereo"; }
          ];
          actions = {
            update-props = {
              "node.description" = "Built-in Mic (Raw)";
              "priority.session" = 1800;
              "priority.driver" = 1800;
            };
          };
        }
        {
          matches = [
            { "node.name" = "~alsa_input\\.usb-.*"; }
          ];
          actions = {
            update-props = {
              "priority.session" = 2100;
              "priority.driver" = 2100;
            };
          };
        }
      ];

      "monitor.bluez.properties" = {
        "bluez5.enable-sbc-xq" = true;
        "bluez5.enable-msbc" = true;
        "bluez5.enable-hw-volume" = true;
        "bluez5.hfphsp-backend" = "native";
        "bluez5.roles" = [
          "a2dp_sink"
          "a2dp_source"
          "hfp_hf"
          "hfp_ag"
          "hsp_hs"
          "hsp_ag"
        ];
      };

      "monitor.bluez.rules" = [
        {
          matches = [
            { "node.name" = "~bluez_output\\..*"; }
          ];
          actions = {
            update-props = {
              "priority.session" = 1300;
              "priority.driver" = 1300;
            };
          };
        }
        {
          matches = [
            { "node.name" = "~bluez_input\\..*"; }
          ];
          actions = {
            update-props = {
              "priority.session" = 2200;
              "priority.driver" = 2200;
            };
          };
        }
      ];
    };

    # Шумоподавлення RNNoise у реальному часі (вмикається/вимикається у settings.nix)
    wireplumber.extraScripts = {
      "default-nodes/find-best-default-node.lua" = ''
        local cutils = require ("common-utils")
        local nutils = require ("node-utils")

        local function get_effective_priority (node_props)
          local priority = nutils.get_session_priority (node_props)
          if node_props ["node.name"] == "alsa_output.pci-0000_e5_00.6.analog-stereo" then
            local device_id = node_props ["device.id"]
            if device_id then
              local devices_om = cutils.get_object_manager ("device")
              local device = devices_om:lookup {
                Constraint { "bound-id", "=", device_id, type = "gobject" },
              }
              if device then
                for p in device:iterate_params ("Route") do
                  local route = cutils.parseParam (p, "Route")
                  if route and route.name == "analog-output-headphones" then
                    return 1250
                  end
                end
              end
            end
          end
          return priority
        end

        SimpleEventHook {
          name = "default-nodes/find-best-default-node",
          after = {
            "default-nodes/find-selected-default-node",
            "default-nodes/find-stored-default-node",
          },
          interests = {
            EventInterest {
              Constraint { "event.type", "=", "select-default-node" },
            },
          },
          execute = function (event)
            local props = event:get_properties ()
            local def_node_type = props ["default-node.type"]
            local available_nodes = event:get_data ("available-nodes")
            local selected_prio = event:get_data ("selected-node-priority") or 0
            local selected_route_prio = event:get_data ("selected-route-priority") or 0
            local selected_node = event:get_data ("selected-node")

            if selected_route_prio > 15000 then
              return
            end

            available_nodes = available_nodes and available_nodes:parse ()
            if not available_nodes then
              return
            end

            for _, node_props in ipairs (available_nodes) do
              local priority = get_effective_priority (node_props)
              local route_priority = nutils.get_route_priority (node_props)
              local media_class = node_props ["media.class"]

              if media_class == "Audio/Sink" and def_node_type == "audio.source" then
                goto skip_node
              end

              if selected_node == nil or
                  priority > selected_prio or
                  (priority == selected_prio and route_priority > selected_route_prio) then
                selected_prio = priority
                selected_route_prio = route_priority
                selected_node = node_props ["node.name"]
              end

              ::skip_node::
            end

            event:set_data ("selected-node-priority", selected_prio)
            event:set_data ("selected-route-priority", selected_route_prio)
            event:set_data ("selected-node", selected_node)
          end
        }:register ()
      '';

      "custom/auto-switch.lua" = ''
        local function clear_default_pin (source, key)
          local om = source:call ("get-object-manager", "metadata")
          local metadata = om and om:lookup { Constraint { "metadata.name", "=", "default" } }
          if metadata then
            metadata:set (0, key, nil, nil)
          end
        end

        SimpleEventHook {
          name = "custom/auto-switch-on-node",
          interests = {
            EventInterest {
              Constraint { "event.type", "c", "session-item-added", "session-item-removed" },
              Constraint { "event.session-item.interface", "=", "linkable" },
              Constraint { "media.class", "#", "Audio/*" },
            },
          },
          execute = function (event)
            local source = event:get_source ()
            local props = event:get_properties ()
            local media_class = props ["media.class"] or ""
            if media_class == "Audio/Sink" or media_class == "Audio/Duplex" then
              clear_default_pin (source, "default.configured.audio.sink")
            end
            if media_class == "Audio/Source" or media_class == "Audio/Source/Virtual" or media_class == "Audio/Duplex" then
              clear_default_pin (source, "default.configured.audio.source")
            end
            source:call ("schedule-rescan", "default-nodes")
          end
        }:register ()

        SimpleEventHook {
          name = "custom/auto-switch-on-route",
          interests = {
            EventInterest {
              Constraint { "event.type", "=", "device-params-changed" },
              Constraint { "event.subject.param-id", "c", "Route", "EnumRoute" },
            },
          },
          execute = function (event)
            local source = event:get_source ()
            clear_default_pin (source, "default.configured.audio.sink")
            clear_default_pin (source, "default.configured.audio.source")
            source:call ("schedule-rescan", "default-nodes")
          end
        }:register ()
      '';
    };

    extraConfig.pipewire = lib.mkMerge [
      {
        "10-sound-quality" = {
          "stream.properties" = {
            "resample.quality" = 10;
          };
        };
      }
      (lib.mkIf ns.enable {
      "99-input-denoising" = {
        "context.modules" = [
          {
            name = "libpipewire-module-filter-chain";
            args = {
              "node.description" = "Built-in Mic (Noise Cancelling)";
              "media.name" = "Built-in Mic (Noise Cancelling)";
              "filter.graph" = {
                nodes = [
                  {
                    type = "ladspa";
                    name = "rnnoise";
                    plugin = "${pkgs.rnnoise-plugin.ladspa}/lib/ladspa/librnnoise_ladspa.so";
                    label = "noise_suppressor_stereo";
                    control = {
                      "VAD Threshold (%)" = ns.vadThreshold;
                      "VAD Grace Period (ms)" = 200;
                      "Retroactive VAD Grace (ms)" = 0;
                    };
                  }
                ];
              };
              "capture.props" = {
                "node.name" = "capture.rnnoise_source";
                "node.passive" = true;
                "target.object" = "alsa_input.pci-0000_e5_00.6.analog-stereo";
                "audio.rate" = 48000;
                "audio.channels" = 2;
                "audio.position" = [
                  "FL"
                  "FR"
                ];
              };
              "playback.props" = {
                "node.name" = "rnnoise_source";
                "media.class" = "Audio/Source";
                "audio.rate" = 48000;
                "audio.channels" = 2;
                "audio.position" = [
                  "FL"
                  "FR"
                ];
                "monitor.channel-volumes" = true;
                "node.pause-on-idle" = false;
                "state.restore-props" = true;
                "priority.session" = 1900;
                "priority.driver" = 1900;
              };
            };
          }
        ];
      };
      })
    ];

    extraConfig.pipewire-pulse."10-sound-quality" = {
      "stream.properties" = {
        "resample.quality" = 10;
      };
    };

    extraConfig.client."10-sound-quality" = {
      "stream.properties" = {
        "resample.quality" = 10;
      };
    };
  };

  hardware.bluetooth = {
    enable = bt.enable;
    powerOnBoot = bt.powerOnBoot;
    settings = {
      General = {
        FastConnectable = true;
        Experimental = true;
      };
      Policy = {
        AutoEnable = bt.powerOnBoot;
      };
    };
    input = {
      General = {
        ClassicBondedOnly = true;
        IdleTimeout = 0;
        UserspaceHID = true;
      };
    };
  };

  services.blueman.enable = bt.enable;

  systemd.services.bluetooth-power-state = lib.mkIf bt.enable {
    description = "Save and restore Bluetooth adapter power state across reboots";
    after = [
      "bluetooth.service"
      "tlp.service"
    ];
    requires = [ "bluetooth.service" ];
    wantedBy = [ "multi-user.target" ];
    path = [
      pkgs.bluez
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.util-linux
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      StateDirectory = "bluetooth-power";
    };
    script = ''
      state_file="/var/lib/bluetooth-power/state"
      for _ in 1 2 3 4 5 6 7 8 9 10; do
        if bluetoothctl show 2>/dev/null | grep -Fq "Controller "; then
          break
        fi
        sleep 0.3
      done

      if [ -f "$state_file" ]; then
        desired="$(cat "$state_file" 2>/dev/null || echo off)"
      elif [ "${if bt.powerOnBoot then "1" else "0"}" = "1" ]; then
        desired="on"
      else
        desired="off"
      fi

      if [ "$desired" = "on" ]; then
        rfkill unblock bluetooth >/dev/null 2>&1 || true
        bluetoothctl power on >/dev/null 2>&1 || true
      else
        bluetoothctl power off >/dev/null 2>&1 || true
      fi
    '';
    preStop = ''
      state_file="/var/lib/bluetooth-power/state"
      if bluetoothctl show 2>/dev/null | grep -Fq "Powered: yes"; then
        printf 'on\n' > "$state_file"
      else
        printf 'off\n' > "$state_file"
      fi
    '';
  };
}
