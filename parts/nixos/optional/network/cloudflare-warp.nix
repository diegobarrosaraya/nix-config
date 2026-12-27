{ ... }:
{
  flake.modules.nixos.network-cloudflare-warp =
    { lib, pkgs, ... }:

    {
      # warp-svc 2026.8 parses the systemd version as "<major>.<minor>-<suffix>" and fails on nixpkgs'
      # plain "262.2". It then skips systemd-resolved, never points DNS at its proxy, and its own
      # connectivity check ends in DNSLookupFailed. A dash in the version tag satisfies the parser.
      # shortcut: rebuilds systemd, drop this once WARP parses a version without a dash.
      systemd.package = pkgs.systemd.overrideAttrs (old: {
        mesonFlags =
          (lib.filter (f: !(lib.hasPrefix "-Dversion-tag=" f)) old.mesonFlags)
          ++ [ (lib.mesonOption "version-tag" "${old.version}-nix") ];
      });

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
