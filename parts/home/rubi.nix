{ config, ... }@top:
{
  flake.modules.homeManager.rubi =
    {
      config,
      lib,
      pkgs,
      inputs,
      customPkgs,
      desktop ? null,
      privateConfig ? { },
      ...
    }:
    let
      litellmFree = import ./features/ai/_litellm-free.nix {
        inherit lib;
        url = "http://cobalto:4000/v1";
      };
      # Helium renders at the wrong size on Umbriel without an explicit scale.
      heliumScaled = pkgs.symlinkJoin {
        name = "helium-scaled";
        paths = [ inputs.helium.packages.${pkgs.stdenv.hostPlatform.system}.default ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = "wrapProgram $out/bin/helium --add-flags --force-device-scale-factor=1.0";
      };
    in
    {
      home.file = litellmFree.pi;

      programs.eilmeldung = {
        enable = true;
        settings.login_setup = {
          login_type = "direct_password";
          provider = "miniflux";
          url = "https://rss.minerales.network";
          user = "admin";
          password = "cmd:cat /run/secrets/miniflux-password";
        };
      };

      custom.git.signingKey = "~/.ssh/keys/git_ed25519.pub";

      # The notes MCP goes to cobalto's server, as Hermes here already does.
      custom.notesServer = "https://notes.minerales.network";

      colorscheme.mode = "dark";
      colorscheme.type = "colors";
      colorscheme.iconFolderColor = "black";
      # The base is dark; `theme light|dark|toggle` switches to this one and back.
      colorscheme.specialisations.light = {
        type = "google-light";
        mode = "light";
      };

      imports = with top.config.flake.modules.homeManager; [
        global
        cli
        cli-rmpc
        cli-zathura
        desktop-common
        desktop-umbriel
        desktop-zennotes-theme
        desktop-rustdesk
        ai
      ];

      home.packages = [
        customPkgs.coderabbit-cli
        pkgs.zennotes-desktop
        pkgs.herdr-desktop # every terminal in it runs on herdr-core, so the phone app lists it
        customPkgs.orca
        heliumScaled
        customPkgs.zennotes-cli
        pkgs.insync
        pkgs.nodejs_24
      ];

      # Same pattern as OBSIDIAN in syncthing.nix; Insync's folder is set per account (`insync account add -p`)
      xdg.userDirs.extraConfig.DRIVES = "${config.home.homeDirectory}/Drives";

      systemd.user.services.insync = {
        Unit = {
          Description = "Insync";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
        };
        Service = {
          # `insync start` daemonizes out of reach of systemd's PID tracking, so keep the unit
          # active after the launcher exits; otherwise systemd cleans up the cgroup and kills the daemon
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${pkgs.insync}/bin/insync start";
          ExecStop = "${pkgs.insync}/bin/insync quit";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      programs.nushell.shellAliases.hermes-cobalto = "ssh -t cobalto sudo -u hermes /run/current-system/sw/bin/hermes-tui";
      # Hermes on this machine (ai-hermes-agent, laptop variant).
      programs.nushell.shellAliases.hermes = "sudo -u hermes /run/current-system/sw/bin/hermes-tui";
      programs.nushell.shellAliases.hermes-kanban = "sudo -u hermes /run/current-system/sw/bin/hermes-kanban";

      # Orca starts this account's launcher, not plain claude. rubi has no NVIDIA launcher.
      programs.orca-config.agents = privateConfig.rubiOrcaAgents or { };

      # Work account for coding jobs (claude-<name> launcher, token from sops). Only the
      # accounts rubi may use, from the private repo. Hermes wrappers: ai/hermes-agent.nix.
      programs.claude-code-config = {
        acpPackage =
          (import inputs.nixpkgs-acp {
            system = pkgs.stdenv.hostPlatform.system;
            config.allowUnfree = true;
          }).claude-agent-acp;
        profiles = lib.mapAttrs (
          _: p:
          lib.recursiveUpdate p {
            mcpServers = { inherit (config.programs.mcp-config.standardFormat.mcpServers) notes; };
          }
        ) (privateConfig.rubiClaudeProfiles or { });
      };

      # ZenNotes replaced Obsidian. Home-manager's Obsidian module linked four
      # files into ~/Notes/.obsidian. Dropping the module would delete them, and
      # Syncthing would carry the deletion to cobalto and grafito, so they are
      # turned into plain copies first; home-manager only removes its own links.
      # shortcut: one-time migration, delete after rubi has switched once.
      home.activation.keepObsidianVaultFiles = lib.hm.dag.entryBefore [ "linkGeneration" ] ''
        for f in app.json appearance.json community-plugins.json "snippets/Stylix Config.css"; do
          p="$HOME/Notes/.obsidian/$f"
          if [ -L "$p" ] && [[ "$(readlink "$p")" == /nix/store/* ]]; then
            run cp --remove-destination "$(readlink -f "$p")" "$p"
            run chmod u+w "$p"
          fi
        done
      '';

      gtk.gtk3.bookmarks = [
        "file://${config.home.homeDirectory}/Documents"
        "file://${config.home.homeDirectory}/Downloads"
        "file://${config.home.homeDirectory}/Pictures"
        "file://${config.home.homeDirectory}/Projects"
        "file:///mnt/cobalto/media Cobalto media"
        "file:///mnt/cobalto/storage Cobalto storage"
      ];

      # ============================================================================
      # OpenCode - Single unified profile
      # ============================================================================
      programs.opencode-config = {
        enable = true;

        # Disable separate provider packages
        opencodeGo.enable = false;
        opencodeZen.enable = false;

        # Merge work config if available, plus OpenCode V2 plugins.
        extraConfig = lib.recursiveUpdate (privateConfig.opencodeConfig or { }) {
          plugins = [
            "superpowers@git+https://github.com/obra/superpowers.git"
            "@dietrichgebert/ponytail"
          ];
        };

        # Telegram notifications
        channels.telegram.enable = true;
        notifications.telegram = {
          enable = true;
          enableShellHook = false;
        };

        # Single profile named "default"
        profiles.default = {
          scriptName = "ocs";

          mcpServers = [
            "nixos"
            "github"
            "playwright"
            "notes"
          ];

          # big-pickle stays the default: this profile also loads work config, and
          # the LiteLLM free pool on cobalto includes providers that train on
          # prompts. The pool is added as a provider to pick by hand.
          config = lib.recursiveUpdate {
            model = "opencode/big-pickle";
            small_model = "opencode/big-pickle";

            # Providers
            provider = {
              "opencode" = {
                npm = "@ai-sdk/openai-compatible";
                name = "OpenCode Zen";
                options = {
                  baseURL = "https://opencode.ai/zen/v1";
                  apiKey = "{env:OPENCODE_API_KEY}";
                };
                models."big-pickle" = {
                  name = "Big Pickle";
                };
              };

              "opencode-go" = {
                npm = "@ai-sdk/openai-compatible";
                name = "OpenCode Go";
                options = {
                  baseURL = "https://opencode.ai/zen/go/v1";
                  apiKey = "{env:OPENCODE_API_KEY}";
                };
                models = {
                  "deepseek-v4-pro" = {
                    name = "DeepSeek V4 Pro";
                  };
                  "deepseek-v4-flash" = {
                    name = "DeepSeek V4 Flash";
                  };
                  "kimi-k2.6" = {
                    name = "Kimi K2.6";
                  };
                };
              };

              "local-llm" = {
                npm = "@ai-sdk/openai-compatible";
                name = "Local LLM (Ollama)";
                options = {
                  baseURL = "http://localhost:11434/v1";
                  apiKey = "ollama";
                };
                models = {
                  "qwen3:4b" = {
                    name = "Qwen3 4B (local, fast)";
                    limit = {
                      context = 32768;
                      output = 8192;
                    };
                  };
                  "qwen2.5-coder:7b" = {
                    name = "Qwen2.5 Coder 7B (local, code)";
                    limit = {
                      context = 32768;
                      output = 8192;
                    };
                  };
                  "qwen2.5-coder:14b" = {
                    name = "Qwen2.5 Coder 14B (local, strong code)";
                    limit = {
                      context = 32768;
                      output = 8192;
                    };
                  };
                  "deepseek-r1:8b" = {
                    name = "DeepSeek R1 8B (local, reasoning)";
                    limit = {
                      context = 16384;
                      output = 8192;
                    };
                  };
                };
              };
            }
            // (privateConfig.opencodeProviders or { });

            # Agent configuration
            agent = {
              title.model = "opencode/big-pickle";
              summary.model = "opencode/big-pickle";
              compaction.model = "opencode/big-pickle";
              plan.model = "opencode/big-pickle";
              build.model = "opencode/big-pickle";
              general.model = "opencode/big-pickle";

              # Subagents for heavy tools
              browser = {
                description = "Web/browser automation via Playwright MCP.";
                mode = "subagent";
                tools."playwright_*" = true;
              };
              github = {
                description = "GitHub operations via the GitHub MCP server.";
                mode = "subagent";
                tools."github_*" = true;
              };
            };

            # Disable heavy tools globally, subagents use them
            tools = {
              "github_*" = false;
              "playwright_*" = false;
            };
          } { inherit (litellmFree.opencode) provider; };
        };

        # Dispatcher maps profile to script
        dispatcher.contexts.default = {
          scriptName = "ocs";
          apiKeyEnvVar = "OPENCODE_API_KEY";
        };

        # Secret environment
        secretEnv = (privateConfig.workSecretEnv or { }) // {
          OPENCODE_API_KEY = "/run/secrets/opencode-api-key";
        };

        # Custom commands
        commands = {
          "review" = ''
            ---
            description: Run CodeRabbit AI review on uncommitted changes or against base branch
            argument-hint: "[--type uncommitted | --base main]"
            tools:
              bash: true
            ---
            <objective>
            Run CodeRabbit CLI review on the current workspace.
            </objective>

            <context>
            User arguments: $ARGUMENTS
            </context>

            <process>
            1. Parse $ARGUMENTS:
               - If `--type uncommitted` or no flag: `cr review --agent --type uncommitted`
               - If `--base <branch>`: `cr review --agent --base <branch>`
               - Otherwise: `cr review --agent --type uncommitted`
            2. Run the command and capture JSON output
            3. Present findings in three tiers: **Critical**, **Warning**, **Info**
            4. If user asks to fix issues, apply them directly
            </process>
          '';
        };
      };

      # ============================================================================
      # Claude Code
      # ============================================================================
      programs.claude-code-config.commands = {
        "review" = {
          description = "Run CodeRabbit AI review on uncommitted changes or against base branch";
          prompt = "Run `cr review --agent --type uncommitted` and present findings as Critical/Warning/Info tiers.";
        };
      };

      # ============================================================================
      # Skills
      # ============================================================================
      programs.ai-skills.enable = true;
    }

  ;
}
