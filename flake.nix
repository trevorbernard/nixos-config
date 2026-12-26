{
  description = "System configurations";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    termcopy = {
      url = "github:trevorbernard/termcopy/v0.3.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    tumbler = {
      url = "github:trevorbernard/tumbler/v0.1.3";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    rex-markdown = {
      url = "github:trevorbernard/rex-markdown";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hunk = {
      url = "github:modem-dev/hunk/v0.25.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    claude-code-overlay = {
      url = "github:ryoppippi/claude-code-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    tuicr = {
      url = "github:agavra/tuicr/v0.29.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    bombadil = {
      url = "github:antithesishq/bombadil/v0.8.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Pre-release: pkgs.superlogical.com needs the token in /etc/nix/netrc
    # (machine pkgs.superlogical.com login rex password TOKEN). stable has no
    # release yet, so track preview.
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/preview.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    deuces.url = "git+ssh://git@github.com/trevorbernard/deuces";

    # Prebuilt nix-index database for comma and the command-not-found hook.
    # Regenerated weekly upstream with no release tags, so it tracks the
    # default branch.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nix-darwin,
      termcopy,
      tumbler,
      rex-markdown,
      hunk,
      claude-code-overlay,
      tuicr,
      bombadil,
      rex,
      deuces,
      nix-index-database,
      ...
    }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-darwin"
      ];
      # Unfree packages reachable from the `packages` output. Kept as an
      # explicit allowlist rather than `allowUnfree = true` so this entry point
      # matches the host-side policy in modules/shared/unfree.nix.
      unfreePackages = [
        "pencil-cli"
        "sonarqube-cli"
      ];

      pkgsFor =
        system:
        import nixpkgs {
          inherit system;
          overlays = [ self.overlays.default ];
          config.allowUnfreePredicate = pkg: builtins.elem (nixpkgs.lib.getName pkg) unfreePackages;
        };

      forEachSystem = f: nixpkgs.lib.genAttrs supportedSystems (system: f (pkgsFor system));
    in
    {
      # Single source of truth for every package this flake adds to nixpkgs, so
      # hosts and the `packages` output can never define one differently.
      overlays.default = nixpkgs.lib.composeManyExtensions [
        claude-code-overlay.overlays.default
        (final: _: {
          termcopy = termcopy.packages.${final.stdenv.hostPlatform.system}.default;
          tumbler = tumbler.packages.${final.stdenv.hostPlatform.system}.default;
          rex-markdown = rex-markdown.packages.${final.stdenv.hostPlatform.system}.default;
          hunk = hunk.packages.${final.stdenv.hostPlatform.system}.default;
          tuicr = tuicr.packages.${final.stdenv.hostPlatform.system}.default;
          # bombadil's Cargo.lock pins wasm-bindgen 0.2.121 and trunk refuses any
          # other CLI version; nixpkgs' default wasm-bindgen-cli is newer. Bump
          # the attr alongside the bombadil tag.
          bombadil = bombadil.packages.${final.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
            nativeBuildInputs = map (
              p: if nixpkgs.lib.getName p == "wasm-bindgen-cli" then final.wasm-bindgen-cli_0_2_121 else p
            ) old.nativeBuildInputs;
          });
        })
        (final: _: {
          cli-microsoft365 = final.callPackage ./pkgs/cli-microsoft365 { };
          fabric-cli = final.callPackage ./pkgs/fabric-cli { };
          graphify = final.callPackage ./pkgs/graphify { };
          knip = final.callPackage ./pkgs/knip { };
          openspec = final.callPackage ./pkgs/openspec { };
          pencil-cli = final.callPackage ./pkgs/pencil-cli { };
          secretspec = final.callPackage ./pkgs/secretspec { };
          sonarqube-cli = final.callPackage ./pkgs/sonarqube-cli { };
        })
      ];

      nixosConfigurations.knowhere = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit self; };
        modules = [
          { nixpkgs.overlays = [ self.overlays.default ]; }
          rex.nixosModules.default
          deuces.nixosModules.default
          nix-index-database.nixosModules.default
          ./hosts/knowhere/default.nix
        ];
      };

      darwinConfigurations.aypa = nix-darwin.lib.darwinSystem {
        specialArgs = { inherit self; };
        modules = [
          { nixpkgs.overlays = [ self.overlays.default ]; }
          ./hosts/aypa/default.nix
        ];
      };

      darwinConfigurations.macbook = nix-darwin.lib.darwinSystem {
        specialArgs = { inherit self; };
        modules = [
          { nixpkgs.overlays = [ self.overlays.default ]; }
          ./hosts/macbook/default.nix
        ];
      };

      # pencil-cli and sonarqube-cli are macOS-only binaries, so they are absent
      # on Linux rather than present-and-unbuildable.
      packages = forEachSystem (
        pkgs:
        {
          inherit (pkgs)
            cli-microsoft365
            fabric-cli
            graphify
            knip
            openspec
            secretspec
            ;
        }
        // nixpkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
          inherit (pkgs) pencil-cli sonarqube-cli;
        }
      );

      checks = forEachSystem (
        pkgs:
        let
          inherit (pkgs.stdenv.hostPlatform) system;
          toplevels =
            nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
              knowhere = self.nixosConfigurations.knowhere.config.system.build.toplevel;
            }
            // nixpkgs.lib.optionalAttrs (system == "aarch64-darwin") {
              aypa = self.darwinConfigurations.aypa.config.system.build.toplevel;
              macbook = self.darwinConfigurations.macbook.config.system.build.toplevel;
            };
        in
        toplevels
        // self.packages.${system}
        // {
          # Files are passed individually because nixfmt has deprecated
          # directory arguments.
          formatting = pkgs.runCommandLocal "check-formatting" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
            find ${self} -name '*.nix' -exec nixfmt --check {} +
            touch $out
          '';
        }
      );

      # nixfmt-tree (treefmt) rather than bare nixfmt: it walks the tree, so
      # `nix fmt` with no arguments works instead of erroring on stdin.
      formatter = forEachSystem (pkgs: pkgs.nixfmt-tree);
    };
}
