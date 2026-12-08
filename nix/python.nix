{
  callPackage,
  lib,
  python,
  pyproject-nix,
  uv2nix,
  pyproject-build-systems,
}:
let
  workspace = uv2nix.lib.workspace.loadWorkspace { workspaceRoot = ../.; };
  pythonSet = (callPackage pyproject-nix.build.packages { inherit python; }).overrideScope (
    lib.composeManyExtensions [
      pyproject-build-systems.overlays.wheel
      (workspace.mkPyprojectOverlay { sourcePreference = "wheel"; })
    ]
  );
in
{
  runtime = pythonSet.mkVirtualEnv "inkscape-wrapper-tools" workspace.deps.default;
  dev = pythonSet.mkVirtualEnv "inkscape-wrapper-tools-dev" workspace.deps.all;
}
