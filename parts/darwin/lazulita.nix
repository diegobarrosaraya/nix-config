{ config, ... }@top:
{
  flake.modules.darwin.lazulita =
{
  inputs,
  pkgs,
  customPkgs,
  ...
}:
{
  imports = [ inputs.home-manager.darwinModules.home-manager ];

  networking.hostName = "lazulita";
  nixpkgs.hostPlatform = "aarch64-darwin";
  system.primaryUser = "diego";
  # Do not raise: it tracks the nix-darwin release the Mac was first switched with.
  system.stateVersion = 6;

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    trusted-users = [ "root" "diego" ];
  };

  users.users.diego = {
    home = "/Users/diego";
    shell = pkgs.zsh;
    # cobalto's agents reach this Mac over hc (ios-build-on-mac skill).
    openssh.authorizedKeys.keys = (import ../_ssh-keys.nix).user;
  };
  programs.zsh.enable = true;

  security.pam.services.sudo_local.touchIdAuth = true;
  # deploy-rs logs in as diego and has no TTY for a password. diego is already a nix
  # trusted user, which is root-equivalent, so this adds no new access.
  security.sudo.extraConfig = "diego ALL=(ALL) NOPASSWD: ALL";

  # Headless: display sleep locks the session, which kept locking remote sessions.
  power.sleep.display = "never";
  power.sleep.computer = "never";
  power.sleep.harddisk = "never";
  networking.wakeOnLan.enable = true;

  # iOS build server: SSH from rubi/cobalto, Screen Sharing for the Xcode GUI steps.
  services.openssh.enable = true;
  # shortcut: the Xcode version is pinned by hand here; xcodes needs Diego's Apple ID to install it.
  system.activationScripts.postActivation.text = ''
    launchctl enable system/com.apple.screensharing
    launchctl bootstrap system /System/Library/LaunchDaemons/com.apple.screensharing.plist 2>/dev/null || true
    xcode=/Applications/Xcode-27.2.0.app
    if [ -d "$xcode" ]; then xcode-select -s "$xcode"
    else echo "warning: $xcode missing, run: xcodes install 27.2" >&2; fi
  '';

  system.defaults.screensaver = {
    askForPassword = true;
    askForPasswordDelay = 300;
  };

  # GUI apps that nixpkgs does not ship well for macOS stay in Homebrew, declared here.
  # "uninstall" removes anything not listed; it does not wipe app data like "zap" would.
  # No Alfred: Spotlight (Cmd-Space) is the launcher.
  # Not managed here: Tailscale (SSH to this Mac runs over it), Logi Options,
  # Prisma Access Browser and iloader, which came from vendor installers.
  homebrew = {
    enable = true;
    onActivation.cleanup = "uninstall";
    brews = [ "displayplacer" ]; # not in nixpkgs
    taps = [ "stablyai/orca" ];
    casks = [
      "stablyai/orca/orca" # its cask links the CLI to /opt/homebrew/bin/orca for orca-server below
      "altserver"
      "battery"
      "bitwarden"
      "claude"
      "ghostty"
      "hiddenbar"
      "localsend"
      "opencode-desktop"
      "proton-drive"
      "proton-pass"
      "rustdesk" # remote control from rubi, see parts/home/features/desktop/rustdesk.nix
      "syncthing-app"
      "zen"
    ];
  };

  # Headless Orca that rubi's Orca drives as a Remote Orca Server; agents use this
  # Mac's Claude login. It keeps its own data root so Orca.app can run beside it.
  launchd.user.agents.orca-server.serviceConfig = {
    ProgramArguments = [
      "/opt/homebrew/bin/orca" "serve" "--port" "6768"
      # lazulita's Tailscale address: binding it keeps the port off the LAN, and rubi
      # cannot resolve the name "lazulita" (no Tailscale DNS there).
      "--bind" "100.86.163.81" "--pairing-address" "100.86.163.81"
    ];
    EnvironmentVariables = {
      # Orca's documented fix for `orca serve` aborting when no GUI session is up.
      ORCA_SERVE_RUNTIME = "orcad";
      # orcad locks its data root; the default is Orca.app's, which then refuses to open.
      # orcad reads ORCA_USER_DATA_PATH; the ORCA_USER_DATA its error message names is ignored.
      ORCA_USER_DATA_PATH = "/Users/diego/Library/Application Support/orca-server";
      PATH = "/etc/profiles/per-user/diego/bin:/run/current-system/sw/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin";
    };
    RunAtLoad = true;
    KeepAlive = true; # also retries until Tailscale has the address up
    ThrottleInterval = 30;
    StandardOutPath = "/Users/diego/Library/Logs/orca-server.log";
    StandardErrorPath = "/Users/diego/Library/Logs/orca-server.log";
  };

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "before-nix";
    extraSpecialArgs = {
      inherit inputs customPkgs;
      privateConfig = inputs.private-config;
      isNixOnDroid = false;
    };
    users.diego = top.config.flake.modules.homeManager.lazulita;
  };
};
}
