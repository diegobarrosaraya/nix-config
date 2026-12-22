{ ... }:
{
  # The second NVMe (Samsung) as encrypted /data, for write-heavy data that
  # should not share a queue with the system disk. Runbook: docs/rubi-disks.md.
  flake.modules.nixos.rubi-data-disk =
    { ... }:
    {
      # Unlocked in stage 2 with a key file on the encrypted root; a passphrase
      # keyslot is the fallback. nofail: a missing or broken disk never blocks boot.
      environment.etc.crypttab.text = ''
        rubi-data UUID=deb9e9a3-4af8-4ad1-9430-b7122db54f82 /nix/persist/etc/luks/rubi-data.key luks,discard,no-read-workqueue,no-write-workqueue,nofail
      '';

      fileSystems."/data" = {
        device = "/dev/mapper/rubi-data";
        fsType = "ext4";
        options = [
          "noatime"
          "nofail"
          "x-systemd.device-timeout=10s"
          # nofail drops the ordering before local-fs.target, so tmpfiles could
          # create the folders below on the root before /data mounts over them.
          "x-systemd.before=local-fs.target"
        ];
      };

      # If /data is not mounted these land on the root, which is reset at boot.
      # Services that write here must use RequiresMountsFor=/data.
      systemd.tmpfiles.rules = [
        "d /data/docker    0710 root   root   - -"
        "d /data/nix-build 0755 root   root   - -"
        "d /data/Projects  0755 diego  users  - -"
        "d /data/hermes    2770 hermes hermes - -"
      ];

      # Docker data was reset at every boot on the root; on /data it persists.
      virtualisation.docker.daemon.settings.data-root = "/data/docker";
      systemd.services.docker.unitConfig.RequiresMountsFor = "/data";

      # Builds write gigabytes of temporary files; keep them off the system disk.
      # No RequiresMountsFor here: if /data fails, nix-daemon must still start so
      # rubi can be rebuilt. Build dirs are temporary, so landing on the root is harmless.
      nix.settings.build-dir = "/data/nix-build";
    };
}
