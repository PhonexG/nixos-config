{ pkgs }:

pkgs.stdenv.mkDerivation {
  pname = "wall-transition";
  version = "1.0.0";
  src = ./.;

  nativeBuildInputs = [
    pkgs.pkg-config
    pkgs.wayland-scanner
  ];

  buildInputs = [
    pkgs.wayland
    pkgs.wayland-protocols
    pkgs.cairo
  ];

  buildPhase = ''
    wayland-scanner client-header \
      ${pkgs.wayland-protocols}/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml \
      xdg-shell-client-protocol.h
    wayland-scanner private-code \
      ${pkgs.wayland-protocols}/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml \
      xdg-shell-protocol.c

    wayland-scanner client-header \
      wlr-layer-shell-unstable-v1.xml \
      wlr-layer-shell-unstable-v1-client-protocol.h
    wayland-scanner private-code \
      wlr-layer-shell-unstable-v1.xml \
      wlr-layer-shell-unstable-v1-protocol.c

    $CC -O2 -Wall -Wextra \
      wall-transition.c \
      xdg-shell-protocol.c \
      wlr-layer-shell-unstable-v1-protocol.c \
      $(pkg-config --cflags --libs wayland-client cairo) -lm -lrt \
      -o wall-transition
  '';

  installPhase = ''
    install -Dm755 wall-transition "$out/bin/wall-transition"
  '';
}
