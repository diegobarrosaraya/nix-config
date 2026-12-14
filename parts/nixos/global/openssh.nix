{ ... }:
{
  flake.modules.nixos.global-openssh = { outputs, lib, config, pkgs, ... }:
let
  hosts = lib.filterAttrs (name: _: builtins.pathExists ../../../hosts/${name}/ssh_host_ed25519_key.pub) outputs.nixosConfigurations;
  hostname = config.networking.hostName;
  prefix = "";
  pubKey = host: builtins.toPath (../../../hosts/${host}/ssh_host_ed25519_key.pub);

  authorizedKeys = (import ../../_ssh-keys.nix).authorized;
in {
  services.openssh = {
    enable = true;

    settings.PasswordAuthentication = false;
    settings.PubkeyAuthentication = true;
    settings.PermitRootLogin = lib.mkForce "prohibit-password";

    # Login shell is nushell, which rejects POSIX one-liners such as
    # `command -v herdr` (the Herdr iOS app runs one and reports "not installed").
    # Run SSH commands through bash, keep nushell for interactive logins.
    # SFTP still works: its subsystem is a real sftp-server binary, which bash runs.
    # Match goes last: every line after it belongs to the match.
    extraConfig = ''
      StreamLocalBindUnlink yes

      Match User diego
        ForceCommand ${pkgs.writeShellScript "ssh-force-command" ''
          if [ -n "$SSH_ORIGINAL_COMMAND" ]; then
            exec ${pkgs.bash}/bin/bash -c "$SSH_ORIGINAL_COMMAND"
          fi
          exec ${pkgs.nushell}/bin/nu -l
        ''}
    '';

    settings.GatewayPorts = "clientspecified";

    hostKeys = [{
      path = "${prefix}/etc/ssh/ssh_host_ed25519_key";
      type = "ed25519";
    }];
  };

  users.users.root.openssh.authorizedKeys.keys = authorizedKeys;

  programs.ssh = {

    knownHosts = {};
  };

  security.pam.sshAgentAuth.enable = true;
};
}
