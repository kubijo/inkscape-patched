{
  lib,
  git,
  makeWrapper,
  python,
  stdenvNoCC,
}:
stdenvNoCC.mkDerivation {
  name = "inkscape-patches";
  src = ../tools/inkscape_patches.py;
  dontUnpack = true;
  nativeBuildInputs = [ makeWrapper ];
  buildInputs = [ python ];
  installPhase = ''
    install -Dm755 $src $out/bin/inkscape-patches
    patchShebangs $out/bin
    wrapProgram $out/bin/inkscape-patches --prefix PATH : ${lib.makeBinPath [ git ]}
  '';
  meta.mainProgram = "inkscape-patches";
}
