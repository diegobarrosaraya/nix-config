{ pkgs, lib ? null, colors ? null, privatePackages ? {}, ... }:

{
  lyrics = pkgs.callPackage ./lyrics { };
  codex-acp = pkgs.callPackage ./codex-acp { };
  windows-overview = pkgs.callPackage ./windows-overview { };
  material-symbols-filled = pkgs.callPackage ./material-symbols-filled.nix { };
  yamis-icon-theme = pkgs.callPackage ./yamis-icon-theme.nix { };
  twg-cli = pkgs.callPackage ./twg-cli.nix { };
  orca = pkgs.callPackage ./orca.nix { };
  orca-server = pkgs.callPackage ./orca-server.nix { };
  localsend-controller = pkgs.callPackage ./localsend-controller.nix { };
  noctalia-ai-usagebar = pkgs.callPackage ./noctalia-ai-usagebar.nix { };
  reel-transcribe = import ./reel-transcribe.nix { inherit pkgs; };
  inherit (pkgs.callPackage ./device-mount.nix { }) device-mount device-umount;
} // privatePackages
