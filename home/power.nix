{ pkgs, settings, ... }:

let
  ironbar = import ./ironbar-package.nix { inherit pkgs; };
  controls = import ./power/controls.nix { inherit pkgs ironbar; };
  session = import ./power/session.nix { inherit pkgs ironbar controls; };
  idleConfig = import ./power/idle.nix {
    inherit pkgs settings;
    inherit (session) sessionPower;
  };
in
{
  home.packages = [
    controls.lockToggle
    controls.screenAwake
    controls.caffeine
    controls.llmMode
    session.sessionPower
  ];

  systemd.user.services = {
    ironbar.Service.ExecStartPost = "-${session.ironbarSyncPower}/bin/ironbar-sync-power";
    inherit (idleConfig.systemd.user.services) swayidle;
  };
}
