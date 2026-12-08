{
  lib,
  mkAppImage,
  runCommand,
  writeShellScript,
  inkscape,
  inkscape-run,
  zstdCompression ? false,
}:
let
  launcher = writeShellScript "inkscape" ''
    exec ${lib.getExe inkscape-run} ${lib.getExe inkscape} "$@"
  '';

  # nix-appimage embeds the .desktop entry and icons it finds
  # next to the entrypoint, so the launcher gets a share/ of its own.
  #
  # Integrators point Exec= at the AppImage but may keep TryExec=,
  # which would hide the entry when no `inkscape` is on PATH.
  entrypoint = runCommand "inkscape-appimage-entrypoint" { } ''
    install -D ${launcher} $out/bin/inkscape
    mkdir -p $out/share/applications $out/share/icons
    grep -v '^TryExec=' ${inkscape}/share/applications/org.inkscape.Inkscape.desktop \
      > $out/share/applications/org.inkscape.Inkscape.desktop
    cp -r ${inkscape}/share/icons/hicolor $out/share/icons/
  '';
in
# The bundle carries no host GL drivers (nix-appimage's README caveat, NixOS/nixpkgs#9415),
# so it starts through inkscape-run, which picks the host NVIDIA driver,
# else the bundled Mesa, or software rendering when built without it.
mkAppImage {
  pname = "inkscape";
  name = "Inkscape-${inkscape.version}-x86_64.AppImage";
  program = "${entrypoint}/bin/inkscape";
  # The type2 runtime mounts zstd squashfs as well as the default gzip.
  squashfsArgs = lib.optionals zstdCompression [
    "-comp"
    "zstd"
    "-Xcompression-level"
    "19"
  ];
}
