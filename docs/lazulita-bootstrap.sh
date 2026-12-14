#!/bin/zsh
# One-off: prepares lazulita for its first nix-darwin switch and removes the
# music, game and extra apps Diego chose on 2026-12-13. Run on lazulita as diego:
#   zsh ~/lazulita-bootstrap.sh /nix/store/<hash>-darwin-system-<ver>
# The store path comes from building .#darwinConfigurations.lazulita on rubi.
set -eu
setopt null_glob # empty plug-in folders must not abort the script
system=${1:?usage: lazulita-bootstrap.sh /nix/store/...-darwin-system-...}
[[ -x $system/activate ]] || { echo "not a darwin system: $system" >&2; exit 1; }
export PATH=/opt/homebrew/bin:/nix/var/nix/profiles/default/bin:$PATH
sudo -v

echo "== music production, games and extra apps"
sudo rm -rf \
  "/Applications/Logic Pro Creator Studio.app" /Applications/Mixbus6.app \
  /Applications/REAPER.app /Applications/Renoise.app /Applications/Vital.app \
  /Applications/Jadeo.app "/Applications/KORG KONTROL EDITOR" /Applications/Synthtribe.app \
  /Applications/zoom.us.app /Applications/IINA.app \
  /Applications/Antigravity.app "/Applications/Antigravity IDE.app" \
  "$HOME/Applications/Stardew Valley.app"

echo "== audio plug-ins (HAL drivers stay) and vendor support files"
sudo rm -rf /Library/Audio/Plug-Ins/{CLAP,Components,VST,VST3,MAS}/* \
  "/Library/Application Support/"{Avid,iZotope,"Native Instruments"} \
  "/Users/Shared/Native Instruments"
for pkg in $(pkgutil --pkgs | grep -iE 'izotope|native-instruments|avid|u-he|tal-|vital|mixbus|harrison|reaper|renoise|korg|behringer|logic'); do
  sudo pkgutil --forget "$pkg" >/dev/null
done

echo "== app data for removed apps (~/Music/Music and Music Sync stay)"
rm -rf "$HOME/Music/"{Vital,"Logic Pro Library.bundle","Audio Music Apps"} \
  "$HOME/Library/Application Support/"{Steam,Firefox,zoom.us,BraveSoftware,Antigravity,REAPER,Renoise,Vital} \
  "$HOME/.config/StardewValley" "$HOME/.antigravity-ide" \
  "$HOME/Library/Caches/"{antigravity-updater,me.proton.pass.electron.ShipIt,PAB,Firefox}

echo "== hand Homebrew the apps that were installed by hand"
# Adopt keeps the app in place; if versions differ, drop it and let the switch reinstall it.
# Settings live in ~/Library, so a reinstall keeps them.
typeset -A apps=(alfred "Alfred 5" bitwarden Bitwarden claude Claude ghostty Ghostty localsend LocalSend proton-drive "Proton Drive")
for cask app in ${(kv)apps}; do
  brew list --cask $cask >/dev/null 2>&1 && continue
  brew install --cask --adopt $cask || sudo rm -rf "/Applications/$app.app"
done

echo "== files nix-darwin and home-manager take over"
for f in /etc/zshrc /etc/bashrc /etc/nix/nix.conf; do
  [[ -L $f ]] || sudo mv $f $f.before-nix-darwin
done
# home-manager's ssh config points at ~/.ssh/keys/.
if [[ -f $HOME/.ssh/id_ed25519 && ! -e $HOME/.ssh/keys/id_ed25519 ]]; then
  mkdir -p $HOME/.ssh/keys
  mv $HOME/.ssh/id_ed25519{,.pub} $HOME/.ssh/keys/
fi

echo "== switch (homebrew drops the casks and formulae nix now covers)"
sudo nix-env -p /nix/var/nix/profiles/system --set "$system"
sudo "$system/activate"

echo "== reclaim space"
brew cleanup --prune=all -s
sudo nix-collect-garbage -d
df -h /System/Volumes/Data
echo "Next: open a new terminal, then: xcodes install --latest --experimental-unxip && xcodes runtimes install 'iOS <ver>'"
