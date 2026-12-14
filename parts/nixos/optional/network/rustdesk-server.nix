{ ... }:
{
  flake.modules.nixos.network-rustdesk-server =
{ ... }:
{
  # ID and relay server for RustDesk clients, so they never register with rustdesk.com.
  # Tailnet only: the ports stay closed and cobalto trusts tailscale0.
  services.rustdesk-server = {
    enable = true;
    openFirewall = false;
    signal.relayHosts = [ "cobalto" ];
  };
};
}
