# Inkscape patch-and-build wrapper

Builds upstream Inkscape (the `inkscape/` submodule) with a local patch series, through nix.

## Tooling

- Every tooling concern has exactly one home, with its dependencies declared there.
- justfile recipes are one-line dispatch through `nix_dev`. Anything more complex is a nix derivation the recipe calls,
  or a Python script under `tools/` that the flake packages with its runtime dependencies wrapped in.
- Build flags live only in nix: shared ones in `flake.nix`, dev-only ones in `nix/inkscape-configure.nix`.
- Formatting, linting and `just dev validate` come from `github:kubijo/nix-tools`, which keeps its own nixpkgs pin.

## Pinning and patches

- The `inkscape-src` rev in `flake.lock` is the upstream commit for both the dev and the hermetic build.
- The submodule gitlink follows that rev (set by `just app apply`), never the `patched` HEAD.
- `patches/*.patch` is the source of truth; the `patched` branch in `inkscape/` is disposable.
- Upstream `AI_POLICY.md` forbids submitting AI-generated work, so these patches stay local.

## License

GPL-2.0-or-later, like the Inkscape sources the patches derive from. The full text is in `LICENSE`.
