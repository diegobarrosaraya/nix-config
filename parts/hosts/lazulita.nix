{ config, inputs, ... }:
{
  flake.darwinConfigurations.lazulita = inputs.nix-darwin.lib.darwinSystem {
    pkgs = config.flake.legacyPackages.aarch64-darwin;
    modules = [ config.flake.modules.darwin.lazulita ];
    specialArgs = {
      inherit inputs;
      customPkgs = config.flake.packages.aarch64-darwin;
    };
  };
}
