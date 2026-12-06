{
  lib,
  pkgs,
  settings,
  ...
}:

let
  sync = settings.features.rcloneSync;
in
lib.mkIf sync.enable {
  environment.systemPackages = [ pkgs.rclone ];

  systemd.user = {
    services.rclone-bisync = {
      description = "Rclone self-healing bisync for Google Drive";
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      unitConfig = {
        ConditionUser = settings.user.name;
        ConditionPathExists = "%h/.config/rclone/rclone-autofix.sh";
      };
      path = with pkgs; [
        rclone
        bash
        coreutils
        util-linux
        curl
        iputils
        gnugrep
        procps
        libnotify
      ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${pkgs.bash}/bin/bash %h/.config/rclone/rclone-autofix.sh";
        TimeoutStartSec = "45m";
        TimeoutStopSec = "10s";
        Environment = [
          "RCLONE_REMOTE=${sync.remote}"
          "RCLONE_LOCAL=${sync.localDir}"
          "RCLONE_FILTERS=%h/.config/rclone/bisync-filters.txt"
          "RCLONE_SKIP_IN_ECO=${if settings.power.eco.pauseRclone then "1" else "0"}"
          "RCLONE_MIN_BATTERY_PCT=${toString sync.skipBelowBatteryPercent}"
          "RCLONE_AUTO_RUN=1"
        ];
        Nice = 19;
        IOSchedulingClass = "idle";
        CPUSchedulingPolicy = "idle";
      };
    };

    timers.rclone-bisync = {
      description = "Run Rclone Bisync periodically (battery & Eco aware)";
      wantedBy = [ "timers.target" ];
      unitConfig.ConditionUser = settings.user.name;
      timerConfig = {
        OnBootSec = sync.onBootDelay;
        OnUnitActiveSec = sync.interval;
        RandomizedDelaySec = "2m";
        AccuracySec = "1m";
        Persistent = false;
        Unit = "rclone-bisync.service";
      };
    };
  };
}
