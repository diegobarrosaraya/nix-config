{ config, ... }@top:
{
  flake.modules.nixos.cobalto =
{
  inputs,
  lib,
  config,
  pkgs,
  ...
}:
{
  imports = with top.config.flake.modules.nixos; [

    global
    users-diego

    inputs.hardware.nixosModules.common-cpu-amd
    inputs.hardware.nixosModules.common-gpu-amd
    inputs.hardware.nixosModules.common-pc-ssd
    cobalto-hardware-configuration

    network-tailscale
    network-warp-proxy
    desktop-devices
    network-hosts
    system-environment

    system-sops-secrets
    system-automated-storage
    system-offsite-backup
    system-postgres-backup
    system-ups
    cobalto-impermanence

    system-webtheming

    inputs.private-config.nixosModules.workSecrets

    desktop-amd-gpu-acceleration

    network-minerales-network

    ai-llama-cpp-server

    media-flaresolverr

    apps-homepage-native
    network-syncthing
    network-rustdesk-server

    media-prowlarr
    media-sonarr
    media-radarr
    media-lidarr
    media-bazarr
    media-transmission

    media-jellyfin

    media-tdarr
    media-jellyseerr
    media-recyclarr
    media-aria2
    media-media-user

    media-snapcast

    media-media-directories

    network-samba
    network-pihole
    apps-home-assistant
    media-miniflux
    apps-go2rtc
    apps-cameras
    apps-vaultwarden
    media-music-assistant
    media-po-token-server
    apps-bookorbit

    ai-hermes-agent
    ai-hermes-orca
    ai-orca-server
    ai-hermes-profiles
    ai-litellm

    apps-zennotes

    system-systemdboot
  ];

  # No Hermes team profiles: Orca is the coding-agent layer (ai-hermes-orca).
  # The planner/coder/reviewer/tester/security/integrator chain was removed in
  # 2026.W52 unused (no sessions, every Kanban card went to `coder`).

  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [

    spec-kit
    cursor-cli
  ];

  nix = {
    registry = lib.mapAttrs (_: value: { flake = value; })
      (lib.filterAttrs (name: _: name != "private-config") inputs);
    nixPath = lib.mapAttrsToList (key: value: "${key}=${value.to.path}") config.nix.registry;
    settings = {
      experimental-features = [ "nix-command" "flakes" ];
      auto-optimise-store = true;
    };
  };

  networking = {
    hostName = "cobalto";
    useDHCP = false;
    interfaces = {
      enp7s0 = {
        useDHCP = true;
        ipv4.addresses = [
          {
            address = "10.0.0.1";
            prefixLength = 16;
          }
          {
            address = "192.168.1.85";
            prefixLength = 24;
          }
        ];
      };
    };
    firewall.allowedTCPPorts = [
      21063
      1984 8554 8555 8557
      51413
    ];
    firewall.allowedUDPPorts = [
      50000 50001 50002 50003 50004 50005
      51413
    ];
    firewall.trustedInterfaces = [ "tailscale0" ];
    nameservers = [
      "1.1.1.1"
      "9.9.9.9"
    ];
  };

  networking.pihole.enable = true;

  security.polkit.enable = true;
  services.dbus.enable = true;
  security.sudo.wheelNeedsPassword = false;

  services.tailscale.useRoutingFeatures = "both";

  systemd.services.wan-sqm = {
    description = "CAKE SQM on WAN egress (anti-bufferbloat)";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      TC=${pkgs.iproute2}/bin/tc
      DEV=enp7s0
      WAN_RATE=200mbit

      $TC qdisc del dev $DEV root 2>/dev/null || true

      $TC qdisc add dev $DEV root handle 1: htb default 10
      $TC class add dev $DEV parent 1: classid 1:10 htb rate 1000mbit ceil 1000mbit
      $TC class add dev $DEV parent 1: classid 1:20 htb rate 1000mbit ceil 1000mbit
      $TC qdisc add dev $DEV parent 1:10 handle 10: cake bandwidth $WAN_RATE nat dual-srchost
      $TC qdisc add dev $DEV parent 1:20 handle 20: fq_codel

      $TC filter add dev $DEV parent 1: protocol ip prio 1 u32 match ip dst 192.168.0.0/16 flowid 1:20
      $TC filter add dev $DEV parent 1: protocol ip prio 1 u32 match ip dst 10.0.0.0/8 flowid 1:20
      $TC filter add dev $DEV parent 1: protocol ip prio 1 u32 match ip dst 100.64.0.0/10 flowid 1:20
      $TC filter add dev $DEV parent 1: protocol ipv6 prio 2 u32 match ip6 dst fd7a:115c:a1e0::/48 flowid 1:20
      $TC filter add dev $DEV parent 1: protocol ipv6 prio 2 u32 match ip6 dst fe80::/10 flowid 1:20
    '';
  };

  hardware.graphics.enable32Bit = false;

  users.users.diego.linger = true;

  services.cameras = {
    enable = true;
    reolink = {
      enable = true;
      ip = "192.168.1.19";
      rtspPort = 8554;
    };
  };

  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;

  services.matter-server.enable = true;

  boot.extraModprobeConfig = "options vfio-pci ids=10ec:818b";

  services.orca-server.enable = true;

  services.zennotes = {
    enable = true;
    vaultPath = "/srv/media/Obsidian/obsidiana";
  };

  services.po-token-server.enable = true;

  backups.restic = {
    enable = true;
    # Keep the repo off /nix/storage: the module default put it on the very
    # disk it backs up, so a single disk failure took out the data and its
    # local backups together. /srv/media is a separate physical disk.
    localRepo = "/srv/media/restic";
    remote = {
      bucket = "bitwarden-backup";
      envFile = config.sops.templates."restic.env".path;
    };
    # Syncthing only replicates these, it doesn't version them: a bad sync
    # propagates deletions/corruption to every device. restic gives them
    # real history.
    sources = [
      "/srv/media/Obsidian/obsidiana"
      "/srv/media/Repos"
    ];
    extraRemotes.proton = {
      repo = "rclone:proton:cobalto-backups";
      envFile = config.sops.templates."restic-proton.env".path;
    };
  };

  home-manager = {
    backupFileExtension = "backup";
    extraSpecialArgs = {
      inherit inputs;
      customPkgs = inputs.self.packages."x86_64-linux";
      privateConfig = inputs.private-config or { };
      desktop = null;
      theme = { scheme = "material-darker"; mode = "dark"; };
      isNixOnDroid = false;
    };
    users.diego = {
      imports = with top.config.flake.modules.homeManager; [
        inputs.stylix.homeModules.stylix
        colors
        monitors
        bar
        inputs.ai-tooling.homeManagerModules.opencode-config
        inputs.ai-tooling.homeManagerModules.mcp-config
        inputs.ai-tooling.homeManagerModules.antigravity-config
        inputs.ai-tooling.homeManagerModules.claude-code-config
        inputs.ai-tooling.homeManagerModules.agent-accounts
        inputs.ai-tooling.homeManagerModules.claude-desktop-config
        inputs.ai-tooling.homeManagerModules.cursor-config
        inputs.ai-tooling.homeManagerModules.ai-skills
        inputs.ai-tooling.homeManagerModules.ai-system-prompt
        inputs.private-config.homeManagerModules.workMcpConfig
        inputs.private-config.homeManagerModules.workGitIdentity
        cobalto
      ];
    };
  };

  # Re-run home-manager on every switch, same as rubi.
  system.activationScripts.home-manager-reapply = lib.mkAfter ''
    ${config.systemd.package}/bin/systemctl restart home-manager-diego.service
  '';

  system.stateVersion = "22.11";

  services.llama-cpp-server = {
    enable = true;

    # Absolute path -> llama-server gets -m instead of -hf. The HuggingFace
    # fetch fails at startup (and the old cache died with the storage disk),
    # so keep the weights local:
    #   curl -L -o /nix/storage/llm/models/Llama-3.2-3B-Instruct-Q8_0.gguf \
    #     https://huggingface.co/bartowski/Llama-3.2-3B-Instruct-GGUF/resolve/main/Llama-3.2-3B-Instruct-Q8_0.gguf
    model = "/nix/storage/llm/models/Llama-3.2-3B-Instruct-Q8_0.gguf";

    port = 11435;
    contextSize = 8192;
    gpuLayers = 99;
  };

  system.activationScripts.ensureNixStoreLayout = ''
    if [ ! -e /nix/store/version ]; then
      (echo '7' > /nix/store/version && chmod 444 /nix/store/version) || true
    fi
    if [ ! -d /nix/store/derivations ]; then
      (mkdir -p /nix/store/derivations && chmod 755 /nix/store/derivations) || true
    fi
  '';
}

  ;
}
