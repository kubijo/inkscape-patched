{
  lib,
  ccache,
  cmake,
  writeShellApplication,
  cmakeFlags,
}:
let
  devFlags = cmakeFlags ++ [
    "-DCMAKE_BUILD_TYPE=Debug"
    "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON"
    "-DCMAKE_C_COMPILER_LAUNCHER=${lib.getExe ccache}"
    "-DCMAKE_CXX_COMPILER_LAUNCHER=${lib.getExe ccache}"
    "-DCMAKE_LINKER_TYPE=MOLD"
  ];
in
# Configures ./inkscape into ./build, relative to the wrapper root it is run from; extra args go to cmake.
# Needs the dev shell's toolchain and pkg-config environment, so it runs inside it.
writeShellApplication {
  name = "inkscape-configure";
  runtimeInputs = [ cmake ];
  text = ''
    cmake -S inkscape -B build -G Ninja \
      -DCMAKE_INSTALL_PREFIX="$PWD/build/install_dir" \
      ${lib.escapeShellArgs devFlags} \
      "$@"
  '';
}
