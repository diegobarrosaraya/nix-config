{ config, inputs, ... }:
{
  flake.deploy.nodes.cobalto = {
    hostname = "cobalto";
    fastConnection = false;
    remoteBuild = true;
    magicRollback = false;
    autoRollback = false;
    profiles.system = {
      sshUser = "root";
      path = inputs.deploy-rs.lib.x86_64-linux.activate.nixos config.flake.nixosConfigurations.cobalto;
      user = "root";
    };
  };

  # Builds on the Mac (Linux cannot build aarch64-darwin). Root SSH is off on
  # macOS, so it logs in as diego; sudo for diego needs no password there
  # (parts/darwin/lazulita.nix).
  flake.deploy.nodes.lazulita = {
    hostname = "lazulita";
    remoteBuild = true;
    magicRollback = false;
    autoRollback = false;
    profiles.system = {
      sshUser = "diego";
      path = inputs.deploy-rs.lib.aarch64-darwin.activate.darwin config.flake.darwinConfigurations.lazulita;
      user = "root";
    };
  };
}
