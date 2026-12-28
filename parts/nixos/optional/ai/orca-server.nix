{ ... }:
{
  flake.modules.nixos.ai-orca-server =
{ config, lib, customPkgs, ... }:

let
  cfg = config.services.orca-server;
in
{
  options.services.orca-server = {
    enable = lib.mkEnableOption "Orca runtime server";
    autoStart = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Start at boot. Off on a host where the Orca desktop app shares the same data dir.";
    };
    port = lib.mkOption { type = lib.types.port; default = 6768; };
    pairingAddress = lib.mkOption {
      type = lib.types.str;
      default = config.networking.hostName;
      description = "Host name that clients use to reach the server (the Tailscale name).";
    };
  };

  config = lib.mkIf cfg.enable {
    # The package ships its binaries unpatched (see pkgs/orca-server.nix).
    assertions = [
      {
        assertion = config.programs.nix-ld.enable;
        message = "services.orca-server needs programs.nix-ld.enable: its bundled binaries are not patched.";
      }
    ];

    systemd.services.orca-server = {
      description = "Orca runtime server";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      wantedBy = lib.optional cfg.autoStart "multi-user.target";

      # Agents (claude, git, ...) come from diego's profile, as in his login shell.
      path = [ "/etc/profiles/per-user/diego" "/run/current-system/sw" ];
      environment.HOME = "/home/diego";

      serviceConfig = {
        User = "diego";
        ExecStart = lib.escapeShellArgs [
          "${customPkgs.orca-server}/bin/orca" "serve"
          "--port" (toString cfg.port)
          # Reachable on tailscale0 only: the firewall opens no public port for it.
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
