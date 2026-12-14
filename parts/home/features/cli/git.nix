{ ... }:
{
  flake.modules.homeManager.cli-git =
{ config, lib, pkgs, ... }:
{
  # Signing needs the key in the agent, so only hosts that hold the git key set this.
  options.custom.git.signingKey = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "Public key file used to sign commits over ssh. Null leaves signing off.";
  };

  config.programs.git = {
    enable = true;
    package = pkgs.gitFull;
    signing =
      if config.custom.git.signingKey == null then
        { format = null; }
      else
        {
          format = "ssh";
          key = config.custom.git.signingKey;
          signByDefault = true;
        };

    # Identity by repo, so no repo falls back to the wrong one. Personal: ~/Projects/Personal or a remote
    # on Diego's own GitHub owners. Work: ServiceRocket folders and remotes (customer folders are added in
    # nix-private-config). Any other repo gets the empty identity below, and git refuses to commit with an
    # empty name: set one in that repo with `git config user.name/user.email`. Work is listed last, so it
    # wins if a repo matches both. checks.git-identity tests this.
    includes =
      let
        id = user: map (condition: { inherit condition; contents = { inherit user; }; });
      in
      id { name = "DiegoBarrosA"; email = "git@diegobarrosaraya.com"; } (
        [ "gitdir:~/Projects/Personal/" ]
        ++ lib.concatMap (owner: [
          "hasconfig:remote.*.url:https://github.com/${owner}/**"
          "hasconfig:remote.*.url:git@github.com:${owner}/**"
          "hasconfig:remote.*.url:ssh://git@github.com/${owner}/**"
        ]) [ "diegobarrosaraya" "DiegoBarrosA" ]
      )
      ++ id { name = "Diego Barros"; email = "diego.barros@servicerocket.com"; } [
        "gitdir:~/Projects/ServiceRocket/"
        "hasconfig:remote.*.url:git@*bitbucket.org:servicerocket-coe/**"
        "hasconfig:remote.*.url:https://*bitbucket.org/servicerocket-coe/**"
      ];

    ignores = [
      ".direnv"
      "result"
    ];

    settings = {

      url."https://github.com/" = {
        insteadOf = "git://github.com/";
      };
      alias = {
        pushall = "!git remote | xargs -L1 git push --all";
        graph = "log --decorate --oneline --graph";
      };
      credential = {
        "https://github.com".helper = [
          ""
          "!${pkgs.gh}/bin/gh auth git-credential"
        ];
        "https://gist.github.com".helper = [
          ""
          "!${pkgs.gh}/bin/gh auth git-credential"
        ];
      };
      # Empty on purpose: it also hides the system-wide Hermes identity from diego. See includes above.
      user = {
        name = "";
        email = "";
      };
      init = {
        feature.manyFiles = true;
        init.defaultBranch = "main";
      };
      lfs = {
        enable = true;
      };

    };
  };
}
;
}
