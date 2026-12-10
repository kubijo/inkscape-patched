{
  description = "Inkscape master with a local patch series";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nix-tools.url = "github:kubijo/nix-tools";
    pyproject-nix.follows = "nix-tools/pyproject-nix";
    uv2nix.follows = "nix-tools/uv2nix";
    pyproject-build-systems.follows = "nix-tools/pyproject-build-systems";
    nix-appimage.url = "github:ralismark/nix-appimage";
    # `just app apply` checks out this locked rev in ./inkscape, so both builds share one upstream commit.
    inkscape-src = {
      url = "git+https://gitlab.com/inkscape/inkscape?submodules=1&shallow=1";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nix-tools,
      pyproject-nix,
      uv2nix,
      pyproject-build-systems,
      nix-appimage,
      inkscape-src,
    }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      inherit (pkgs) lib;

      # ImageMagick 7 fails the `ImageMagick++<=7` check; GraphicsMagick covers the same features.
      cmakeFlags = [ "-DWITH_IMAGE_MAGICK=OFF" ];
      # Shared by the package's check phase and the dev `inkscape-test`.
      testEnv = lib.concatLines (
        lib.mapAttrsToList (name: value: "export ${name}=${lib.escapeShellArg value}") {
          # Upstream CI installs fonts-dejavu for the test suite.
          FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.dejavu_fonts ]; };
          CTEST_OUTPUT_ON_FAILURE = "1";
        }
        # test_uri's GetMimeType needs the MIME database, which upstream CI's Debian image ships.
        ++ [ "export XDG_DATA_DIRS=${pkgs.shared-mime-info}/share\${XDG_DATA_DIRS:+:$XDG_DATA_DIRS}" ]
      );

      date = inkscape-src.lastModifiedDate;
      inkscape = pkgs.callPackage ./nix/package.nix {
        src = inkscape-src;
        version = "1.5-dev-${inkscape-src.shortRev}";
        revisionHash = builtins.substring 0 10 inkscape-src.rev;
        revisionDate = "${builtins.substring 0 4 date}-${builtins.substring 4 2 date}-${builtins.substring 6 2 date}";
        patches = lib.optionals (builtins.pathExists ./patches) (
          map (name: ./patches + "/${name}") (
            lib.sort lib.lessThan (
              lib.filter (lib.hasSuffix ".patch") (lib.attrNames (builtins.readDir ./patches))
            )
          )
        );
        inherit cmakeFlags testEnv;
        harfbuzz = pkgs.harfbuzz.override { withCairo = true; };
      };

      python = pkgs.python315;
      pythonEnvs = pkgs.callPackage ./nix/python.nix {
        inherit
          python
          pyproject-nix
          uv2nix
          pyproject-build-systems
          ;
      };

      tools = {
        inkscape-patches = pkgs.callPackage ./nix/inkscape-patches.nix { python = pythonEnvs.runtime; };
        inkscape-configure = pkgs.callPackage ./nix/inkscape-configure.nix { inherit cmakeFlags; };
        inkscape-run = pkgs.callPackage ./nix/inkscape-run.nix { inherit (inkscape) pythonEnv; };
        inkscape-headless-gdb = pkgs.callPackage ./nix/inkscape-headless-gdb.nix {
          inherit (tools) inkscape-run;
        };
        inkscape-test = pkgs.callPackage ./nix/inkscape-test.nix {
          inherit testEnv;
          inherit (inkscape) pythonEnv;
        };
      };

      toolPkgs = nix-tools.lib.toolPkgsFor system;
      uvLockCheck = pkgs.writeShellApplication {
        name = "uv-lock-check";
        runtimeInputs = [ pkgs.uv ];
        text = ''
          uv lock --check --offline --no-cache --python ${lib.getExe python}
        '';
      };
      patchesTests = pkgs.writeShellApplication {
        name = "patches-tests";
        runtimeInputs = [
          pkgs.git
          pythonEnvs.dev
        ];
        # Lint runs this in the working tree, which must stay free of bytecode and pytest's cache.
        text = ''
          PYTHONDONTWRITEBYTECODE=1 pytest -p no:cacheprovider tools
        '';
      };

      project = nix-tools.lib.configure {
        inherit system;
        src = self;
        exclude = [ "inkscape/**" ];
        unexclude = [
          ".gitmodules"
          ".gitignore"
        ];
        format = {
          exclude = [
            ".gitmodules"
            "LICENSE"
          ];
          python.configFile = ./pyproject.toml;
          whitespace.includes = [ ".gitignore" ];
        };
        lint = {
          python.configFile = ./pyproject.toml;
          basedpyright.projects.tools = {
            configFile = "pyproject.toml";
            python = pythonEnvs.dev;
          };
          deptry.projects.tools.sourceRoots = [ "tools" ];
          whitespace.includes = [ "*" ];
          links = true;
          extraCheckers = {
            # Parses the file and resolves its variables, imports and modules.
            just = {
              command = lib.getExe toolPkgs.just;
              options = [
                "--summary"
                "--justfile"
              ];
              includes = [
                "justfile"
                "*.just"
              ];
            };
            gitmodules = {
              command = lib.getExe toolPkgs.git;
              options = [
                "config"
                "--list"
                "--file"
              ];
              includes = [ ".gitmodules" ];
            };
          };
          extraProjectCheckers = {
            uv-lock.command = lib.getExe uvLockCheck;
            patches-tests.command = lib.getExe patchesTests;
          };
        };
        coverage = {
          required = [
            "format"
            "lint"
            "tests"
          ];
          checkerKinds = {
            just = "syntax";
            gitmodules = "syntax";
          };
          projectChecks = {
            "lint:uv-lock" = {
              includes = [
                "pyproject.toml"
                "uv.lock"
              ];
              kind = "semantic";
              description = "uv verifies offline that uv.lock satisfies pyproject.toml";
            };
            "lint:basedpyright-tools" = {
              includes = [ "tools/**/*.py" ];
              kind = "semantic";
              description = "basedpyright type-checks tools/ against the dev Python env";
            };
            "lint:deptry-tools" = {
              includes = [ "tools/**/*.py" ];
              kind = "semantic";
              description = "deptry matches tools/ imports against the pyproject.toml dependencies";
            };
            "lint:patches-tests" = {
              includes = [ "tools/**/*.py" ];
              kind = "test";
              description = "pytest runs the patch-series tool's tests";
            };
          };
          exceptions = [
            {
              includes = [ "flake.lock" ];
              reason = "Generated by nix, which validates it on every evaluation";
            }
            {
              includes = [
                "uv.lock"
                ".gitmodules"
              ];
              stages = [ "format" ];
              reason = "Generated by uv and git submodule respectively";
            }
            {
              includes = [ ".gitignore" ];
              stages = [ "lint" ];
              reason = "Every line is a valid pattern, so there is no syntax to check";
            }
            {
              includes = [ "CLAUDE.md" ];
              reason = "Symlink to AGENTS.md, which is formatted and linted";
            }
            {
              includes = [ "LICENSE" ];
              reason = "Verbatim GPL text";
            }
            {
              includes = [ "*" ];
              exclude = [
                "tools/**/*.py"
                "patches/*.patch"
              ];
              stages = [ "tests" ];
              reason = "Declarative config, docs and recipe dispatch, with no unit-test surface";
            }
            {
              includes = [ "patches/*.patch" ];
              reason = "Byte-exact git format-patch output; applied and tested by the package build";
            }
          ];
        };
      };

      # The appimage recipe builds `appimage[-zstd][-nomesa]` from its flags.
      appimage = pkgs.callPackage ./nix/inkscape-appimage.nix {
        inherit inkscape;
        inherit (tools) inkscape-run;
        inherit (nix-appimage.lib.${system}) mkAppImage;
      };
      appimage-nomesa = appimage.override {
        inkscape-run = tools.inkscape-run.override { withMesa = false; };
      };
    in
    {
      packages.${system} = tools // {
        default = inkscape;
        inherit appimage appimage-nomesa;
        appimage-zstd = appimage.override { zstdCompression = true; };
        appimage-zstd-nomesa = appimage-nomesa.override { zstdCompression = true; };
      };

      formatter.${system} = project.formatter;
      # The package's check phase runs the upstream test suite.
      checks.${system} = project.checks // {
        inherit inkscape;
      };
      apps.${system} = project.apps;

      devShells.${system}.default = pkgs.mkShell {
        inputsFrom = [ inkscape ];
        packages =
          project.packages
          ++ (lib.attrValues tools)
          ++ [ pythonEnvs.dev ]
          ++ (with pkgs; [
            clang-tools
            gdb
            just
            mold
            nix-output-monitor
            uv
          ]);
        env = {
          UV_NO_SYNC = "1";
          UV_PYTHON = "${pythonEnvs.dev}/bin/python";
          UV_PYTHON_DOWNLOADS = "never";
        };
      };
    };
}
