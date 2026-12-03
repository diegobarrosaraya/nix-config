{ ... }:
{
  flake.modules.homeManager.desktop-common-thunderbird =
{ pkgs, ... }:
{
  programs.thunderbird = {
    enable = true;
    package = pkgs.thunderbird-esr;
    profiles.default = {
      isDefault = true;
    };
  };

  home.packages = with pkgs; [
    protonmail-bridge
  ];
};
}
