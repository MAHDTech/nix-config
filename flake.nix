{
  description = "NixOS and Home Manager configuration";

  nixConfig = {
    extra-substituters = ''
      https://nix-cache.slopageddon.app?priority=10
      https://nix-cache.slopageddon.app/devenv?priority=10
      https://nix-cache.slopageddon.app/tars-cloud?priority=10
      https://nix-cache.slopageddon.app/bingamon-lab?priority=10
      https://nix-cache.slopageddon.app/bingamon-lab-tf-modules?priority=10
      https://nix-cache.slopageddon.app/mahdtech?priority=10
      https://nix-cache.slopageddon.app/salt-labs?priority=10
      https://nix-cache.slopageddon.app/herdr?priority=10
      https://nix-cache.slopageddon.app/cosmic?priority=10
      https://cache.nixos.org
      https://cosmic.cachix.org
      https://devenv.cachix.org
      https://tars-cloud.cachix.org
      https://bingamon-lab.cachix.org
      https://bingamon-lab-tf-modules.cachix.org
      https://mahdtech.cachix.org
      https://salt-labs.cachix.org
      https://herdr.cachix.org
    '';
    extra-trusted-public-keys = "
      cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=
      cosmic.cachix.org-1:Dya9IyXD4xdBehWjrkPv6rtxpmMdRel02smYzA85dPE=
      devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw=
      nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=
      tars-cloud.cachix.org-1:LYeXk9Ur0sYmP7uid5iwm3uqwBzwr93EyEdccoPxu7A=
      bingamon-lab.cachix.org-1:an+S3U4koN/ka4SUeKGuqR+wxLbCBe+0wF9ThdvqBtw=
      bingamon-lab-tf-modules.cachix.org-1:QEPNsUVgYDLYFYzKL6HD6SgbQ808yWcBdQ/Rcne1l9o=
      mahdtech.cachix.org-1:LtqGFUwyvUqRrl+LijURnBwkwQLwRO52dbDfrYkjWTg=
      salt-labs.cachix.org-1:4Nbwc8BQYqmH6leV8EFvOqr3ukOMDEsGXvnOfqRjamo=
      herdr.cachix.org-1:3nH7IStRsS0ASfdonA0DCRR2ZrSCeWitZ7Kwew0cR4I=
    ";
    warn-dirty = true;
    connect-timeout = 5;
    cores = 0;
    max-jobs = "auto";
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    systems.url = "github:nix-systems/default";
    rust-overlay.url = "github:oxalica/rust-overlay";
    rust-overlay.inputs = {
      nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flatpaks.url = "github:in-a-dil-emma/declarative-flatpak/latest";
    stylix.url = "github:nix-community/stylix/release-26.11";
    stylix.inputs.nixpkgs.follows = "nixpkgs";
    devenv.url = "github:cachix/devenv/main";
    devenv-nixpkgs.url = "github:cachix/devenv-nixpkgs/rolling";
    impermanence.url = "github:nix-community/impermanence/master";
    crane.url = "github:ipetkov/crane";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    opnix = {
      url = "github:brizzbuzz/opnix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    cosmic-manager = {
      url = "github:HeitorAugustoLN/cosmic-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    delta = {
      url = "github:zed-industries/delta-nix/main";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { self, ... }@inputs:
    let
      lib = inputs.nixpkgs.lib;
      mylib = import ./lib { inherit lib inputs; };
      hosts = import ./nixos/hosts { inherit mylib inputs lib; };

      forEachSystem = lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
      ];

      # Hosts whose installer output is a compatibility alias for the generic raw
      # base-qemu image; share one evaluation with installer-github-runner.
      rawQemuAliasHosts = [
        "hub"
        "mirror"
        "nix-cache"
        "s3"
      ];

      installerHosts = builtins.filter (
        host:
        let
          hostDir = lib.toLower host.name;
        in
        builtins.elem hostDir rawQemuAliasHosts
        || builtins.pathExists ./nixos/hosts/${hostDir}/installer.nix
      ) hosts.list;

      rawQemuInstaller = mylib.mkInstaller {
        system = "x86_64-linux";
        module = ./nixos/hosts/github-runner/common/installer.nix;
      };

      # Installer configurations generated dynamically
      installerConfigs =
        builtins.listToAttrs (
          map (
            host:
            let
              hostDir = lib.toLower host.name;
            in
            {
              name = "installer-${hostDir}";
              value =
                if builtins.elem hostDir rawQemuAliasHosts then
                  rawQemuInstaller
                else
                  mylib.mkInstaller {
                    inherit (host) system;
                    buildSystem = host.buildSystem or builtins.currentSystem or host.system;
                    module = ./nixos/hosts/${hostDir}/installer.nix;
                  };
            }
          ) installerHosts
        )
        // {
          base-qemu = mylib.mkInstaller {
            system = "x86_64-linux";
            module = ./nixos/hosts/base-qemu;
          };
          installer-github-runner = rawQemuInstaller;
          github-runner-image = mylib.mkInstaller {
            system = "x86_64-linux";
            module = ./nixos/hosts/github-runner/common/image.nix;
          };
        };
    in
    {
      nixosConfigurations = hosts.configs // installerConfigs;

      checks.x86_64-linux = {
        nixos-drain-services = import ./tests/nixos-drain-services.nix {
          pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
        };
        nixos-drain = import ./tests/nixos-drain.nix {
          pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
        };
        cloudflare-acme = import ./tests/cloudflare-acme.nix {
          pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
          opnixModule = inputs.opnix.nixosModules.default;
        };
        opnix-recovery = import ./tests/opnix-recovery.nix {
          pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
          opnixModule = inputs.opnix.nixosModules.default;
        };
        beszel = import ./tests/beszel.nix {
          pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
          opnixModule = inputs.opnix.nixosModules.default;
        };
        beszel-options = import ./tests/beszel-options.nix {
          pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
          opnixModule = inputs.opnix.nixosModules.default;
        };
        clamav-notify = import ./tests/clamav-notify.nix {
          pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
        };
        web-unit-tests =
          let
            pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
          in
          pkgs.runCommand "web-unit-tests"
            {
              nativeBuildInputs = [
                pkgs.python3
                pkgs.nodejs
              ];
            }
            ''
              cd ${./.}
              python3 -m unittest \
                tests/test_nix_cache_summary.py \
                tests/test_nix_cache_catalog.py \
                tests/test_mirror_summary.py \
                tests/test_upstreams_parity.py
              node tests/test_nix_cache_dashboard.js
              node tests/test_nix_cache_catalog.js
              node tests/test_mirror_dashboard.js
              touch $out
            '';
        nix-cache-web =
          let
            pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
          in
          pkgs.runCommand "nix-cache-web"
            {
              nativeBuildInputs = [
                pkgs.python3
                pkgs.nginx
              ];
            }
            ''
              cd ${./.}
              NGINX_CONFIG=${
                self.nixosConfigurations.nix-cache.config.environment.etc."nginx/nginx.conf".source
              } \
                NGINX_BIN=${pkgs.nginx}/bin/nginx \
                python3 tests/test_nix_cache.py
              touch $out
            '';
        mirror-web =
          let
            pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
          in
          pkgs.runCommand "mirror-web"
            {
              nativeBuildInputs = [
                pkgs.python3
                pkgs.caddy
                pkgs.openssl
              ];
            }
            ''
              cd ${./.}
              CADDY_CONFIG=${self.nixosConfigurations.mirror.config.services.caddy.configFile} \
                CADDY_BIN=${pkgs.caddy}/bin/caddy \
                python3 tests/test_mirror_web.py
              touch $out
            '';
      };
      homeConfigurations = forEachSystem (system: {
        ${mylib.globalUsername} = mylib.mkHome { inherit system; };
      });

      packages = forEachSystem (
        system:
        {
          devenv-up =
            if builtins ? currentSystem && system == builtins.currentSystem then
              self.devShells.${system}.default.config.procfileScript
            else
              inputs.nixpkgs.legacyPackages.${system}.hello;
        }
        // lib.optionalAttrs (system == "x86_64-linux") {
          qemu-image = self.nixosConfigurations.base-qemu.config.system.build.image;
          installer-github-runner =
            self.nixosConfigurations.installer-github-runner.config.system.build.image;
          github-runner-image = self.nixosConfigurations.github-runner-image.config.system.build.image;
        }
        // builtins.listToAttrs (
          # Only expose a host's installer under the system that actually
          # builds it, otherwise every host lands in every system's package
          # set and e.g. packages.aarch64-linux.installer-test-nixos resolves
          # to an x86_64-linux ISO.
          map (host: {
            name = "installer-${lib.toLower host.name}";
            value = self.nixosConfigurations."installer-${lib.toLower host.name}".config.system.build.image;
          }) (builtins.filter (host: (host.buildSystem or host.system) == system) installerHosts)
        )
      );

      devShells = forEachSystem (system: {
        default =
          if builtins ? currentSystem && system == builtins.currentSystem then
            inputs.devenv.lib.mkShell {
              inherit inputs;
              pkgs = inputs.nixpkgs.legacyPackages.${system};
              modules = [
                {
                  devenv.root =
                    let
                      pwd = builtins.getEnv "PWD";
                    in
                    if pwd != "" then pwd else toString ./.;
                }
                (import ./devenv/dotfiles.nix)
              ];
            }
          else
            inputs.nixpkgs.legacyPackages.${system}.mkShell {
              name = "dotfiles-cross-shell";
            };
      });
    };
}
