# Not in nixpkgs. The theme inherits Papirus-Dark, so keep papirus-icon-theme installed.
{ lib, stdenvNoCC, fetchgit }:
stdenvNoCC.mkDerivation {
  pname = "yamis-icon-theme";
  version = "unstable-2026-12-01";
  src = fetchgit {
    url = "https://bitbucket.org/dirn-typo/yet-another-monochrome-icon-set";
    rev = "69f0f8229ab5c9469f191b39e8e57b0841cc1700";
    hash = "sha256-p2vZG9craWmXC8peJyHX4uu647fzqTPU1iYEvk15Slc=";
  };
  dontBuild = true;
  installPhase = ''
    d=$out/share/icons/yet-another-monochrome-icon-set
    mkdir -p $d
    cp -r actions apps categories devices emblems mimetypes places preferences status index.theme $d/
  '';
  meta.license = lib.licenses.gpl3Plus;
}
