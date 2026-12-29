{ config, inputs, ... }:
let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  lib = inputs.nixpkgs.lib;
  hermes = config.flake.nixosConfigurations.cobalto.config.services.hermes-agent;
  # Former team roles (removed 2026.W52). AGENTS.md must not send cards to one
  # unless a profile of that name is declared again.
  roles = [ "planner" "coder-light" "coder-heavy" "reviewer" "tester" "security" "integrator" ];
in
{
  # Hermes must have one path for code work: the claude-<name> CLI. A generated
  # AGENTS.md that points at delegate_task caused the failed handover of 2026-10-29.
  flake.checks.x86_64-linux.hermes-agents-md =
    pkgs.runCommand "hermes-agents-md"
      {
        agentsMd = hermes.documents."AGENTS.md";
        disabled = builtins.toJSON hermes.settings.agent.disabled_toolsets;
        declared = lib.concatStringsSep "\n" (builtins.attrNames hermes.profiles);
        passAsFile = [ "agentsMd" ];
      }
      ''
        # Only the "Never use ..." rule may name these tools.
        if grep -nE 'delegate_task|execute_code|acp_command' "$agentsMdPath" | grep -v 'Never use'; then
          echo "AGENTS.md points at delegate_task, execute_code or acp_command for code work" >&2
          exit 1
        fi
        for t in delegation code_execution; do
          echo "$disabled" | grep -q "\"$t\"" || { echo "agent.disabled_toolsets lacks $t" >&2; exit 1; }
        done
        # A role named in backticks that no profile declares sends a card to nobody.
        for r in ${lib.concatStringsSep " " roles}; do
          if grep -q "\`$r\`" "$agentsMdPath" && ! echo "$declared" | grep -qx "$r"; then
            echo "AGENTS.md mentions role $r, which is not a declared profile" >&2
            exit 1
          fi
        done
        touch $out
      '';

  # Profile names become directory names and CLI arguments, and each soul is
  # copied at boot: a bad name or missing file must fail at build time.
  flake.checks.x86_64-linux.hermes-profiles-names =
    let
      names = builtins.attrNames hermes.profiles;
      bad = builtins.filter (n: builtins.match "[a-z0-9][a-z0-9-]*" n == null) names;
      missing = builtins.filter (n: !builtins.pathExists hermes.profiles.${n}.soul) names;
    in
    assert bad == [ ] || throw "bad hermes profile names: ${toString bad}";
    assert missing == [ ] || throw "hermes profile soul missing: ${toString missing}";
    pkgs.runCommand "hermes-profiles-names" { } "touch $out";

  # A read-only profile must not get a shell or a path to other agents, and only
  # the integrator may carry credentials: both are cheap to break by a config edit.
  flake.checks.x86_64-linux.hermes-profiles-readonly =
    let
      lib = inputs.nixpkgs.lib;
      # Read-only profiles that may still list `terminal`: security runs the scan and three read-only git commands,
      # and its prompt limits it to those. The missing-cli rule still applies.
      terminalAllowed = [ "security" ];
      # Every attribute name under a value, at any depth, through lists too (fallback_providers is a list of attrsets).
      keys = v:
        if builtins.isAttrs v then lib.concatLists (lib.mapAttrsToList (k: x: [ k ] ++ keys x) v)
        else if builtins.isList v then lib.concatMap keys v
        else [ ];
      get = p: path: lib.attrByPath path [ ] hermes.profiles.${p}.settings;
      names = builtins.attrNames hermes.profiles;
      ro = builtins.filter (n: hermes.profiles.${n}.readOnly) names;
      # An unset cli list falls back to Hermes's hermes-cli preset, which includes terminal.
      cliOk = n: builtins.isList (lib.attrByPath [ "platform_toolsets" "cli" ] null hermes.profiles.${n}.settings);
      errs =
        (map (n: "${n}: readOnly profile must set platform_toolsets.cli to a list (the default preset includes terminal)")
          (builtins.filter (n: !cliOk n) ro))
        ++ (map (n: "${n}: readOnly profile lists terminal in platform_toolsets.cli")
          (builtins.filter (n: cliOk n && builtins.elem "terminal" (get n [ "platform_toolsets" "cli" ]) && !builtins.elem n terminalAllowed) ro))
        ++ lib.concatMap (n:
          map (t: "${n}: readOnly profile does not disable ${t}")
            (builtins.filter (t: !builtins.elem t (get n [ "agent" "disabled_toolsets" ])) [ "delegation" "code_execution" ])) ro
        ++ lib.concatMap (n:
          map (k: "${n}: credential-like key '${k}' in settings (only integrator may have one)")
            (builtins.filter (k: lib.hasInfix "credential" (lib.toLower k) || lib.hasInfix "token" (lib.toLower k))
              (keys hermes.profiles.${n}.settings)))
          (builtins.filter (n: n != "integrator") names);
    in
    assert errs == [ ] || throw "hermes-profiles-readonly: ${lib.concatStringsSep "; " errs}";
    pkgs.runCommand "hermes-profiles-readonly" { } "touch $out";

  # The security gate is a script because a weak model cannot be trusted to run
  # shell pipelines. Synthetic terms only: no real term may appear in the repo.
  # Each variant bakes in its own term file, like the shipped binary does.
  flake.checks.x86_64-linux.hermes-security-scan =
    let
      scanWith = args: "${import ../pkgs/hermes-security-scan.nix ({ inherit pkgs; } // args)}/bin/hermes-security-scan";
      # Padding, CRLF, a blank and a whitespace-only line, and a regex-special term.
      terms = pkgs.writeText "terms" "  ZZZ-fake-term-one  \r\nYYY-fake-term-two\r\n\r\n   \r\nq.w\\e*[r\r\n";
      blank = pkgs.writeText "blank" "\n  \r\n\n";
      scan = scanWith { inherit terms; };
      scanBlank = scanWith { terms = blank; };
      scanMissing = scanWith { terms = "/nonexistent"; };
      # A gitleaks that exits 1 without a report, like a fatal error does.
      scanBadLeaks = scanWith { inherit terms; gitleaks = pkgs.writeShellScriptBin "gitleaks" "exit 1"; };
    in
    pkgs.runCommand "hermes-security-scan"
      { nativeBuildInputs = [ pkgs.git ]; }
      ''
        export HOME=$PWD GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

        # run WANT SCAN ARGS...: output lands in ../out
        run() {
          want=$1; s=$2; shift 2
          set +e; "$s" "$@" > ../out 2>&1; rc=$?; set -e
          [ "$rc" = "$want" ] || { echo "FAIL: $* gave $rc, wanted $want"; cat ../out; exit 1; }
        }
        # The output must never carry term text.
        nofake() { if grep -qiE 'fake-term|q.w.e' ../out; then echo "FAIL: term text printed"; cat ../out; exit 1; fi; }

        git init -q repo && cd repo
        printf "hello\n" > a.txt
        git add a.txt && git commit -qm base && git tag base
        printf "world\n" >> a.txt
        git commit -qam clean
        run 0 ${scan} diff base
        grep -q "terms=3 matches=0 secrets=0" ../out

        # Mixed case and padded term
        printf "x\nzzz-FAKE-term-ONE here\n" >> a.txt
        git commit -qam dirty
        run 1 ${scan} diff base
        grep -qx "a.txt:4" ../out
        nofake

        # CRLF term still matches; regex characters match as fixed text only
        printf "yyy-fake-TERM-two\n" > b.txt
        printf '%s\n' 'xQ.W\E*[R' > c.txt
        printf "qXwe\n" > d.txt
        git add . && git commit -qm more
        run 1 ${scan} diff base
        grep -qx "b.txt:1" ../out
        grep -qx "c.txt:1" ../out
        if grep -q "^d.txt" ../out; then echo "FAIL: regex decoy matched"; exit 1; fi
        nofake

        # History mode prints COMMIT:FILE
        run 1 ${scan} history
        grep -qE '^[0-9a-f]{7}:b.txt$' ../out
        nofake

        # A binary file, with diff disabled by attribute, is still scanned
        git checkout -q -b bin base
        printf '*.bin -diff\n' > .gitattributes
        printf 'ab\0zzz-fake-term-one\0cd\n' > x.bin
        git add . && git commit -qm bin
        run 1 ${scan} diff base
        grep -q "x.bin" ../out
        nofake
        git checkout -q master 2>/dev/null || git checkout -q main

        # A deleted line holding a term is not a match
        git init -q ../repo2 && cd ../repo2
        printf "ok\nZZZ-fake-term-one\n" > a.txt
        git add a.txt && git commit -qm base && git tag base
        printf "ok\n" > a.txt
        git commit -qam del
        run 0 ${scan} diff base

        # A card must not be able to hide a secret from gitleaks. Fake AWS-style pair.
        mkleak() {
          git init -q "$1" && cd "$1"
          printf "base\n" > a.txt
          git add a.txt && git commit -qm base && git tag base
          printf 'aws_access_key_id = AKIAIOSFODNN7EXAMPLQ%s\naws_secret_access_key = wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEYQ\n' "$2" > cfg.ini
          git add cfg.ini && git commit -qm secret
          leak=$(git rev-parse HEAD)
        }
        mkleak ../repo3 ""
        run 1 ${scan} diff base
        grep -q "secrets=1" ../out
        printf '%s:cfg.ini:aws-access-token:1\n' "$leak" > .gitleaksignore
        git add .gitleaksignore && git commit -qm ignore
        run 1 ${scan} diff base
        grep -q "secrets=1" ../out
        git reset -q --hard HEAD~1
        printf '%s:cfg.ini:aws-access-token:1\n' "$leak" > .gitleaksignore
        run 1 ${scan} diff base
        grep -q "secrets=1" ../out
        mkleak ../repo4 " # gitleaks:allow"
        run 1 ${scan} diff base
        grep -q "secrets=1" ../out
        mkleak ../repo5 ""
        printf '[extend]\nuseDefault = true\n[allowlist]\npaths = ["cfg.ini"]\n' > .gitleaks.toml
        git add .gitleaks.toml && git commit -qm allow
        run 1 ${scan} diff base
        grep -q "secrets=1" ../out

        # The real base is a remote-tracking ref, which a plain bare clone drops
        mkleak ../repo6 ""
        git update-ref refs/remotes/origin/main base
        run 1 ${scan} diff origin/main
        grep -q "secrets=1" ../out
        # A base that is not an ancestor of HEAD scans nothing in gitleaks: fail closed
        git tag side
        git checkout -q -b other base
        printf "y\n" > y.txt && git add y.txt && git commit -qm other
        run 3 ${scan} diff side
        # An empty range is clean
        run 0 ${scan} diff HEAD
        grep -q "matches=0 secrets=0" ../out

        # A secret that exists only in a merge commit's conflict resolution
        git init -q ../repo7 && cd ../repo7
        printf "0\n" > f.txt
        git add f.txt && git commit -qm base && git tag base
        git checkout -q -b left && printf "L\n" > f.txt && git commit -qam left
        git checkout -q -b right base && printf "R\n" > f.txt && git commit -qam right
        git merge -q left >/dev/null 2>&1 || true
        printf 'aws_access_key_id = AKIAIOSFODNN7EXAMPLQ\naws_secret_access_key = wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEYQ\n' > f.txt
        git add f.txt && git commit -qm evil-merge
        run 1 ${scan} diff base
        grep -q "secrets=1" ../out || { cat ../out; exit 1; }
        run 1 ${scan} history
        grep -q "secrets=1" ../out || { cat ../out; exit 1; }
        cd ../repo2

        # Term text in a path or in commit metadata must be caught and named by identifier only.
        mkmeta() {
          git init -q "../$1" && cd "../$1"
          printf "base\n" > a.txt
          git add a.txt && git commit -qm base && git tag base
        }
        mkmeta m1
        printf "x\n" > zzz-fake-term-one.txt
        git add . && git commit -qm "add file"
        run 1 ${scan} diff base
        grep -qE '^COMMIT:[0-9a-f]{7}:path$' ../out
        grep -q "matches=1" ../out
        nofake
        mkmeta m2
        printf "x\n" > b.txt
        git add . && git commit -qm "note about ZZZ-fake-term-one"
        run 1 ${scan} diff base
        grep -qE '^COMMIT:[0-9a-f]{7}:message$' ../out
        nofake
        mkmeta m3
        printf "x\n" > b.txt
        git add . && git commit -q --author="YYY-fake-term-two <a@b.c>" -m "add b"
        run 1 ${scan} diff base
        grep -qE '^COMMIT:[0-9a-f]{7}:author$' ../out
        nofake
        run 1 ${scan} history
        grep -qE '^COMMIT:[0-9a-f]{7}:author$' ../out
        nofake
        mkmeta m4
        printf "x\n" > b.txt
        git add . && GIT_COMMITTER_EMAIL=dev@zzz-fake-term-one.test git commit -qm "add b"
        run 1 ${scan} diff base
        grep -qE '^COMMIT:[0-9a-f]{7}:committer$' ../out
        nofake
        # A path that holds a term is term text: the content match must not print it either.
        mkmeta m6
        printf "ZZZ-fake-term-one\n" > zzz-fake-term-one.txt
        printf "plain\nYYY-fake-term-two\n" > ok.txt
        git add . && git commit -qm "add both"
        run 1 ${scan} diff base
        nofake
        grep -qx "ok.txt:2" ../out
        grep -qE '^COMMIT:[0-9a-f]{7}:path$' ../out
        run 1 ${scan} history
        nofake
        grep -qE '^[0-9a-f]{7}:ok.txt$' ../out

        mkmeta m5
        printf "x\n" > b.txt
        git add . && git commit -qm "add b"
        run 0 ${scan} diff base
        grep -q "matches=0 secrets=0" ../out
        run 0 ${scan} history
        nofake

        # Fail closed
        run 3 ${scan} diff no-such-ref
        run 3 ${scanMissing} diff base
        run 3 ${scanBlank} diff base
        run 3 ${scanBadLeaks} diff base
        run 3 ${scan}
        touch $out
      '';

  # Only the profiles in pushProfiles (and Hermes chat, which leaves HERMES_PROFILE
  # unset) may get a git credential. Tests the real script built from the real option value.
  flake.checks.x86_64-linux.hermes-push-guard =
    let
      guard = import ../pkgs/hermes-push-guard.nix {
        inherit pkgs;
        profiles = hermes.pushProfiles;
        # A fake token in the store, so the credential path runs without secrets.
        table = "github.com fakeowner x-access-token ${pkgs.writeText "fake-token" "ghp_fake\n"}";
      };
    in
    pkgs.runCommand "hermes-push-guard" { } ''
      # want EXIT CMD...: HERMES_PROFILE is set by the caller via env
      ok() { env "$@" ${guard.allowed} || { echo "FAIL: $* denied, wanted allowed"; exit 1; }; }
      no() { if env "$@" ${guard.allowed}; then echo "FAIL: $* allowed, wanted denied"; exit 1; fi; }
      env -u HERMES_PROFILE ${guard.allowed}
      ok HERMES_PROFILE=
      for p in default coder; do ok HERMES_PROFILE=$p; done
      for p in integrator coder-light coder-heavy reviewer tester planner security unknown; do no HERMES_PROFILE=$p; done
      # Exact match only: case, suffix, space, glob and newline variants of an allowed name are denied.
      for p in DEFAULT default-evil 'default evil' '*' $'default\n' $'default\nx'; do no "HERMES_PROFILE=$p"; done

      # The credential helper path: token for an allowed profile, nothing for a denied one.
      got=$(env HERMES_PROFILE=default ${guard.token} github.com FakeOwner)
      [ "$got" = "x-access-token ghp_fake" ] || { echo "FAIL: got '$got'"; exit 1; }
      if got=$(env HERMES_PROFILE=coder-light ${guard.token} github.com fakeowner); then
        echo "FAIL: denied profile got a credential"; exit 1
      fi
      [ -z "$got" ] || { echo "FAIL: denied profile printed '$got'"; exit 1; }
      touch "$out"
    '';

  # AI credit is stripped, Azogue is added once for agent commits only, and
  # human trailers and human commits stay as written.
  flake.checks.x86_64-linux.ai-attribution-hook =
    let
      hook = import ../pkgs/ai-attribution-hook.nix { inherit pkgs; };
    in
    pkgs.runCommand "ai-attribution-hook" { nativeBuildInputs = [ pkgs.git ]; } ''
      export HOME=$TMPDIR GIT_AUTHOR_NAME=Diego GIT_AUTHOR_EMAIL=d@example.com
      git init -q repo && cd repo
      run() { printf '%b' "$2" > m; env $1 ${hook.script}/bin/ai-attribution-commit-msg m; }
      azogues() { grep -c 'Azogue bot' m || true; }
      fail() { echo "FAIL: $1"; cat m; exit 1; }

      run X=1 'fix: a\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\nClaude-Session: https://claude.ai/x\n\n🤖 Generated with [Claude Code](https://claude.com/claude-code)\n'
      grep -qiE 'claude|generated' m && fail "AI credit kept"
      [ "$(azogues)" = 1 ] || fail "stripped commit lacks Azogue"

      run CLAUDECODE=1 'fix: b\n\n${hook.trailer}\n'
      [ "$(azogues)" = 1 ] || fail "Azogue duplicated"

      run PI_CODING_AGENT=true 'fix: c\n\nCo-authored-by: Ana <ana@example.com>\nSigned-off-by: Diego <d@example.com>\n'
      grep -q 'Ana' m && grep -q 'Signed-off-by: Diego' m || fail "human trailer removed"
      [ "$(azogues)" = 1 ] || fail "agent shell commit lacks Azogue"

      run X=1 'fix: d\n\nSigned-off-by: Diego <d@example.com>\n'
      [ "$(azogues)" = 0 ] || fail "human commit got Azogue"

      GIT_AUTHOR_EMAIL=azogue@minerales.network run CLAUDECODE=1 'fix: e\n'
      [ "$(azogues)" = 0 ] || fail "Azogue as author got itself as co-author"
      touch "$out"
    '';

  # The hook and Hermes's Azogue identity apply in personal repos only, through
  # cobalto's real /etc/gitconfig. Work repos keep tool defaults.
  flake.checks.x86_64-linux.ai-attribution-scope =
    pkgs.runCommand "ai-attribution-scope"
      { nativeBuildInputs = [ pkgs.git ]; }
      ''
        export HOME=$TMPDIR CLAUDECODE=1
        export GIT_CONFIG_SYSTEM=${pkgs.writeText "cobalto-gitconfig" config.flake.nixosConfigurations.cobalto.config.environment.etc.gitconfig.text}
        printf '[user]\n\tname = Diego\n\temail = d@example.com\n' > $HOME/diego.gitconfig
        # commit DIR REMOTE GLOBAL: a commit carrying Claude's default trailer.
        commit() {
          git init -q "$1" && cd "$1"
          [ -z "$2" ] || git remote add origin "$2"
          GIT_CONFIG_GLOBAL=$3 git -c commit.gpgsign=false commit -q --allow-empty -m t \
            -m 'Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>'
          git log -1 --format='%an%n%B' > $TMPDIR/out; cd $TMPDIR
        }
        want() { grep -q "$1" out || { echo "FAIL $2: no '$1'"; cat out; exit 1; }; }
        not() { if grep -q "$1" out; then echo "FAIL $2: has '$1'"; cat out; exit 1; fi; }

        commit a https://github.com/diegobarrosaraya/x $HOME/diego.gitconfig
        want 'Azogue bot <azogue' personal; not Claude personal; want '^Diego$' personal
        commit b git@github.com:DiegoBarrosA/x.git $HOME/diego.gitconfig
        want 'Azogue bot <azogue' ssh-remote
        commit "$HOME/Projects/Personal/c" "" $HOME/diego.gitconfig
        want 'Azogue bot <azogue' personal-dir
        commit d https://github.com/acme/x $HOME/diego.gitconfig
        want Claude work; not Azogue work
        commit e https://github.com/diegobarrosaraya/x /dev/null
        want '^Azogue bot$' hermes-personal; not 'Co-Authored-By: Azogue' hermes-personal
        commit f https://github.com/acme/x /dev/null
        want '^Hermes$' hermes-work

        # lock-bump-guard: a bump with another file staged is refused; the
        # same bump committed by path goes through and leaves the file staged.
        git init -q g && cd g && git remote add origin https://github.com/diegobarrosaraya/x
        export GIT_CONFIG_GLOBAL=$HOME/diego.gitconfig
        c() { git -c commit.gpgsign=false commit -q "$@"; }
        echo 1 > flake.lock && echo 1 > other.nix && git add . && c -m init
        echo 2 > flake.lock && echo 2 > other.nix && git add .
        if c -m "chore: bump x" 2>/dev/null; then echo "FAIL guard: swept commit allowed"; exit 1; fi
        c -m "chore: bump x" -- flake.lock || { echo "FAIL guard: path commit refused"; exit 1; }
        [ "$(git diff --cached --name-only)" = other.nix ] || { echo "FAIL guard: other.nix not left staged"; exit 1; }
        c -m "feat: other" || { echo "FAIL guard: normal commit refused"; exit 1; }

        # public-push-guard: a pushed term is refused, the LLM provider name is not, a new branch
        # is scanned, a delete is not. The term is read from the private list, never written here.
        term=$(head -1 ${pkgs.writeText "public-deny-terms" (lib.concatLines inputs.private-config.publicDenyTerms)})
        [ -n "$term" ] || { echo "FAIL push-guard: empty term list"; exit 1; }
        git init -q --bare ../target.git && git remote add target ../target.git
        git push -q target HEAD:main || { echo "FAIL push-guard: clean push refused"; exit 1; }
        echo "nvidia/nemotron-3-ultra" > ok.txt && git add ok.txt && c -m ok
        git push -q target HEAD:main || { echo "FAIL push-guard: provider name refused"; exit 1; }
        echo "see $term here" > bad.txt && git add bad.txt && c -m bad
        if git push -q target HEAD:main 2>/dev/null; then echo "FAIL push-guard: term pushed"; exit 1; fi
        if git push -q target HEAD:newbranch 2>/dev/null; then echo "FAIL push-guard: new branch with term pushed"; exit 1; fi
        git push -q --no-verify target HEAD:old && git push -q target :old || { echo "FAIL push-guard: delete refused"; exit 1; }
        touch "$out"
      '';

  # diego's commit identity, through rubi's real git config: personal and work repos get their own, and any
  # other repo is refused, never the personal email or the system-wide Hermes identity.
  flake.checks.x86_64-linux.git-identity =
    let
      rubi = config.flake.nixosConfigurations.rubi.config;
    in
    pkgs.runCommand "git-identity" { nativeBuildInputs = [ pkgs.git ]; } ''
      export HOME=$TMPDIR
      export GIT_CONFIG_SYSTEM=${pkgs.writeText "rubi-gitconfig" rubi.environment.etc.gitconfig.text}
      export GIT_CONFIG_GLOBAL=${pkgs.writeText "diego-gitconfig" rubi.home-manager.users.diego.xdg.configFile."git/config".text}
      # who DIR REMOTE: the author of an empty commit, or "refused".
      who() {
        git init -q "$1" && cd "$1"
        [ -z "$2" ] || git remote add origin "$2"
        git -c commit.gpgsign=false commit -q --allow-empty -m t 2>/dev/null \
          && git log -1 --format='%an <%ae>' || echo refused
        cd $TMPDIR
      }
      is() { [ "$1" = "$2" ] || { echo "FAIL $3: got '$1', want '$2'"; exit 1; }; }
      me='DiegoBarrosA <git@diegobarrosaraya.com>'
      is "$(who $HOME/Projects/Personal/a "")" "$me" personal-dir
      is "$(who b git@github.com:diegobarrosaraya/x.git)" "$me" personal-remote
      # Work identities come from private-config, so this file names none: any Bitbucket remote is work there.
      work=$(who d git@bitbucket.org:work-org/x.git)
      [ "$work" != "$me" ] && [ "$work" != refused ] || { echo "FAIL work-remote: got '$work'"; exit 1; }
      is "$(who $HOME/Projects/Personal/e git@bitbucket.org:work-org/x.git)" "$work" work-wins
      is "$(who f "")" refused no-match
      is "$(who g https://github.com/acme/x)" refused other-remote
      touch "$out"
    '';

  # Hermes on rubi must never reach a free or pooled model. Config side of the
  # rule; the runtime side is the smoke test in the design doc.
  flake.checks.x86_64-linux.hermes-rubi-paid-only =
    let
      rubi = config.flake.nixosConfigurations.rubi.config;
      h = rubi.services.hermes-agent;
      envText = rubi.sops.templates."hermes.env".content + rubi.sops.templates."hermes-briefer.env".content;
      hermesPkg = h.package;
      pinned = t: (h.settings.auxiliary.${t} or { }).provider or null;
      briefer = h.profiles.briefer.settings;
    in
    # Any variable name that is not the Anthropic credential fails.
    assert
      lib.all (l: l == "" || lib.hasPrefix "ANTHROPIC_" l) (map (l: lib.head (lib.splitString "=" l)) (lib.splitString "\n" envText))
      || throw "hermes.env on rubi holds a key other than ANTHROPIC_*";
    assert h.settings.model.provider == "anthropic" || throw "rubi: main provider is not anthropic";
    assert h.settings.fallback_providers == [ ] || throw "rubi: fallback_providers is not empty";
    assert briefer.model.provider == "anthropic" && briefer.fallback_providers == [ ] || throw "rubi: briefer not paid-only";
    assert h.backend.mode == "none" || throw "rubi: dashboard backend is on";
    assert
      !(lib.any (n: lib.hasInfix "nvidia" n || lib.hasInfix "litellm" n || lib.hasInfix "nous" n) (
        builtins.attrNames (lib.filterAttrs (_: s: s.group == "hermes") rubi.sops.secrets)
      ))
      || throw "a secret readable by group hermes on rubi is for NVIDIA, LiteLLM or Nous";
    pkgs.runCommand "hermes-rubi-paid-only"
      {
        pinned = builtins.toJSON (lib.genAttrs (builtins.attrNames h.settings.auxiliary) pinned);
        passAsFile = [ "pinned" ];
      }
      ''
        # Every auxiliary task the pinned Hermes knows must be pinned to anthropic here.
        # bin/hermes is a bash wrapper; the python entry point is the path it execs.
        inner=$(grep '^exec' ${hermesPkg}/bin/hermes | grep -o '/nix/store/[^ "]*' | head -1)
        py=$(head -1 $inner | sed 's/^#!//')
        site=$(echo $(dirname $inner)/../lib/python3*/site-packages)
        $py - <<PY
        import sys, json
        sys.path.append("$site")
        from hermes_cli.config_defaults import DEFAULT_CONFIG as C
        keys = [k for k, v in C["auxiliary"].items() if isinstance(v, dict)]
        pinned = json.load(open("$pinnedPath"))
        bad = [k for k in keys if pinned.get(k) != "anthropic"]
        if bad:
            sys.exit("auxiliary tasks not pinned to anthropic: " + ", ".join(bad))
        PY
        touch $out
      '';

  # reel-transcribe runs on whatever URL a chat message carries, so the allowlist, the silent-audio
  # result, the caption cleaner and the temp-dir cleanup are pinned here. No network in the sandbox:
  # the download paths are covered by the live test (docs/superpowers/plans/2026-12-10-reel-to-hermes.md).
  flake.checks.x86_64-linux.reel-transcribe =
    let
      # Fake yt-dlp variants. Each logs its arguments to $ARGS_LOG and finds the -o output template, then:
      # "nofile" exits 0 and writes nothing (what yt-dlp does when --match-filter skips a video),
      # "fail" exits 1, "vtt" writes an original-language caption file, "wav" writes 3 s of silence.
      stub = body: pkgs.writeShellScriptBin "yt-dlp" ''
        printf '%s\n' "$@" >> "$ARGS_LOG"
        while [ $# -gt 0 ]; do [ "$1" = -o ] && out=$2; shift; done
        ${body}
      '';
      withStub = body: "${import ../pkgs/reel-transcribe.nix { inherit pkgs; ytDlp = stub body; }}/bin/reel-transcribe";
      rtNoFile = withStub "exit 0";
      rtFail = withStub "exit 1";
      rtVtt = withStub ''printf 'WEBVTT\n\n00:00:00.000 --> 00:00:01.000\nhello from stub\n' > "$out.en-orig.vtt"'';
      rtWav = withStub ''${pkgs.ffmpeg-headless}/bin/ffmpeg -loglevel error -f lavfi -i anullsrc=r=16000:cl=mono -t 3 "$(dirname "$out")/a.wav"'';
    in
    pkgs.runCommand "reel-transcribe"
      { nativeBuildInputs = [ pkgs.ffmpeg-headless ]; }
      ''
        export HOME=$PWD TMPDIR=$PWD/tmp
        mkdir -p $TMPDIR
        rt=${import ../pkgs/reel-transcribe.nix { inherit pkgs; }}/bin/reel-transcribe

        # run WANT ARGS...: stdout lands in out, stderr in err
        run() {
          want=$1; shift
          set +e; "$@" > out 2> err; rc=$?; set -e
          [ "$rc" = "$want" ] || { echo "FAIL: $* gave $rc, wanted $want"; cat err; exit 1; }
        }

        for u in file:///etc/passwd http://169.254.169.254/ https://example.com/reel/abc \
                 https://instagram.com.evil.com/reel/abc/ https://www.youtube.com.evil.com/shorts/abc \
                 https://www.youtube.com/playlist?list=abc --exec=id "" ; do
          run 2 $rt "$u"
          [ ! -s out ] || { echo "FAIL: refused URL printed on stdout: $u"; exit 1; }
        done
        run 2 $rt
        run 2 $rt a b

        # Local files are refused unless the test switch is on.
        ffmpeg -loglevel error -f lavfi -i anullsrc=r=16000:cl=mono -t 3 silence.wav
        run 2 $rt "$PWD/silence.wav"

        # Silence: exit 0, empty stdout, a "no speech" line on stderr.
        REEL_ALLOW_FILE=1 run 0 $rt "$PWD/silence.wav"
        [ -z "$(tr -d '[:space:]' < out)" ] || { echo "FAIL: silence gave text:"; cat out; exit 1; }
        grep -q "no speech" err || { echo "FAIL: no 'no speech' line"; cat err; exit 1; }

        # Auto-captions repeat a line while it scrolls and carry inline timing tags.
        printf 'WEBVTT\nKind: captions\nLanguage: en\n\n00:00:00.000 --> 00:00:02.000 align:start position:0%%\nhello<00:00:00.500><c> world</c>\n\n00:00:02.000 --> 00:00:03.000\nhello world\nthis is a test\n' > c.vtt
        run 0 $rt --vtt-to-text c.vtt
        [ "$(cat out)" = 'hello world this is a test' ] || { echo "FAIL: caption text:"; cat out; exit 1; }

        # The download paths, with a fake yt-dlp. Each of these was a live bug or a live failure mode.
        export ARGS_LOG=$PWD/args.log
        ig=https://www.instagram.com/reel/abc/
        yt=https://www.youtube.com/shorts/abc
        # yt-dlp exits 0 when its filter skips the video: no audio file must mean exit 3, not an empty note.
        run 3 ${rtNoFile} $ig
        grep -q "no audio downloaded" err || { echo "FAIL: skipped video not reported"; cat err; exit 1; }
        run 3 ${rtFail} $ig
        grep -q "download failed" err || { echo "FAIL: failed download not reported"; cat err; exit 1; }
        # YouTube captions win: one paragraph, no Whisper.
        run 0 ${rtVtt} $yt
        [ "$(cat out)" = "hello from stub" ] || { echo "FAIL: caption path:"; cat out; exit 1; }
        # Download, convert, silence check, in that order.
        run 0 ${rtWav} $ig
        grep -q "no speech" err || { echo "FAIL: silent download not reported"; cat err; exit 1; }
        # Arguments that fixed live failures: a missing duration must pass the filter (Instagram sends none),
        # the cap is 300 s, and only the original-language captions are asked for (translations gave HTTP 429).
        grep -Fxq 'duration<=?300 & !is_live' args.log || { echo "FAIL: match-filter"; cat args.log; exit 1; }
        grep -Fxq '.*-orig,en' args.log || { echo "FAIL: sub-langs"; cat args.log; exit 1; }

        # A dead connection must fail fast: yt-dlp's default is 10 retries with no socket timeout (120 s lost on cobalto).
        grep -Fxq -- '--socket-timeout' args.log || { echo "FAIL: no socket timeout"; cat args.log; exit 1; }

        # The proxy is for Instagram only: its CDN node is unreachable from cobalto's ISP, the others are fine.
        export REEL_PROXY=socks5h://127.0.0.1:1
        ARGS_LOG=$PWD/args-ig.log run 3 ${rtNoFile} $ig
        grep -Fxq -- '--proxy' args-ig.log && grep -Fxq 'socks5h://127.0.0.1:1' args-ig.log \
          || { echo "FAIL: Instagram did not get the proxy"; cat args-ig.log; exit 1; }
        ARGS_LOG=$PWD/args-yt.log run 0 ${rtVtt} $yt
        if grep -Fq 'socks5h' args-yt.log; then echo "FAIL: YouTube got the proxy"; cat args-yt.log; exit 1; fi
        unset REEL_PROXY

        # Every run above must have removed its temp dir.
        [ -z "$(find $TMPDIR -maxdepth 1 -name 'reel-transcribe.*')" ] || { echo "FAIL: temp dir left behind"; exit 1; }
        touch $out
      '';

  # The reel-to-note skill is only useful if its directory is registered and the tool it calls is on
  # Hermes's PATH. A rename of either side would otherwise fail silently, in chat.
  flake.checks.x86_64-linux.hermes-reel-skill =
    let
      dirs = hermes.settings.skills.external_dirs or [ ];
      hasSkill = lib.any (d: builtins.pathExists "${d}/reel-to-note/SKILL.md") dirs;
      hasTool = lib.any (p: lib.hasInfix "reel-transcribe" (p.name or "")) hermes.extraPackages;
    in
    assert hasSkill || throw "hermes: no skills.external_dirs entry holds reel-to-note/SKILL.md";
    assert hasTool || throw "hermes: reel-transcribe is not in extraPackages";
    pkgs.runCommand "hermes-reel-skill" { } "touch $out";

  # The phone routes pick actions by filter, the script handles them by name: a name in one list
  # and not the other is silently ignored on the phone. Quick actions must write and confirm
  # without an LLM, agent actions must return a prompt, and bad input must be refused.
  flake.checks.x86_64-linux.hermes-phone =
    let
      routes = hermes.settings.platforms.webhook.extra.routes;
      actionsOf = r: (lib.head routes.${r}.filters)."in";
    in
    pkgs.runCommand "hermes-phone"
      {
        script = hermes.hermesHomeFiles."scripts/phone.py";
        quick = lib.concatStringsSep " " (actionsOf "phone-quick");
        agent = lib.concatStringsSep " " (actionsOf "phone");
      }
      ''
        export HERMES_PHONE_DIR=$TMPDIR/vault
        run() { echo "$1" | ${pkgs.python3}/bin/python3 -I $script; }
        body='"url": "https://example.com/a", "text": "line one\n---\nline two", "title": "A [b]"'
        for a in $quick; do
          run "{\"action\": \"$a\", $body}" | grep -q '"confirmation"' || { echo "FAIL: $a gave no confirmation"; exit 1; }
        done
        for a in $agent; do
          run "{\"action\": \"$a\", $body}" | grep -q '"prompt"' || { echo "FAIL: $a gave no prompt"; exit 1; }
        done
        grep -q '^- \[ \] \[A (b)\](<https://example.com/a>) ' $HERMES_PHONE_DIR/"Reading List.md" || { echo "FAIL: reading list line"; exit 1; }
        grep -q '^  ---$' $HERMES_PHONE_DIR/Inbox/"Voice Memos.md" || { echo "FAIL: memo continuation not indented"; exit 1; }
        # memo and memo-smart both save the memo.
        [ "$(grep -c '^- ' $HERMES_PHONE_DIR/Inbox/"Voice Memos.md")" = 2 ] || { echo "FAIL: memo count"; exit 1; }
        for bad in '{"action": "rm"}' '[]' 'nope' '{"action": "reel", "url": "file:///etc/passwd"}' \
                   '{"action": "reel", "url": "https://a b"}' '{"action": "memo", "text": "  "}'; do
          if run "$bad" >/dev/null 2>&1; then echo "FAIL: accepted $bad"; exit 1; fi
        done
        touch $out
      '';

  # The Orca merge changes only settings.agentCmdOverrides and agentDefaultEnv.
  flake.checks.x86_64-linux.orca-config-merge =
    let
      merge = import ./home/features/ai/_orca-merge.nix {
        inherit pkgs lib;
        agents.claude = { command = "claude-x"; env.A = "1"; };
      };
    in
    # Orca 1.4.312 keeps settings as one JSON row in profile-state.db (see _orca-merge.nix).
    pkgs.runCommand "orca-config-merge" { nativeBuildInputs = [ pkgs.jq pkgs.sqlite ]; } ''
      db=$TMPDIR/profile-state.db
      mk() {
        rm -f $db $db.hm-backup
        sqlite3 $db "CREATE TABLE profile_state_meta (key TEXT PRIMARY KEY, value TEXT);
          CREATE TABLE profile_state_documents (domain TEXT PRIMARY KEY, payload TEXT, revision INTEGER,
            updated_at INTEGER, content_hash TEXT);
          INSERT INTO profile_state_meta VALUES ('revision', '7');"
        [ -z "$1" ] || sqlite3 $db "INSERT INTO profile_state_documents VALUES ('settings', '$1', 7, 0, 'x');"
      }
      payload() { sqlite3 $db "SELECT payload FROM profile_state_documents WHERE domain = 'settings'"; }
      rev() { sqlite3 $db "SELECT value FROM profile_state_meta WHERE key = 'revision'"; }

      # Merges into the existing keys and keeps the rest.
      mk '{"repos":[1],"agentCmdOverrides":{"codex":"c"},"agentDefaultEnv":{"claude":{"B":"2"}}}'
      ${merge} $db
      payload | jq -e '.repos == [1] and .agentCmdOverrides == {codex:"c", claude:"claude-x"}
        and .agentDefaultEnv.claude == {B:"2", A:"1"}'
      # Bumps the revision, stamps the row with it, and hashes the payload.
      [ "$(rev)" = 8 ]
      [ "$(sqlite3 $db "SELECT revision FROM profile_state_documents WHERE domain = 'settings'")" = 8 ]
      [ "$(sqlite3 $db "SELECT content_hash FROM profile_state_documents")" = "$(payload | tr -d '\n' | sha256sum | cut -d' ' -f1)" ]
      [ -f $db.hm-backup ]
      # A second run changes nothing.
      ${merge} $db; [ "$(rev)" = 8 ]
      # An empty settings object gets the keys.
      mk '{}'; ${merge} $db; payload | jq -e '.agentCmdOverrides.claude == "claude-x"'
      # No settings row: skipped, nothing written.
      mk ""; ${merge} $db 2>/dev/null; [ "$(rev)" = 7 ] && [ ! -e $db.hm-backup ]
      # A missing file is skipped, not created.
      ${merge} $TMPDIR/none 2>/dev/null; [ ! -e $TMPDIR/none ]
      touch $out
    '';
}
