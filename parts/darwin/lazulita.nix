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
    openssh.authorizedKeys.keys = (import ../_ssh-keys.nix).authorized;
  };
  programs.zsh.enable = true;

  security.pam.services.sudo_local.touchIdAuth = true;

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
      "battery"
      "bitwarden"
      "claude"
      "ghostty"
      "hiddenbar"
      "localsend"
      "opencode-desktop"
      "proton-drive"
      "proton-pass"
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
