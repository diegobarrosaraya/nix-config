{ config, ... }@top:
{
  flake.modules.homeManager.lazulita =
{ pkgs, ... }:
{
  imports = with top.config.flake.modules.homeManager; [
    colors
    global
    cli
  ];

  home.homeDirectory = "/Users/diego";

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
  ];
};
}
