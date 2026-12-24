{
  description = "My personal nix config";
  inputs = {

    hardware.url = "github:nixos/nixos-hardware";
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree.url = "github:vic/import-tree";
    impermanence.url = "github:nix-community/impermanence";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix.url = "github:danth/stylix";

    # Helium is not in nixpkgs. Third-party flake that wraps the upstream AppImage.
    helium = {
      url = "github:AlvaroParker/helium-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Desktop stack for rubi. No nixpkgs.follows: the cachix branches only hit their binary caches with their own pins.
    noctalia.url = "github:noctalia-dev/noctalia/cachix";
    umbriel.url = "github:noctalia-dev/umbriel/cachix";
    luciole.url = "github:noctalia-dev/luciole";
    noctalia-greeter.url = "github:noctalia-dev/noctalia-greeter";

    # Official Noctalia plugins, pinned by flake.lock and used as a read-only `path` source (no flake.nix). The community repo is too large to pin over a slow link, so Noctalia fetches it itself.
    noctalia-plugins = {
      url = "github:noctalia-dev/official-plugins";
      flake = false;
    };
    # Bitbucket pull request plugin for Noctalia (package + home-manager module).
    noctalia-bitbucket = {
      url = "github:diegobarrosaraya/noctalia-bitbucket";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Orca agents plugin for Noctalia (package + home-manager module). Local until the repo is published.
    noctalia-orca = {
      url = "git+file:///home/diego/Projects/Personal/noctalia-orca";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # CLI behind the Noctalia ai-usagebar plugin. Not in nixpkgs.
    ai-usagebar = {
      url = "github:akitaonrails/ai-usagebar";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    vital-presets = {
      url = "github:Miserlou/VitalPresets";
      flake = false;
    };

    # /beta tracks Zen's stable releases (tags like 1.24.2b). The default
    # branch also moves on twilight pre-releases. The module is still
    # homeModules.beta: that is the name the flake uses for the stable build.
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake/beta";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    nixvirt = {
      url = "github:AshleyYakeley/NixVirt";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixgl = {
      url = "github:guibou/nixGL";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };


    pretty-mermaid-skills = {
      url = "github:imxv/Pretty-mermaid-skills";
      flake = false;
    };

    # Skill repos flattened into <name>/SKILL.md dirs by pkgs/extra-skills.
    i-have-adhd = {
      url = "github:ayghri/i-have-adhd";
      flake = false;
    };

    humanizer = {
      url = "github:blader/humanizer";
      flake = false;
    };

    pocock-skills = {
      url = "github:mattpocock/skills";
      flake = false;
    };

    impeccable = {
      url = "github:pbakaus/impeccable";
      flake = false;
    };

    # Claude Code plugins for the Hermes-driven coding agents. Loaded with
    # --plugin-dir from the store (see ai/hermes-agent.nix), so no runtime install.
    # superpowers is pinned to the official marketplace's sha.
    superpowers = {
      url = "github:obra/superpowers/bb92a77741419a4ab5f06e711a283343f1ada0c3";
      flake = false;
    };
    ponytail = {
      url = "github:DietrichGebert/ponytail/2961b52fc1fe6a5a87c7a959a79512e5c2f3ffe5";
      flake = false;
    };

    # Second nixpkgs, used only for claude-agent-acp so the main pin stays put.
    nixpkgs-acp.url = "github:nixos/nixpkgs/nixos-unstable";

    # Third nixpkgs, used only for yt-dlp in Music Assistant on cobalto. yt-dlp 2026.10.21 cannot solve
    # YouTube's player JS (deno error addOnDisposeCallback); 2026.11.23 can. Do not move the main pin.
    nixpkgs-ytdlp.url = "github:nixos/nixpkgs/nixos-unstable";

    ai-tooling = {
      url = "github:diegobarrosaraya/nix-ai-tooling";
    };

    private-config = {

      url = "git+ssh://git@github.com/diegobarrosaraya/nix-private-config.git";
      flake = true;
    };

    # zennotes-server lives here now. No flake, but its default.nix takes pkgs.
    znserver = {
      url = "github:ZenNotes/znserver";
      flake = false;
    };

    nix-on-droid = {
      url = "github:nix-community/nix-on-droid/release-24.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hermes-agent.url = "github:NousResearch/hermes-agent";

    teams-calls-fetcher = {
      url = "github:diegobarrosaraya/teams-calls-fetcher";
    };

  };

  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.flake-parts.flakeModules.modules
        (inputs.import-tree ./parts)
      ];
    };
}
