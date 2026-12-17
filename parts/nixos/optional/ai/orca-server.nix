{ ... }:
{
  flake.modules.nixos.ai-orca-server =
{ config, lib, customPkgs, ... }:

let
  cfg = config.services.orca-server;
in
{
  # Headless Orca that rubi's Orca drives as a Remote Orca Server. Its agents
  # run with this host's Claude login, not the one selected on the client.
  options.services.orca-server = {
    enable = lib.mkEnableOption "Orca runtime server";
    port = lib.mkOption { type = lib.types.port; default = 6768; };
    pairingAddress = lib.mkOption {
      type = lib.types.str;
      default = config.networking.hostName;
      description = "Host name that clients use to reach the server (the Tailscale name).";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.orca-server = {
      description = "Orca runtime server";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      wantedBy = [ "multi-user.target" ];

      # Agents (claude, git, ...) come from diego's profiles, as in his login shell.
      path = [ "/home/diego/.nix-profile" "/etc/profiles/per-user/diego" "/run/current-system/sw" ];
      environment.HOME = "/home/diego";

      serviceConfig = {
        User = "diego";
        ExecStart = lib.escapeShellArgs [
          "${customPkgs.orca-server}/bin/orca" "serve"
          "--port" (toString cfg.port)
          # Reachable on tailscale0 only: the port is not in allowedTCPPorts.
          "--bind" "0.0.0.0" "--allow-public"
          "--pairing-address" cfg.pairingAddress
        ];
        Restart = "on-failure";
        RestartSec = 10;
      };
    };
  };
}
;
}
