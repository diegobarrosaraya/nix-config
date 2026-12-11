{ inputs, ... }:
{
  flake.modules.nixos.media-music-assistant =
{ config, pkgs, lib, ... }:
let
  pycryptodome = pkgs.python3Packages.pycryptodome;
  aiosendspin = pkgs.python3Packages.aiosendspin;
  asyncUpnpClient = pkgs.python3Packages.async-upnp-client;
  pychromecast = pkgs.python3Packages.pychromecast;
  extraPythonPath = pkgs.python3.pkgs.makePythonPath [
    pycryptodome
    aiosendspin
    asyncUpnpClient
    pychromecast
  ];

  # Newer yt-dlp (with its yt-dlp-ejs) from a separate pin, put first on PYTHONPATH so it wins over
  # the copy bundled with music-assistant.
  ytdlpPkgs = import inputs.nixpkgs-ytdlp { system = pkgs.stdenv.hostPlatform.system; };
  # Only yt-dlp and its solver, not their dependency closure, so the other libraries stay as music-assistant has them.
  ytdlpPythonPath = lib.concatMapStringsSep ":" (p: "${p}/${ytdlpPkgs.python3.sitePackages}") [
    ytdlpPkgs.python3Packages.yt-dlp
    ytdlpPkgs.python3Packages.yt-dlp-ejs
  ];

  maWithProviders =config.services.music-assistant.package.override {
    inherit (config.services.music-assistant) providers;
  };
in
{
  services.music-assistant = {
    enable = true;
    providers = [
      "airplay"
      "alexa"
      "chromecast"
      "dlna"
      "filesystem_local"
      "hass"
      "sendspin"
      "ytmusic"
    ];
  };

  systemd.services.music-assistant = {
    path = [
      pkgs.deno
      pkgs.ffmpeg-headless
    ];

    serviceConfig = {
      ReadWritePaths = [ "/srv/media/library/music" ];
      MemoryDenyWriteExecute = lib.mkForce false;

      StateDirectory = lib.mkForce [ "music-assistant" ];
    };

    environment.PYTHONPATH = lib.mkForce "${ytdlpPythonPath}:${maWithProviders.pythonPath}:${extraPythonPath}";
  };

  networking.firewall.allowedTCPPorts = [
    7000
    8095
    8097
    8927 # sendspin server, native clients
  ];
  networking.firewall.allowedUDPPortRanges = [
    {
      from = 32768;
      to = 65535;
    }
  ];
}

  ;
}
