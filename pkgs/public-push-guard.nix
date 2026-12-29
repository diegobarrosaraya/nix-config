# pre-push hook for Diego's own repos: refuses a push whose new commits add a term from the
# private-config list (customer and employer names) or a secret gitleaks finds.
# Reuses hermes-security-scan, which prints only FILE:LINE, never the term.
# Lives outside parts/ because import-tree would load every .nix there as a module.
{ pkgs, terms }:
let
  scan = import ./hermes-security-scan.nix { inherit pkgs terms; };
in
pkgs.writeShellApplication {
  name = "public-push-guard";
  runtimeInputs = [ pkgs.git pkgs.coreutils pkgs.gnused pkgs.gh scan ];
  text = ''
    # git runs a pre-push hook as: <remote name> <url>, with one stdin line per ref:
    # <local ref> <local sha> <remote ref> <remote sha>
    remote=''${1:-origin}
    url=''${2:-}
    # Private GitHub repos (nix-private-config and the like) hold these terms on purpose.
    # Only a confirmed private repo skips the scan: if gh cannot answer, scan.
    slug=$(printf '%s' "$url" | sed -nE 's#^(git@github\.com:|ssh://git@github\.com/|https://github\.com/)([^/]+/[^/]+)$#\2#p')
    slug=''${slug%.git}
    if [ -n "$slug" ] && [ "$(gh api "repos/$slug" --jq .private 2>/dev/null)" = true ]; then
      exit 0
    fi
    zero=0000000000000000000000000000000000000000
    tmp=$(mktemp -d)
    trap 'git worktree remove --force "$tmp/wt" >/dev/null 2>&1 || true; rm -rf "$tmp"' EXIT
    rc=0
    while read -r _ lsha _ rsha; do
      # A branch delete pushes no content.
      [ "$lsha" = "$zero" ] && continue
      if [ "$rsha" != "$zero" ] && git cat-file -e "$rsha^{commit}" 2>/dev/null; then
        base=$rsha
      else
        # New branch, or a remote tip this clone has not fetched: scan from the fork point.
        base=$(git merge-base "$lsha" "refs/remotes/$remote/HEAD" 2>/dev/null) || base=
      fi
      # The scanner scans HEAD, so give it a checkout-free worktree at the pushed commit.
      git worktree remove --force "$tmp/wt" >/dev/null 2>&1 || true
      git worktree add -q --no-checkout --detach "$tmp/wt" "$lsha"
      if [ -n "$base" ]; then
        (cd "$tmp/wt" && hermes-security-scan diff "$base") || rc=1
      else
        (cd "$tmp/wt" && hermes-security-scan history) || rc=1
      fi
    done
    if [ "$rc" -ne 0 ]; then
      echo "public-push-guard: push refused (see FILE:LINE above). Bypass on purpose with git push --no-verify." >&2
      exit 1
    fi
  '';
}
