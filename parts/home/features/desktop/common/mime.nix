{ ... }:
{
  flake.modules.homeManager.desktop-common-mime =
{ config, ... }: {
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {

      "text/html" = [ "helium.desktop" ];
      "x-scheme-handler/http" = [ "helium.desktop" ];
      "x-scheme-handler/https" = [ "helium.desktop" ];
      "x-scheme-handler/about" = [ "helium.desktop" ];
      "x-scheme-handler/unknown" = [ "helium.desktop" ];
      "application/xhtml+xml" = [ "helium.desktop" ];
      "application/x-extension-htm" = [ "helium.desktop" ];
      "application/x-extension-html" = [ "helium.desktop" ];
      "application/x-extension-shtml" = [ "helium.desktop" ];
      "application/x-extension-xhtml" = [ "helium.desktop" ];
      "application/x-extension-xht" = [ "helium.desktop" ];

      "inode/directory" = [ "org.gnome.Nautilus.desktop" ];

      "application/zip" = [ "xarchiver.desktop" ];
      "application/pdf" = [ "org.pwmt.zathura.desktop" ];

    };
  };
};
}
