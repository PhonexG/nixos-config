{ pkgs, settings, ... }:

let
  f = settings.fonts;
in
{
  fonts = {
    fontDir.enable = true;
    packages = f.packages pkgs;

    fontconfig.defaultFonts = {
      monospace = [
        f.mono
        "Symbols Nerd Font Mono"
        f.emoji
      ];
      sansSerif = [
        f.sans
        "Symbols Nerd Font"
        f.emoji
      ];
      serif = [
        f.serif
        f.emoji
      ];
      emoji = [ f.emoji ];
    };
  };
}
