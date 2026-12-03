{ ... }:
{
  flake.modules.nixos.network-cloudflare-warp =
    { pkgs, ... }:

    {
      # Cloudflare One client (warp-svc + warp-cli). Enrollment is interactive
      # (browser SSO), so it is not declared here; see the private notes.
      services.cloudflare-warp = {
        enable = true;
        openFirewall = true;
        # Headless: the Noctalia warp plugin and waybar drive warp-cli, so drop the tray GUI
        # that the same package ships (binary, launcher entries and its user service).
        package = pkgs.cloudflare-warp.overrideAttrs (old: {
          postInstall = (old.postInstall or "") + ''
            rm -f $out/bin/warp-taskbar $out/bin/.warp-taskbar-wrapped \
                  $out/share/applications/com.cloudflare.warp.desktop \
                  $out/share/applications/com.cloudflare.WarpTaskbar.desktop \
                  $out/lib/systemd/user/warp-taskbar.service
          '';
        });
      };
    };
}
