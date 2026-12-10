# inkscape-patched

An unofficial build of [Inkscape](https://inkscape.org)'s development version with a few patches on top. Nix pins the
upstream commit, applies the patches, runs Inkscape's test suite and packages the result, optionally as an AppImage.

This project is not affiliated with Inkscape, so please don't report problems with this build to them.

## What the patches change

- **[Relative move is off by default](patches/0001-Transform-dialog-remember-Relative-move-default-off.patch).** The
  Transform dialog's Move tab also remembers the setting.
- **[Fewer GTK warnings](patches/0002-Fix-GTK-runtime-warnings.patch).** Fixes the causes of several warnings that
  Inkscape prints while running.
- **[Save Optimized](patches/0003-File-Save-Optimized-writes-the-document-over-its-fil.patch).** `Ctrl+Alt+S` optimises
  the SVG with Scour and overwrites the file, dropping editor data such as layers and guides.

## Build the AppImage

You need x86-64 Linux and [Nix](https://nixos.org/download) with flakes enabled. Inkscape is compiled from source, so
the first build takes a while.

```sh
nix build github:kubijo/inkscape-patched#appimage --out-link inkscape.AppImage
```

The AppImage includes a desktop entry and icons, so a tool like [Gear Lever](https://github.com/mijorus/gearlever) can
add it to your application menu.

Smaller variants:

| Output                 | Size   | Difference                                              |
| ---------------------- | ------ | ------------------------------------------------------- |
| `appimage`             | 815 MB |                                                         |
| `appimage-zstd`        | 724 MB | Stronger compression                                    |
| `appimage-nomesa`      | 597 MB | No bundled Mesa: GPU rendering only with NVIDIA drivers |
| `appimage-zstd-nomesa` | 536 MB | Both                                                    |

## Develop

Working on the patches also needs a GitLab account with an SSH key, because the Inkscape submodule is fetched over SSH.

```sh
git clone https://github.com/kubijo/inkscape-patched
cd inkscape-patched
git submodule update --init
nix develop
just app apply # put the patches on top of the pinned Inkscape commit
just app build
just app run
```

Commit changes to the `patched` branch inside `inkscape/`, then run `just app export-patches` to update `patches/`. Run
`just` to list all recipes.

## AI use

The patches and tooling were written with AI assistance. Inkscape's
[AI policy](https://gitlab.com/inkscape/inkscape/-/blob/master/AI_POLICY.md) forbids AI-generated contributions, so do
not submit any of this upstream.

## License

[GPL-2.0-or-later](LICENSE), like the Inkscape sources the patches derive from.
