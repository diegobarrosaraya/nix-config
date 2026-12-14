{ ... }:
{
  flake.modules.homeManager.desktop-rustdesk =
{ config, lib, pkgs, ... }:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  # Every client uses cobalto (Pi-hole resolves *.minerales.network to its tailnet IP), never rustdesk.com.
  client = {
    custom-rendezvous-server = "rustdesk.minerales.network";
    relay-server = "rustdesk.minerales.network";
    # Public key of cobalto's hbbs (/var/lib/rustdesk/id_ed25519.pub). Without it clients report "Key mismatch".
    key = "LvWytT3kVs2bqiXHL0CP4Jsdwt3JgsmGfgXYBrgMC28=";
  };
  # lazulita is the only Mac and the only machine being controlled.
  host = {
    direct-server = "Y";
    direct-access-port = "21118";
    whitelist = "100.64.0.0/10,fd7a:115c:a1e0::/48";
    verification-method = "use-permanent-password";
    approve-mode = "password";
  };
  file =
    if isDarwin then
      "${config.home.homeDirectory}/Library/Preferences/com.carriez.RustDesk/RustDesk2.toml"
    else
      "${config.xdg.configHome}/rustdesk/RustDesk2.toml";
  args = lib.mapAttrsToList (k: v: "${k}=${v}") (client // lib.optionalAttrs isDarwin host);
in
{
  # On the Mac the app is a Homebrew cask (parts/darwin/lazulita.nix).
  home.packages = lib.optional (!isDarwin) pkgs.rustdesk-flutter;

  # A running RustDesk keeps its old settings until it restarts.
  home.activation.rustdeskOptions = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pkgs.python3}/bin/python3 -I ${./_rustdesk-options.py} ${lib.escapeShellArg file} ${lib.escapeShellArgs args}
  '';
};
}
