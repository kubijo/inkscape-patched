{
  lib,
  adwaita-icon-theme,
  dconf,
  gsettings-desktop-schemas,
  gtk4,
  hicolor-icon-theme,
  libdrm,
  libgbm,
  librsvg,
  mesa,
  pythonEnv,
  wayland,
  writeShellApplication,
  withMesa ? true,
}:
let
  schemas = pkg: "${pkg}/share/gsettings-schemas/${pkg.name}";

  # Hardware drivers only; lavapipe would turn
  # a missing GPU into silent software rendering.
  vulkanDrivers = map (name: "${mesa}/share/vulkan/icd.d/${name}_icd.x86_64.json") [
    "radeon"
    "intel"
    "intel_hasvk"
    "nouveau"
  ];
in
# Runs an Inkscape binary (first argument) with its
# GTK runtime taken from nix instead of the host.
writeShellApplication {
  name = "inkscape-run";
  text = ''
    prefix=$(dirname "$(dirname "$(realpath "$1")")")

    # NVIDIA's userspace must match the host's kernel module,
    # so it is the one piece taken from the host.
    #
    # Only its own libraries go on the search path;
    # their other dependencies come from nix.
    if [[ -r /proc/driver/nvidia/version ]]; then
      host_lib=
      for dir in /usr/lib/x86_64-linux-gnu /usr/lib64 /usr/lib; do
        if [[ -e $dir/libEGL_nvidia.so.0 ]]; then
          host_lib=$dir
          break
        fi
      done
      if [[ -z $host_lib ]]; then
        echo "inkscape-run: the NVIDIA kernel module is loaded, but libEGL_nvidia.so.0 is not installed" >&2
        exit 1
      fi

      drivers=$(mktemp -d -p "''${XDG_RUNTIME_DIR:-''${TMPDIR:-/tmp}}" inkscape-run.XXXXXX)
      ln -s "$host_lib"/libEGL_nvidia.so* "$host_lib"/libGLX_nvidia.so* "$host_lib"/libnvidia-*.so* "$drivers"/

      export LD_LIBRARY_PATH="$drivers:${
        lib.makeLibraryPath [
          libdrm
          libgbm
          wayland
        ]
      }"
      export __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/10_nvidia.json
      export __GLX_VENDOR_LIBRARY_NAME=nvidia
      export GBM_BACKENDS_PATH=$host_lib/gbm
      export VK_DRIVER_FILES=/usr/share/vulkan/icd.d/nvidia_icd.json
    else
    ${
      if withMesa then
        ''
          # Mesa is not tied to the kernel driver's version,
          # so the store copy works on any host.
          export __EGL_VENDOR_LIBRARY_FILENAMES=${mesa}/share/glvnd/egl_vendor.d/50_mesa.json
          export __GLX_VENDOR_LIBRARY_NAME=mesa
          export LIBGL_DRIVERS_PATH=${mesa}/lib/dri
          export GBM_BACKENDS_PATH=${mesa}/lib/gbm
          export VK_DRIVER_FILES=${lib.concatStringsSep ":" vulkanDrivers}
        ''
      else
        ''
          # No GL drivers are bundled, so GTK renders in software.
          export GDK_DISABLE=gl,vulkan
        ''
    }
    fi

    export GDK_PIXBUF_MODULE_FILE=${librsvg}/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache
    export GIO_EXTRA_MODULES=${dconf.lib}/lib/gio/modules
    export XDG_DATA_DIRS="$prefix/share:${
      lib.concatStringsSep ":" [
        (schemas gtk4)
        (schemas gsettings-desktop-schemas)
        "${adwaita-icon-theme}/share"
        "${hicolor-icon-theme}/share"
      ]
    }"

    # Extensions run `python3` from PATH,
    # where the package's wrapper puts this env too.
    export PATH="${pythonEnv}/bin:$PATH"

    exec "$@"
  '';
}
