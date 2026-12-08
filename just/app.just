import 'common.just'

set working-directory := '..'

build_dir := root / "build"

# Bump the pinned upstream commit to latest master, then re-apply the patch series
update:
    {{ nix_dev }} inkscape-patches guard
    nix flake update inkscape-src
    {{ nix_dev }} inkscape-patches apply

# Reset inkscape/ to the pinned upstream commit on a `patched` branch and apply patches/*.patch
apply:
    {{ nix_dev }} inkscape-patches apply

# Rewrite patches/*.patch from the commits on `patched` above the pinned upstream commit
export-patches:
    {{ nix_dev }} inkscape-patches export

# Configure the incremental dev build in ./build (extra args go to cmake)
configure *args:
    {{ nix_dev }} inkscape-configure {{ args }}

# Incremental build and install into ./build/install_dir
build:
    [ -f '{{ build_dir }}/build.ninja' ] || just --justfile {{ source_file() }} configure
    {{ nix_dev }} ninja -C '{{ build_dir }}' install

# Build and run the unit tests, with nothing from the host PATH reachable
test: build
    nix develop --ignore-environment --keep HOME --keep TERM . --command inkscape-test

# Run the dev build
run *args:
    {{ nix_dev }} inkscape-run '{{ build_dir }}/install_dir/bin/inkscape' {{ args }}

# Run the dev build headless under gdb, with a backtrace per GLib/GTK log message (-s SECONDS, -x GDB_SCRIPT, -b BINARY, -- INKSCAPE_ARGS)
[positional-arguments]
headless-gdb *args: build
    {{ nix_dev }} inkscape-headless-gdb -b '{{ build_dir }}/install_dir/bin/inkscape' "$@"

# Hermetic build of the pinned upstream commit plus patches/*.patch into ./result
package:
    {{ nix_dev }} inkscape-patches tracked
    {{ nix_dev }} nom build

# Single-file AppImage of the hermetic package into ./result-appimage (--zstd: smaller file; --no-mesa: no bundled GL, so GPU only with host NVIDIA)
[arg("nomesa", long="no-mesa", value="-nomesa")]
[arg("zstd", long, value="-zstd")]
appimage zstd="" nomesa="":
    {{ nix_dev }} inkscape-patches tracked
    {{ nix_dev }} nom build .#appimage{{ zstd }}{{ nomesa }} --out-link result-appimage
