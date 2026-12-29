{ ... }:
{
  flake.modules.homeManager.cli-ssh =
{
  config,
  lib,
  pkgs,
  isNixOnDroid ? false,
  ...
}:
let
  inherit (lib) concatStringsSep mapAttrsToList mkIf;

  keys = {
    diego = "~/.ssh/keys/id_ed25519";
    git = "~/.ssh/keys/git_ed25519";
  };

  allKeys = keys // config.custom.ssh.extraKeys;

  hasSystemd = pkgs.stdenv.hostPlatform.isLinux && !(isNixOnDroid || pkgs.stdenv.hostPlatform.isAndroid or false);

  addAllScript = pkgs.writeShellScript "ssh-add-all" (
    concatStringsSep "\n" (
      mapAttrsToList (name: path: ''
        ${pkgs.openssh}/bin/ssh-add ${path} >/dev/null 2>&1 || true
      '') allKeys
    )
  );
in
{
  # Lets a private module add key files to the agent without naming them in this public repo.
  options.custom.ssh.extraKeys = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    default = { };
    description = "Extra key name to private key path, loaded into the agent at login.";
  };

  config = {
  programs.ssh = {
    enable = true;

    # Points at the user-owned copy made by sshConfigCopies, not the store link.
    includes = [ "~/.ssh/omnistation-config.copy" ];

    enableDefaultConfig = false;

    settings = {
      "*" = {
        AddKeysToAgent = "yes";
        IdentitiesOnly = true;
      };

      cobalto = {
        HostName = "100.69.115.53";
        IdentityFile = keys.diego;
      };
      "rubi lazulita *.mineral.network" = {
        IdentityFile = keys.diego;
      };

      jade = {
        HostName = "192.168.1.36";
        Port = 8022;
        User = "nix-on-droid";
        IdentityFile = keys.diego;
      };
      jade-usb = {
        HostName = "127.0.0.1";
        Port = 8022;
        User = "nix-on-droid";
        IdentityFile = keys.diego;
      };

      "github.com" = {
        User = "git";
        IdentityFile = keys.git;
      };

      amatista = {
        HostName = "146.235.245.77";
        User = "opc";
        IdentityFile = keys.diego;
      };
      azabache = {
        HostName = "146.181.58.241";
        User = "opc";
        IdentityFile = keys.diego;
      };
    };
  };

  # ssh refuses a config file owned by anyone but the user or root. Inside a user
  # namespace (Orca is an AppImage, so its terminals and agent chats run in bubblewrap)
  # root-owned store files show as owned by nobody, and every ssh and git push fails with
  # "Bad owner or permissions on ~/.ssh/config". So ~/.ssh/config and the included
  # omnistation fragment are real files owned by the user, copied from the store at switch.
  # force lets the next switch replace the copy with a link again before it is re-copied.
  home.file.".ssh/config".force = true;
  home.activation.sshConfigCopies = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    __copy() {
      if [ -e "$1" ]; then
        run ${pkgs.coreutils}/bin/install -m 600 "$(${pkgs.coreutils}/bin/readlink -f "$1")" "$2.tmp"
        run ${pkgs.coreutils}/bin/mv -f "$2.tmp" "$2"
      else
        run ${pkgs.coreutils}/bin/rm -f "$2"
      fi
    }
    if [ -L "$HOME/.ssh/config" ]; then __copy "$HOME/.ssh/config" "$HOME/.ssh/config"; fi
    __copy "$HOME/.ssh/omnistation-config" "$HOME/.ssh/omnistation-config.copy"
    unset -f __copy
  '';

  services.ssh-agent.enable = true;

  systemd.user.services.ssh-add = mkIf hasSystemd {
    Unit = {
      Description = "Register SSH keys into the agent at login";
      After = [ "ssh-agent.service" ];
      Requires = [ "ssh-agent.service" ];
    };
    Install.WantedBy = [ "default.target" ];
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      Environment = "SSH_AUTH_SOCK=%t/ssh-agent";
      ExecStart = addAllScript;
    };
  };

  launchd.agents.ssh-add = mkIf pkgs.stdenv.hostPlatform.isDarwin {
    enable = true;
    config = {
      RunAtLoad = true;
      ProgramArguments = [ (toString addAllScript) ];
    };
  };

  programs.nushell.extraConfig = ''
    def ssh-add-all [] {
    ${concatStringsSep "\n" (mapAttrsToList (name: path: "    ssh-add ${path}") allKeys)}
    }
  '';
  };
}
;
}
