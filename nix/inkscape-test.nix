{
  writeShellApplication,
  testEnv,
  pythonEnv,
}:
# Runs the dev build's test suite in the environment the package's check phase uses.
# The CLI tests' scripts and extensions need the package's `python3`, not the dev shell's tools venv.
writeShellApplication {
  name = "inkscape-test";
  runtimeInputs = [ pythonEnv ];
  text = ''
    ${testEnv}
    exec ninja -C build check "$@"
  '';
}
