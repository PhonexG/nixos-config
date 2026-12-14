{ pkgs }:

pkgs.swayosd.overrideAttrs (old: {
  postPatch = (old.postPatch or "") + ''
    substituteInPlace src/server/osd_window.rs \
      --replace-fail "..set_pixel_size(ICON_SIZE);" "..set_pixel_size(-1);"
  '';
})
