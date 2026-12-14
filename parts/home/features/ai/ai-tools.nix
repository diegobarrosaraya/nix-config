{ ... }:
{
  flake.modules.homeManager.ai-ai-tools =
{
  config,
  lib,
  pkgs,
  customPkgs,
  inputs,
  ...
}:
{
  # Claude Code
  programs.claude-code-config.enable = true;

  # mermaid-cli (mmdc) renders diagrams to PNG for guides, next to the pretty-mermaid skill.
  # ai-usagebar reads plan usage for every tool and profile; the Noctalia ai-usagebar plugin runs it by name.
  home.packages = [
    pkgs.pi-coding-agent pkgs.mermaid-cli pkgs.grok-build pkgs.acli
    customPkgs.twg-cli # Atlassian Teamwork Graph CLI; `twg login` once per machine
  ]
  # Only the Noctalia bar on Linux reads it; on the Mac it is a long Rust build for nothing.
  ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    # nixpkgs now sets LIBSQLITE3_SYS_USE_PKG_CONFIG=1 for every Rust build, so the
    # crate needs a system sqlite (upstream's package expects the bundled one).
    (inputs.ai-usagebar.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.pkg-config ];
      buildInputs = (old.buildInputs or [ ]) ++ [ pkgs.sqlite ];
    }))
  ];
  # pi reads user MCP servers from here (standard format); only the notes vault.
  home.file.".pi/agent/mcp.json".text = builtins.toJSON {
    mcpServers = { inherit (config.programs.mcp-config.standardFormat.mcpServers) notes; };
  };

  programs.claude-code-config = {
    # Impeccable agents
    extraAgentSources = [ "${inputs.impeccable}/.claude/agents" ];

    enabledPlugins = {
      "superpowers@claude-plugins-official" = true;
      "ponytail@ponytail" = true;
    };

    extraKnownMarketplaces = {
      ponytail = {
        source = {
          source = "github";
          repo = "DietrichGebert/ponytail";
        };
      };
    };

    # The plain `claude` command is the personal profile: no work servers
    # (jira, confluence, tempo). The global prompt tells agents to use the
    # nixos and github MCPs and a browser, so keep those. Work servers go to
    # named profiles (`claude-<name>`), see the private repo.
    defaultMcpServers = {
      inherit (config.programs.mcp-config.standardFormat.mcpServers)
        notes nixos github playwright playwright-sandbox;
    };
  };

  # Extra profiles: ~/.config/claude-code-<name>, launched via claude-<name>.
  # They do not inherit the default profile's MCP servers.
  programs.claude-code-config.profiles = {
    # Plugins are per profile too, so repeat the default set here.
    personal = {
      inherit (config.programs.claude-code-config) enabledPlugins extraKnownMarketplaces;
      # No work servers (jira, confluence, tempo). The global prompt tells
      # agents to use the nixos and github MCPs and a browser, so keep those.
      mcpServers = {
        inherit (config.programs.mcp-config.standardFormat.mcpServers)
          notes nixos github playwright playwright-sandbox;
      };
    };
    sr = {
      # Full shared set plus the extras (mirrors the module's own merge).
      mcpServers =
        config.programs.mcp-config.standardFormat.mcpServers
        // config.programs.claude-code-config.extraMcpServers;
      
      # Plugins are per profile too, so repeat the default set here.
      inherit (config.programs.claude-code-config) enabledPlugins extraKnownMarketplaces;
    };
  };

  # Cursor
  programs.cursor-config.enable = true;

  # Antigravity
  programs.antigravity-config.enable = true;

  # Skills
  programs.ai-skills = {
    enable = true;
    # Not every host keeps the vault at ~/Notes (cobalto: /srv/media/Obsidian/obsidiana).
    vaultSkillsDir = "${config.custom.notesVault}/AI/Skills";

    extraSkillSources = [
      "${inputs.impeccable}/.claude/skills"
      "${customPkgs.pretty-mermaid-skill}"
      "${customPkgs.extra-skills}"
      "${customPkgs.twg-cli}/share/twg-skills"
    ];
  };

  # System prompt
  programs.ai-system-prompt.enable = true;

  # The Herdr phone app only lists herdr-core terminals, so typing `claude` (or a
  # profile launcher) starts it there and attaches. hc runs programs with the
  # core's environment: reload env.nu for the work MCP secrets, and pass the
  # config dir through.
  programs.nushell.extraConfig = ''
    def --wrapped hc-claude [prog: string, ...args] {
      let direct = [-p --print -v --version -h --help mcp config update doctor install plugin auth agents setup-token]
      if ("HC_TERMINAL_ID" in $env) or ($args | any {|a| $a in $direct }) {
        ^$prog ...$args
      } else {
        let cfg = if "CLAUDE_CONFIG_DIR" in $env { [$"CLAUDE_CONFIG_DIR=($env.CLAUDE_CONFIG_DIR)"] } else { [] }
        let t = (^hc run --bg --rm --json -- env ...$cfg nu --env-config $nu.env-path ${pkgs.writeText "hc-exec.nu" "def --wrapped main [prog: string, ...args] { exec $prog ...$args }"} $prog ...$args | from json)
        ^hc attach $t.address
      }
    }
    ${lib.concatMapStrings (name: ''
      def --wrapped ${name} [...args] { hc-claude ${name} ...$args }
    '') ([ "claude" ] ++ map (p: "claude-${p}") (lib.attrNames config.programs.claude-code-config.profiles))}
  '';
};
}
