{ ... }:
{
  flake.modules.nixos.network-syncthing =
{
  config,
  lib,
  pkgs,
  ...
}:

{
  services.syncthing = {
    enable = true;
    user = "diego";
    dataDir = "/home/diego/.syncthing";
    configDir = "/home/diego/.config/syncthing";

    openDefaultPorts = true;

    guiAddress = "0.0.0.0:8384";

    guiPasswordFile = config.sops.secrets."syncthing-password".path;

    settings = {
      gui = {
        theme = "dark";
        insecureAdminAccess = false;
        user = "diego";
      };

      options = {
        urAccepted = -1;
        crashReportingEnabled = false;
        globalAnnounceEnabled = true;
        localAnnounceEnabled = true;
        natEnabled = true;
        startBrowserEnabled = false;
      };

      devices = {
        "rubi" = {
          id = "O5A33WF-VWBNZ5T-LY27HY7-EIDGGVX-YKCWSDO-PWCZCVV-CTBLHHY-AFQHQQV";
        };
        "grafito" = {
          id = "2MTBMQE-KIQHZKH-PMVOYUO-FWB4LL2-ASNEJQA-C3THXSO-IU5EBYV-DB3N3AB";
        };
        "agata" = {
          id = "PKXTHLD-NZSC2R7-YAQSFP6-X64RLPW-NWOGH2S-KIL2UL6-6HTPQDA-EDJPZAO";
        };
        "jade" = {
          id = "TB4RVRK-FGAN262-IFIOVLA-HDQQCHS-OXVFYXC-TJNLGYC-TXEOISC-QIRK7A2";
        };
        "lazulita" = {
          id = "NGK2BB7-3PJWHEG-3EFD5GX-WAG2NVQ-F2W4J6S-JYPTCIY-MT4O47B-GSEKCAF";
        };

      };

      folders = {
        "media-projects" = {
          path = "/srv/media/Repos";
          ignorePerms = true;
          devices = [ "rubi" ];
        };

        "media-documents" = {
          path = "/srv/media/Documents";
          ignorePerms = true;
          devices = [
            "grafito"
            "jade"
            "rubi"
          ];
        };

        "media-obsidian" = {
          path = "/srv/media/Obsidian/obsidiana";
          ignorePerms = true;
          devices = [
            "grafito"
            "jade"
            "lazulita" # notes MCP on the Mac reads ~/obsidiana
            "rubi"
          ];
        };

        "media-music" = {
          path = "/srv/media/library/music";
          ignorePerms = true;
          devices = [
            "agata"
            "rubi"
          ];
        };

        "media-pictures" = {
          path = "/srv/media/Pictures";
          ignorePerms = true;
          devices = [
            "grafito"
            "jade"
            "rubi"
          ];
        };

        "media-books" = {
          path = "/srv/media/library/books";
          ignorePerms = true;
          devices = [ "rubi" ];
        };


      };
    };
  };

  systemd.services.syncthing = lib.mkIf config.services.syncthing.enable {
    after = [ "srv-media.mount" ];
    requires = [ "srv-media.mount" ];
    # It once reached 17 GB RSS retrying an unwritable folder. Cap it so it
    # cannot starve the rest of the host again. GOMEMLIMIT is a soft target
    # for the Go GC, MemoryHigh throttles, MemoryMax kills (then it restarts).
    environment.GOMEMLIMIT = "3GiB";
    serviceConfig = {
      MemoryHigh = "4G";
      MemoryMax = "6G";
      # New dirs and files must stay group-writable for group media.
      UMask = lib.mkForce "0002";
    };
  };

  # Safety net: other media-owned tools created dirs as 755 (Meetings, Surge XT)
  # and Syncthing, which runs as diego, could not write into them. Dirs only:
  # Syncthing replaces files by rename, so it needs dir write, not file write.
  # setfacl, not chmod: on dirs with an ACL (hermes has one on Repos) chmod only
  # raises the mask and leaves the group entry at r-x, so the check lies.
  systemd.services.syncthing-fix-perms = {
    description = "Make synced directories group-writable";
    path = [ pkgs.findutils pkgs.acl ];
    serviceConfig.Type = "oneshot";
    script = ''
      find ${lib.escapeShellArgs (lib.mapAttrsToList (_: f: f.path) config.services.syncthing.settings.folders)} \
        -type d -exec setfacl -m g::rwx {} +
    '';
  };
  systemd.timers.syncthing-fix-perms = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "2min";
      OnUnitActiveSec = "1h";
    };
  };

  systemd.tmpfiles.rules = [
    # Synced folders: Syncthing runs as diego, who is in group media. Group
    # needs write (setgid keeps new files in group media) or mkdir fails with
    # "permission denied" and the folder retries forever.
    "d /srv/media/library/music 2770 media media -"
    "d /srv/media/library/books 2770 media media -"
    "d /srv/media/Documents 2770 media media -"
    "d /srv/media/Obsidian 0750 media media -"
    "d /srv/media/Repos 2770 media media -"
    "d /srv/media/Archive 0750 media media -"
    "d /srv/media/Pictures 2770 media media -"
    "d /srv/media/Pictures/Wallpapers 0750 media media -"
    "d /srv/media/Pictures/Photos 0750 media media -"
    "d /srv/media/Pictures/Screenshots 0750 media media -"

    # A file manager on rubi put .Trash-1000 inside a synced folder. Its 0700
    # dirs (owned by media) broke the Syncthing watcher. f+ rewrites the file.
    "f+ /srv/media/Repos/.stignore 0664 diego media - .Trash-*"
    "f+ /srv/media/Documents/.stignore 0664 diego media - .Trash-*"
    "f+ /srv/media/Obsidian/obsidiana/.stignore 0664 diego media - .Trash-*"
    "f+ /srv/media/Pictures/.stignore 0664 diego media - .Trash-*"
    "f+ /srv/media/library/music/.stignore 0664 diego media - .Trash-*"
    "f+ /srv/media/library/books/.stignore 0664 diego media - .Trash-*"
  ];

  networking.firewall = {
    allowedTCPPorts = [
      8384
      22000
    ];
    allowedUDPPorts = [
      22000
      21027
    ];
  };
}
  ;
}
