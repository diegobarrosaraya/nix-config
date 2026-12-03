{ inputs, ... }:
{
  flake.modules.nixos.desktop-environments-umbriel =
    { pkgs, ... }:
    let
      inherit (pkgs.stdenv.hostPlatform) system;
    in
    {
      imports = [
        inputs.umbriel.nixosModules.default
        inputs.noctalia.nixosModules.default
        inputs.luciole.nixosModules.default
        inputs.noctalia-greeter.nixosModules.default
      ];

      programs.umbriel = {
        enable = true;
        package = inputs.umbriel.packages.${system}.default;
      };

      # Noctalia starts from Umbriel's `general.autostart` (home module), not from a systemd
      # unit. Do not also set `systemd.enable` here: a second start path would define it twice.
      programs.noctalia = {
        enable = true;
        package = inputs.noctalia.packages.${system}.default;
        # NetworkManager, Bluetooth, UPower and power profiles, which the bar widgets read.
        recommendedServices.enable = true;
      };

      programs.luciole = {
        enable = true;
        package = inputs.luciole.packages.${system}.default;
      };

      # The greeter module sets up greetd itself. Do not set greetd's default_session.command.
      services.displayManager.noctalia-greeter = {
        enable = true;
        package = inputs.noctalia-greeter.packages.${system}.default;
        settings.session.default = "umbriel";
        # Noctalia's "Sync Now" runs pkexec; with no polkit agent in the Umbriel session the
        # prompt never shows. This rule skips it for diego only (needs Noctalia newer than 5.0.1).
        passwordless-sync-users = [ "diego" ];
      };

      services.gnome.gnome-keyring.enable = true;
      security.pam.services.greetd.enableGnomeKeyring = true;

      # The Noctalia screen_recorder plugin shells out to gpu-screen-recorder (setcap wrapper for
      # promptless capture) and uses slurp to pick a region.
      programs.gpu-screen-recorder.enable = true;

      environment.systemPackages = [
        pkgs.wl-clipboard
        pkgs.slurp
      ];

      # Only root may use these caches. A user `nix build` compiles Noctalia and Umbriel;
      # rebuild with `sudo nixos-rebuild switch --flake .#rubi --accept-flake-config`.
      nix.settings = {
        extra-substituters = [
          "https://noctalia.cachix.org"
          "https://umbriel.cachix.org"
        ];
        extra-trusted-public-keys = [
          "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
          "umbriel.cachix.org-1:JfNq/2yg2S6D6z4Z2dVSZrZlDPQTKtexB6GAVLD98nw="
        ];
      };
    };
}
