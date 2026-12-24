{ ... }:
{
  flake.modules.homeManager.ai-orca-config =
{ config, lib, pkgs, privateConfig ? { }, ... }:
let
  cfg = config.programs.orca-config;
in
{
  options.programs.orca-config = {
    agents = lib.mkOption {
      default = privateConfig.orcaAgents or { };
      description = ''
        Per-agent settings merged into Orca's settings database at activation.
        Orca keeps one setting per agent, not per bot. Customer values come
        from the private repo (orcaAgents). Values are stored as plain JSON, so
        no secrets: a launcher such as claude-<name> reads its token itself.
      '';
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          command = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Program Orca starts for this agent. A bare name: Orca refuses variables and pipes.";
          };
          env = lib.mkOption {
            type = lib.types.attrsOf lib.types.str;
            default = { };
            description = "Environment variables for this agent.";
          };
        };
      });
    };
    dataFile = lib.mkOption {
      type = lib.types.str;
      # Orca 1.4.312 and later; older versions used orca-data.json in the same folder.
      default = "${config.xdg.configHome}/orca/profiles/local-default/profile-state.db";
      description = "Orca's profile database. The merge skips it until Orca has created it, and while Orca has it open.";
    };
  };

  # shortcut: the merge writes Orca's private database layout and skips while Orca runs.
  # Recheck _orca-merge.nix on each Orca bump; upgrade to a managed profile if Orca adds one.
  config = lib.mkIf (cfg.agents != { }) {
    home.activation.orcaConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${import ./_orca-merge.nix { inherit pkgs lib; inherit (cfg) agents; }} ${lib.escapeShellArg cfg.dataFile}
    '';
  };
};
}
