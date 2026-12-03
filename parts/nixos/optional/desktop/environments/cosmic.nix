{ ... }:
{
  flake.modules.nixos.desktop-environments-cosmic = { pkgs, ... }:
{
  services.desktopManager.cosmic.enable = true;
  services.displayManager.cosmic-greeter.enable = true;

  services.desktopManager.cosmic.xwayland.enable = true;

  environment.systemPackages = with pkgs; [
    cosmic-ext-applet-caffeine
    cosmic-ext-applet-external-monitor-brightness
    cosmic-ext-applet-minimon
  ];

  # The brightness applet talks DDC/CI over /dev/i2c-*: needs i2c-dev loaded and the i2c group.
  hardware.i2c.enable = true;

  environment.cosmic.excludePackages = with pkgs; [
    cosmic-edit
    cosmic-player
    cosmic-reader
    cosmic-store
  ];
};
}
