{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
  };

  outputs = inputs: let
    architectures = {x86_64-linux = "x86_64"; aarch64-linux = "arm64";};
    version = "0.22.6.1";
    hashes = {
      x86_64 = "sha256-WkguPIMjiaQCO3Z9mNZxF3mqVpX7OWAUiGSocgXMM7Y=";
      arm64 = "sha256-oEaehwNGhTeTXGxs/RZ8FBNHrytXp8xbxt3G+9oWzgk=";
    };
  in
    inputs.flake-parts.lib.mkFlake {inherit inputs;} {
      systems = builtins.attrNames architectures;
      flake.homeModules.helium = import ./modules/home-manager.nix {inherit (inputs) self;};
      flake.nixosModules.helium = import ./modules/nixos.nix {inherit (inputs) self;};
      perSystem = {system, ...}: let
        pkgs = import inputs.nixpkgs {inherit system; config.allowUnfree = true;};
        arch = architectures.${system};
        helium = pkgs.callPackage ./modules/package.nix {
          inherit version;
          widevineCdm = pkgs.widevine-cdm;
          src = pkgs.fetchurl {
            url = "https://github.com/imputnet/helium-linux/releases/download/${version}/helium-${version}-${arch}_linux.tar.xz";
            hash = hashes.${arch};
          };
        };
        app = {type = "app"; program = "${helium}/bin/helium";};
      in {
        packages = {inherit helium; default = helium;};
        apps = {helium = app; default = app;};
        devShells.default = pkgs.mkShell {packages = [helium];};
      };
    };
}
