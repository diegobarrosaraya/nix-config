{ ... }:
{
  flake.modules.nixos.network-warp-proxy =
    { config, pkgs, ... }:
    let
      port = 18080;
    in
    {
      # A SOCKS5 proxy on loopback that sends only its own traffic through Cloudflare WARP, in userspace
      # (WireGuard inside wireproxy: no tun device, no NET_ADMIN, the host's routes stay as they are).
      # Why it exists: Instagram serves reels from one Meta cache node chosen by client IP. From cobalto's
      # ISP the chosen node (instagram.fccp1-1.fna.fbcdn.net) times out, so reel-transcribe fails. Through WARP
      # the same download takes 3 s (tested 2026-12-10). Only Instagram goes through it, see REEL_PROXY.
      #
      # The profile holds a WireGuard private key, so it is the sops secret `warp-wireproxy-profile` (the file
      # `wgcf generate` writes after `wgcf register`, unchanged). Add it to the private repo's secrets before
      # a host imports this module: a declared secret missing from the sops file fails activation.
      sops.secrets."warp-wireproxy-profile" = { };

      systemd.services.warp-proxy = {
        description = "WARP SOCKS5 proxy (wireproxy)";
        wantedBy = [ "multi-user.target" ];
        after = [ "network-online.target" "sops-install-secrets.service" ];
        wants = [ "network-online.target" "sops-install-secrets.service" ];
        serviceConfig = {
          DynamicUser = true;
          # Root reads the secret and hands the unit a private copy, so the unit's user needs no access to /run/secrets.
          LoadCredential = "profile:${config.sops.secrets."warp-wireproxy-profile".path}";
          RuntimeDirectory = "warp-proxy";
          ExecStart = pkgs.writeShellScript "warp-proxy" ''
            printf 'WGConfig = %s\n\n[Socks5]\nBindAddress = 127.0.0.1:${toString port}\n' \
              "$CREDENTIALS_DIRECTORY/profile" > "$RUNTIME_DIRECTORY/wp.conf"
            exec ${pkgs.wireproxy}/bin/wireproxy -s -c "$RUNTIME_DIRECTORY/wp.conf"
          '';
          Restart = "on-failure";
          RestartSec = 10;
          NoNewPrivileges = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateTmp = true;
          PrivateDevices = true;
          # AF_UNIX and AF_NETLINK are needed: with only INET and INET6 wireproxy exits 1 at once with
          # "address family not supported by protocol" (first deploy, 2026-12-10, rolled back). Tested in a
          # transient systemd-run unit with this sandbox before the fix went in.
          RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" "AF_NETLINK" ];
        };
      };

      # Only reel-transcribe reads this, and only for Instagram URLs. socks5h: the proxy resolves names,
      # because cobalto's own resolver answers with the unreachable node. Needs a host that runs Hermes.
      services.hermes-agent.environment.REEL_PROXY = "socks5h://127.0.0.1:${toString port}";
    };
}
