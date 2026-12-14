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
    casks = [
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
