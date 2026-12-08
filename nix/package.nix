{
  lib,
  stdenv,
  src,
  version,
  patches,
  revisionHash,
  revisionDate,
  cmakeFlags,
  testEnv,
  bc,
  boehmgc,
  boost,
  cairo,
  cairomm_1_16,
  cmake,
  double-conversion,
  fontconfig,
  gdk-pixbuf,
  gettext,
  glib,
  glibmm_2_68,
  graphene,
  graphicsmagick,
  gsl,
  gtest,
  gtk4,
  gtkmm4,
  gtksourceview5,
  harfbuzz,
  icu,
  imagemagick,
  lcms2,
  libcdr,
  libepoxy,
  libjpeg,
  libpng,
  librevenge,
  librsvg,
  libsigcxx_3_0,
  libspelling,
  libsysprof-capture,
  libvisio,
  libwpd,
  libwpg,
  libxdmcp,
  libxml2,
  libxslt,
  ninja,
  pango,
  pangomm_2_48,
  pcre2,
  perl,
  pkg-config,
  poppler,
  potrace,
  python3,
  readline,
  util-linux,
  wrapGAppsHook4,
  zlib,
}:
let
  # Interpreter for share/extensions; package list from the nixpkgs inkscape derivation.
  pythonEnv = python3.withPackages (
    ps: with ps; [
      appdirs
      beautifulsoup4
      cachecontrol
      cssselect
      filelock
      inkex
      lxml
      numpy
      packaging
      pillow
      pygobject3
      pyparsing
      pyserial
      requests
      scour
      tinycss2
      zstandard
    ]
  );
in
stdenv.mkDerivation {
  pname = "inkscape";
  inherit
    version
    src
    patches
    cmakeFlags
    ;
  strictDeps = true;

  # CMakeScripts/inkscape-version.cmake only learns the revision from a .git directory, which the source input lacks.
  postPatch = ''
    patchShebangs share/extensions share/templates man/fix-roff-punct
    substituteInPlace CMakeScripts/inkscape-version.cmake --replace-fail \
      'set(INKSCAPE_REVISION "unknown")' \
      'set(INKSCAPE_REVISION "${revisionHash}, ${revisionDate}")
    set(INKSCAPE_REVISION_DATE "${revisionDate}")'
  '';

  nativeBuildInputs = [
    cmake
    ninja
    pkg-config
    gettext
    glib
    gdk-pixbuf
    perl
    pythonEnv
    wrapGAppsHook4
  ];

  buildInputs = [
    boehmgc
    boost
    cairo
    cairomm_1_16
    double-conversion
    fontconfig
    gdk-pixbuf
    glib
    glibmm_2_68
    graphene
    graphicsmagick
    gsl
    gtk4
    gtkmm4
    gtksourceview5
    harfbuzz
    icu
    lcms2
    libcdr
    libepoxy
    libjpeg
    libpng
    librevenge
    librsvg
    libsigcxx_3_0
    libspelling
    libsysprof-capture
    libvisio
    libwpd
    libwpg
    libxdmcp
    libxml2
    libxslt
    pango
    pangomm_2_48
    pcre2
    poppler
    potrace
    readline
    util-linux
    zlib
  ];

  # The same test toolchain upstream CI installs (inkscape-ci-docker's install_dependencies.sh).
  # It has no LibreOffice, so ImageMagick cannot rasterize EMF and check_output.sh skips those comparisons.
  doCheck = true;
  checkTarget = "check";
  # Serial like upstream CI: several CLI tests write the same output file,
  # e.g. the *_export-use-hints tests all export testcases/export_hints_rectangle.png.
  enableParallelChecking = false;
  checkInputs = [ gtest ];
  nativeCheckInputs = [
    bc
    imagemagick
  ];
  preCheck = ''
    export HOME=$TMPDIR
    ${testEnv}
  '';

  # The bundled lib2geom also installs its development files, and its 2geom.pc
  # joins `${prefix}/@CMAKE_INSTALL_LIBDIR@`, which breaks on nixpkgs' absolute libdir (NixOS/nixpkgs#144170).
  # Nothing consumes them from this package.
  postInstall = ''
    rm -r $out/lib/pkgconfig/2geom.pc $out/lib/cmake/2Geom $out/include/2geom-*
    rmdir --ignore-fail-on-non-empty $out/lib/pkgconfig $out/lib/cmake $out/include
  '';

  # src/extension/implementation/script.cpp looks the extension interpreter up as `python3` on PATH.
  preFixup = ''
    gappsWrapperArgs+=(--prefix PATH : ${pythonEnv}/bin)
  '';

  passthru = { inherit pythonEnv; };

  meta = {
    mainProgram = "inkscape";
    license = lib.licenses.gpl3Plus;
  };
}
