{ ... }:
{
  flake.modules.nixos.network-rustdesk-server =
{ lib, ... }:
let
  # A fixed user, so impermanence can create the persisted state dir with the right owner.
  # With DynamicUser the bind mount stayed root-owned and hbbs could not write its key or DB.
  staticUser = {
    DynamicUser = lib.mkForce false;
    User = "rustdesk";
    Group = "rustdesk";
  };
in
{
  # ID and relay server for RustDesk clients, so they never register with rustdesk.com.
  # Tailnet only: the ports stay closed and cobalto trusts tailscale0.
  services.rustdesk-server = {
    enable = true;
    openFirewall = false;
    signal.relayHosts = [ "rustdesk.minerales.network" ];
  };

  systemd.services.rustdesk-signal.serviceConfig = staticUser;
  systemd.services.rustdesk-relay.serviceConfig = staticUser;

  users.users.rustdesk = {
    isSystemUser = true;
    group = "rustdesk";
  };
  users.groups.rustdesk = { };
};
}
