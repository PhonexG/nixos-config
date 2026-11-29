{
  inputs,
  lib,
  pkgs,
  settings,
  ...
}:

let
  system = pkgs.stdenv.hostPlatform.system;
  zenBrowser = inputs.zen-browser.packages.${system}.default;
  p = settings.packages;
in
{
  # Усі користувацькі пакети керуються централізовано у /etc/nixos/settings.nix
  environment.systemPackages =
    lib.optional p.includeZenBrowser zenBrowser
    ++ (p.apps pkgs)
    ++ (p.cli pkgs)
    ++ (p.extra pkgs)
    ++ (with pkgs; [
      hunspell
      hunspellDicts.uk_UA
      hunspellDicts.en_US
    ]);
}
