{
  description = "ZeroClaw - Lightweight AI assistant (Nix deployment)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # ZeroClaw source - update with: nix flake update zeroclaw-src
    zeroclaw-src = {
      url = "github:openagen/zeroclaw";
      flake = false;  # Just fetch the source, don't use their flake
    };

    # Rust toolchain (ZeroClaw requires 1.87+)
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    flake-utils.url = "github:numtide/flake-utils";

    # Secrets management (optional, for production)
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, zeroclaw-src, rust-overlay, flake-utils, agenix, ... }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        overlays = [ (import rust-overlay) ];
        pkgs = import nixpkgs {
          inherit system overlays;
        };

        # Use latest stable Rust (must be >= 1.87)
        rustToolchain = pkgs.rust-bin.stable.latest.default;

        # Build ZeroClaw from source
        zeroclaw = pkgs.rustPlatform.buildRustPackage {
          pname = "zeroclaw";
          version = "0.1.0";

          src = zeroclaw-src;

          cargoLock = {
            lockFile = "${zeroclaw-src}/Cargo.lock";
            # If there are git dependencies, add outputHashes here:
            # outputHashes = {
            #   "some-crate-0.1.0" = "sha256-...";
            # };
          };

          nativeBuildInputs = with pkgs; [
            pkg-config
            rustToolchain
          ];

          buildInputs = with pkgs; [
            openssl
            sqlite
          ] ++ lib.optionals stdenv.isLinux [
            # Linux-specific dependencies
          ] ++ lib.optionals stdenv.isDarwin [
            darwin.apple_sdk.frameworks.Security
            darwin.apple_sdk.frameworks.SystemConfiguration
          ];

          # Build features (add "channel-matrix", etc. if needed)
          buildFeatures = [ ];

          CARGO_BUILD_JOBS = "4";
          doCheck = false;

          meta = with pkgs.lib; {
            description = "Fast, small, and fully autonomous AI assistant";
            homepage = "https://zeroclaw.org";
            license = licenses.asl20;
            mainProgram = "zeroclaw";
          };
        };

      in {
        packages = {
          inherit zeroclaw;
          default = zeroclaw;
        };

        # Development shell
        devShells.default = pkgs.mkShell {
          packages = with pkgs; [
            rustToolchain
            rust-analyzer
            pkg-config
            openssl
            sqlite
            # Secrets management tools
            agenix.packages.${system}.default
          ];

          RUST_SRC_PATH = "${rustToolchain}/lib/rustlib/src/rust/library";
        };

        # Quick test: nix run .#zeroclaw -- --version
        apps.default = {
          type = "app";
          program = "${zeroclaw}/bin/zeroclaw";
          meta.description = "Run ZeroClaw";
        };
      }
    ) // {
      # NixOS module (system-independent)
      nixosModules = {
        default = self.nixosModules.zeroclaw;
        zeroclaw = import ./nix/module.nix self;
      };

      # NixOS container configuration (without agenix - for development)
      nixosConfigurations.zeroclaw-container = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          self.nixosModules.zeroclaw
          ./nix/container.nix
        ];
      };

      # NixOS container with agenix (for production)
      nixosConfigurations.zeroclaw-container-prod = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          agenix.nixosModules.default
          self.nixosModules.zeroclaw
          ./nix/container.nix
          # Production overrides would go here or in a separate file
        ];
      };

      # Overlay for use in other flakes
      overlays.default = final: prev: {
        zeroclaw = self.packages.${final.system}.zeroclaw;
      };
    };
}
