root := parent_directory(source_directory())

# `module_file()` selects the importing justfile, so each module lists its own recipes.
[default]
[private]
default:
    @just --justfile {{ quote(module_file()) }} --list --list-submodules

# Runs a recipe's tools through the dev shell; empty when already inside it.
nix_dev := if env("IN_NIX_SHELL", "") == "" { "nix develop " + quote(root) + " --command" } else { "" }
