{
  pkgs,
  sessionPower,
  settings,
}:

let
  idle = settings.power.idle;
in
{
  systemd.user.services.swayidle = {
    Unit = {
      Description = "Wayland idle manager (DPMS, lock, suspend)";
      After = [
        "graphical-session-pre.target"
        "graphical-session.target"
      ];
      PartOf = [ "graphical-session.target" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = pkgs.lib.concatStringsSep " " [
        "${pkgs.swayidle}/bin/swayidle"
        "-w"
        "timeout ${toString idle.displayOffSeconds} '${sessionPower}/bin/session-power idle-display-off'"
        "resume '${sessionPower}/bin/session-power resume-display'"
        "timeout ${toString idle.suspendSeconds} '${sessionPower}/bin/session-power idle-suspend'"
        "timeout ${toString idle.dockedDisplayOffSeconds} '${sessionPower}/bin/session-power idle-docked-display-off'"
        "resume '${sessionPower}/bin/session-power resume-display'"
        "timeout ${toString idle.dockedSuspendSeconds} '${sessionPower}/bin/session-power idle-docked-suspend'"
        "timeout ${toString idle.caffeineDisplayOffSeconds} '${sessionPower}/bin/session-power idle-caffeine-display-off'"
        "resume '${sessionPower}/bin/session-power resume-display'"
        "before-sleep '${sessionPower}/bin/session-power before-sleep'"
        "after-resume '${sessionPower}/bin/session-power after-resume'"
        "lock '${sessionPower}/bin/session-power lock'"
      ];
      Restart = "on-failure";
      RestartSec = 2;
      TimeoutStopSec = 3;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
