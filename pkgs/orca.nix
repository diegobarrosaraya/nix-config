# Orca (stablyai/orca) desktop app, from the upstream AppImage.
# Bump: new tag at https://github.com/stablyai/orca/releases, then `nix hash file --sri` of orca-linux.AppImage.
{ lib, appimageTools, fetchurl, makeDesktopItem }:
let
  version = "1.4.312";
  src = fetchurl {
    url = "https://github.com/stablyai/orca/releases/download/v${version}/orca-linux.AppImage";
    hash = "sha256-bd8Kek4vABIxAzkuFyAneirtkv6Uyv46y4261aSej3I=";
  };
  desktopItem = makeDesktopItem {
    name = "orca";
    desktopName = "Orca";
    exec = "orca";
    icon = "orca";
    categories = [ "Development" ];
    startupWMClass = "orca";
  };
in
appimageTools.wrapType2 {
  pname = "orca";
  inherit version src;
  extraInstallCommands = ''
    install -Dm644 ${desktopItem}/share/applications/orca.desktop $out/share/applications/orca.desktop
  '';
  meta = {
    description = "Orca: run a fleet of coding agents in worktrees";
    homepage = "https://github.com/stablyai/orca";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "orca";
  };
}
