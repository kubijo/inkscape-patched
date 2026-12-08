{
  lib,
  mkAppImage,
  writeShellScript,
  inkscape,
  inkscape-run,
}:
# The bundle carries no host GL drivers (nix-appimage's README caveat, NixOS/nixpkgs#9415),
# so it starts through inkscape-run, which picks the host NVIDIA driver or Mesa from the store.
mkAppImage {
  pname = "inkscape";
  name = "Inkscape-${inkscape.version}-x86_64.AppImage";
  program = writeShellScript "inkscape" ''
    exec ${lib.getExe inkscape-run} ${lib.getExe inkscape} "$@"
  '';
}
