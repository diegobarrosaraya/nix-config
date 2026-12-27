{ config, ... }@top:
{
  flake.modules.homeManager.lazulita =
{
  config,
  lib,
  pkgs,
  privateConfig ? { },
  ...
}:
{
  imports = with top.config.flake.modules.homeManager; [
    common
    global
    cli
    ai
    desktop-rustdesk
  ];

  home.homeDirectory = "/Users/diego";

  # The vault arrives here through the Syncthing app (folder media-obsidian), not ~/Notes.
  custom.notesVault = "/Users/diego/obsidiana";
  # The notes MCP goes to cobalto's server; the synced copy stays for vault skills.
  custom.notesServer = "https://notes.minerales.network";

  # No sops here: every Claude profile logs in once with /login instead of a token file.
  # Work profiles also get the notes vault, as on cobalto and rubi.
  programs.claude-code-config.profiles =
    lib.mapAttrs (_: _: {
      tokenFile = lib.mkForce null;
      mcpServers = { inherit (config.programs.mcp-config.standardFormat.mcpServers) notes; };
    }) (privateConfig.workClaudeProfiles or { })
    // {
      personal.tokenFile = lib.mkForce null;
      sr.tokenFile = lib.mkForce null;
    };

  # CLI theming only (superfile, helix), as on cobalto.
  stylix = {
    enable = true;
    base16Scheme = "${pkgs.base16-schemes}/share/themes/material-darker.yaml";
    autoEnable = false;
    targets.helix.enable = true;
    # Its overlays set nixpkgs options, which useGlobalPkgs forbids.
    overlays.enable = false;
  };

  # The CLI tools that were Homebrew formulae, plus iOS tooling.
  home.packages = with pkgs; [
    deno
    eksctl
    ffmpeg
    kubectl
    kubernetes-helm
    nodejs_24
    opencode
    yt-dlp

    xcodes # installs and switches Xcode versions
    xcbeautify
    xcodegen # project.yml -> .xcodeproj

    # Was ~/bin/deploy.sh. xcodebuild, xcrun and security come from macOS, not nix.
    (writeShellApplication {
      name = "deploy-iphone";
      runtimeInputs = [ xcbeautify xcodegen ];
      text = builtins.readFile ./deploy-iphone.sh;
    })
  ];
};
}
