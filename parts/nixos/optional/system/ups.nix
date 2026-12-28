{ ... }:
{
  flake.modules.nixos.system-ups =
{ pkgs, ... }:
let
  # Random per boot, root-only. upsd and upsmon read it through LoadCredential, so
  # nothing else on cobalto can read it. No sops entry: a missing key in
  # secrets.yaml would fail activation and roll back the whole deploy.
  passwordFile = "/run/nut-password";
in
{
  # Cito 800VA UPS. It has no HID interface: it talks Megatec over a CH340
  # USB-serial adapter (1a86:7523), checked with `Q1` at 2400 baud on 2026-12-16.
  power.ups = {
    enable = true;
    mode = "standalone";

    ups.cito = {
      driver = "nutdrv_qx";
      # by-id, so the name survives a different ttyUSB number after a reboot.
      port = "/dev/serial/by-id/usb-1a86_USB_Serial-if00-port0";
      description = "Cito 800VA/480W line-interactive UPS";
      directives = [
        "protocol = megatec"
        # The Cito answers Q1 and F but replies "#-1" to the vendor query I, and
        # without this the Megatec subdriver refuses it ("Device not supported!").
        # Checked with nutdrv_qx -DDD on 2026-12-27.
        "novendor"
        # A failed upsdrv start fails activation and rolls back the whole deploy
        # (2026-12-27), so upsdrvctl tries five times before it gives up.
        "maxretry = 5"
        "retrydelay = 10"
      ];
    };

    # Loopback only: the password is local and the port is not exposed.
    upsd.listen = [
      { address = "127.0.0.1"; port = 3493; }
    ];

    users.upsmon = {
      inherit passwordFile;
      upsmon = "primary";
    };

    upsmon.monitor.cito = {
      system = "cito@127.0.0.1";
      user = "upsmon";
      inherit passwordFile;
      type = "primary";
    };
  };

  systemd.services.nut-password = {
    wantedBy = [ "multi-user.target" ];
    before = [ "upsd.service" "upsmon.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      UMask = "0077";
    };
    script = ''
      [ -s ${passwordFile} ] || ${pkgs.openssl}/bin/openssl rand -hex 24 > ${passwordFile}
    '';
  };

  # Five attempts with retries take longer than the default 90 s start timeout.
  systemd.services.upsdrv.serviceConfig.TimeoutStartSec = "5min";

  systemd.services.upsd.requires = [ "nut-password.service" ];
  systemd.services.upsmon.requires = [ "nut-password.service" ];
};
}
