# Build, install and launch an Xcode project on the iPhone. Run from the project folder.
# Usage: deploy-iphone [scheme]   (scheme defaults to the project's name)
# Env:   DEVICE=<udid>  SKIP_UNLOCK=1 (skip the keychain unlock)
# No prompt over SSH once ~/.config/deploy-iphone/keychain-password holds the login password.
DEVICE="${DEVICE:-00008150-00196D301144401C}" # grafito
DERIVED="${TMPDIR:-/tmp}/deploy-build"

shopt -s nullglob
ws=(*.xcworkspace) proj=(*.xcodeproj)
# shortcut: takes the first workspace/project in cwd, upgrade if a folder holds several
if ((${#ws[@]})); then PROJ=(-workspace "${ws[0]}")
elif ((${#proj[@]})); then PROJ=(-project "${proj[0]}")
elif [[ -f project.yml ]]; then xcodegen generate; proj=(*.xcodeproj); PROJ=(-project "${proj[0]}")
else echo "No .xcodeproj, .xcworkspace or project.yml in $PWD" >&2; exit 1; fi
name="${PROJ[1]##*/}"
SCHEME="${1:-${name%.xc*}}"

# SSH sessions start with the login keychain locked, which makes CodeSign fail.
# show-keychain-info exits non-zero (36) while it is locked.
# The login keychain, not a separate signing one: -allowProvisioningUpdates needs
# Xcode's Apple ID token, which lives there.
KC=~/Library/Keychains/login.keychain-db
PASSFILE=~/.config/deploy-iphone/keychain-password # mode 600, written by hand
if [[ -z "${SKIP_UNLOCK:-}" ]] && ! security show-keychain-info "$KC" 2>/dev/null; then
  if [[ -r $PASSFILE ]]; then
    # -p shows the password to `ps` for a moment; only diego logs in to this Mac.
    security unlock-keychain -p "$(<"$PASSFILE")" "$KC"
  else
    security unlock-keychain "$KC"
  fi
fi

xcodebuild "${PROJ[@]}" -scheme "$SCHEME" -destination "id=$DEVICE" \
  -allowProvisioningUpdates -derivedDataPath "$DERIVED" build | xcbeautify

apps=("$DERIVED"/Build/Products/Debug-iphoneos/*.app)
APP="${apps[0]}"
BUNDLE=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")

xcrun devicectl device install app --device "$DEVICE" "$APP"
# Fails while the phone is locked; the install above still stands.
xcrun devicectl device process launch --device "$DEVICE" --terminate-existing "$BUNDLE"
