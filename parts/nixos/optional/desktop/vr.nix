{ ... }:
{
  flake.modules.nixos.desktop-vr =
    { pkgs, ... }:
    {
      # WiVRn streams the desktop to the Quest; WayVR puts Wayland windows in VR.
      services.wivrn = {
        enable = true;
        openFirewall = true;
        # Started from the headset app or `systemctl --user start wivrn` when needed.
        autoStart = false;
        highPriority = true;
      };
      environment.systemPackages = [ pkgs.wayvr ];
      # WiVRn injects the headset's keyboard and mouse through /dev/uinput.
      hardware.uinput.enable = true;
      users.users.diego.extraGroups = [ "uinput" ];
    };
}
