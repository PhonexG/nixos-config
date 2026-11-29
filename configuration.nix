{ settings, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ./modules
  ];

  system.stateVersion = settings.system.stateVersion;
}
