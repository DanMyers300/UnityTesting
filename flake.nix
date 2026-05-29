{
  description = "Unity game development environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfreePredicate = pkg: builtins.elem (nixpkgs.lib.getName pkg) [
            "unityhub"
            "corefonts"
          ];
        };

        # Libraries the Unity Editor binary needs at runtime.
        # buildFHSEnv makes these visible at the paths Unity expects.
        unityRuntimeLibs = p: with p; [
          # Core C/C++ runtime
          glibc
          stdenv.cc.cc.lib
          zlib
          openssl
          curl
          libgcc.lib

          # Graphics
          libGL
          libGLU
          mesa

          # X11 / input
          libx11
          libxcursor
          libxrandr
          libxi
          libxext
          libxfixes
          libxrender
          libxinerama
          libxxf86vm
          libxscrnsaver

          # Wayland (Unity 2022+ can use it)
          wayland
          wayland-protocols

          # GTK / accessibility
          gtk3
          glib
          gdk-pixbuf
          pango
          cairo
          atk
          at-spi2-atk
          at-spi2-core
          harfbuzz

          # Audio
          alsa-lib
          libpulseaudio

          # Misc system libs Unity links against
          dbus
          nspr
          nss
          cups
          expat
          libuuid

          # .NET runtime (Unity scripting backend)
          dotnet-sdk_8
        ];

        # IL2CPP needs a full C++ toolchain available inside the FHS env
        il2cppTools = p: with p; [
          clang
          binutils
          cmake
          pkg-config
          ninja
        ];

        # FHS wrapper: launches Unity Hub by default, or whatever you pass as args.
        # Use this when Unity Hub itself or the editor fails due to missing libs.
        unityFHSEnv = pkgs.buildFHSEnv {
          name = "unity-fhs";
          targetPkgs = p: (unityRuntimeLibs p) ++ (il2cppTools p);
          # Pass through to whatever binary the caller wants
          runScript = "bash";
          extraOutputsToInstall = [ "dev" ];
        };

        # Convenience wrapper that drops straight into Unity Hub
        unityHubWrapped = pkgs.writeShellScriptBin "unityhub-fhs" ''
          exec ${unityFHSEnv}/bin/unity-fhs -c "exec ${pkgs.unityhub}/bin/unityhub \"$@\""
        '';

      in
      {
        # `nix develop` — use this for day-to-day work.
        # On a standard Linux distro (Ubuntu, Fedora) unityhub works directly;
        # on NixOS use unityhub-fhs or the unity-fhs app below instead.
        devShells.default = pkgs.mkShell {
          name = "unity-dev";

          packages = with pkgs; [
            unityhub          # Unity Hub launcher
            dotnet-sdk_8      # C# SDK (editor scripting + LSP)
            mono              # Mono runtime fallback
            clang             # IL2CPP builds
            cmake
            pkg-config
            ninja
            unityHubWrapped   # FHS-wrapped Hub for NixOS
          ];

          shellHook = ''
            echo ""
            echo "  Unity dev shell"
            echo "  ── standard Linux:  unityhub"
            echo "  ── NixOS:           unityhub-fhs"
            echo "  ── raw FHS shell:   nix run .#unity-fhs"
            echo ""
          '';
        };

        # `nix run .#unity-fhs` — drops into an FHS shell where you can run
        # the editor binary directly:
        #   ~/Unity/Hub/Editor/6000.x.x/Editor/Unity
        apps.unity-fhs = {
          type = "app";
          program = "${unityFHSEnv}/bin/unity-fhs";
        };

        # `nix run .#unityhub` — FHS-wrapped Unity Hub shortcut
        apps.unityhub = {
          type = "app";
          program = "${unityHubWrapped}/bin/unityhub-fhs";
        };
      }
    );
}
