{ ... }:
{
  flake.modules.homeManager.desktop-common-syncthing =
{
  config,
  lib,
  pkgs,
  ...
}:

{

  services.syncthing = {
    enable = true;
    settings = {
      devices = {

        cobalto = {
          addresses = [
            "http://syncthing.minerales.network"
          ];
          id = "OBBQD3A-GPIECSP-BYZTCEE-ENGRG6E-Q4QIFPA-RGR74HJ-BOLCQJM-MNKK4AK";
        };
        "grafito" = {
          id = "2MTBMQE-KIQHZKH-PMVOYUO-FWB4LL2-ASNEJQA-C3THXSO-IU5EBYV-DB3N3AB";
        };

      };
      folders = {
        "${config.home.homeDirectory}/Music" = {
          id = "media-music";
          ignorePerms = true;
          devices = [ "cobalto" ];
        };
        "${config.home.homeDirectory}/Books" = {
          id = "media-books";
          ignorePerms = true;
          devices = [ "cobalto" ];
        };
        "${config.home.homeDirectory}/Documents" = {
          id = "media-documents";
          ignorePerms = true;
          devices = [ "cobalto" ];
        };
        "${config.home.homeDirectory}/Notes" = {
          id = "media-obsidian";
          ignorePerms = true;
          devices = [
            "cobalto"
            "grafito"
          ];
        };
        "${config.home.homeDirectory}/Projects" = {
          id = "media-projects";
          ignorePerms = true;
          devices = [ "cobalto" ];
        };
        "${config.home.homeDirectory}/Pictures" = {
          id = "media-pictures";
          ignorePerms = true;
          devices = [ "cobalto" ];
        };
      };
    };
  };

  home.packages = with pkgs; [
    syncthing
  ];


  # .stignore is never synced, so each machine declares its own. Keep the file
  # manager's .Trash-* out of every synced folder. force: Projects/.stignore
  # existed before home-manager owned it.
  home.file =
    lib.genAttrs
      (map (d: "${d}/.stignore") [ "Music" "Books" "Documents" "Notes" "Pictures" ])
      (_: { text = ".Trash-*\n"; force = true; })
    // {
      ".config/syncthing/.stfolder".text = "";
      "Projects/.stignore" = {
        force = true;
        text = ''
          (?d).git
          node_modules
          target
          .direnv
          result
          __pycache__
          .venv
          .cache
          .Trash-*
        '';
      };
    };

  xdg.userDirs.extraConfig = {
    OBSIDIAN = "${config.home.homeDirectory}/Notes";
  };
  xdg.userDirs.setSessionVariables = false;
};
}
