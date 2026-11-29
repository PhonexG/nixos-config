{ settings, ... }:

let
  u = settings.user;
in
{
  imports = [
    ./desktop.nix
    ./apps.nix
    ./power.nix
    ./theming.nix
    ./neovim.nix
  ];

  home = {
    username = u.name;
    homeDirectory = u.homeDirectory;
    stateVersion = settings.system.stateVersion;
  };

  news.display = "silent";
  manual = {
    manpages.enable = false;
    html.enable = false;
    json.enable = false;
  };
}
