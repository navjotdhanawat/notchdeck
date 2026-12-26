#!/bin/zsh
# Builds the app, wraps it in a bundle and signs it.
#   scripts/build.sh              release build in build/NotchDeck.app
#   scripts/build.sh --debug      debug build in build/debug/NotchDeck.app, with the Hello card and the Pilot mock
#   scripts/build.sh --open       also start it (replaces a running copy of this build)
#   scripts/build.sh --install    release build, copied to /Applications
#   scripts/build.sh --public     release build for other people: signed ad hoc, so it does not carry
#                                 the name on your development certificate
#   VERSION=1.2.0 scripts/build.sh …   sets the version
set -euo pipefail
root=${0:A:h:h}
config=release; open=0; install=0; public=0
for flag in "$@"; do
  case "$flag" in
    --debug) config=debug ;;
    --open) open=1 ;;
    --install) install=1 ;;
    --public) public=1 ;;
    *) echo "unknown option $flag"; exit 2 ;;
  esac
done
[[ $install == 1 && $config == debug ]] && { echo "Only a release build is installed."; exit 2; }

folder="$root/build"; [[ $config == debug ]] && folder="$root/build/debug"
app="$folder/NotchDeck.app"
log=$(mktemp); trap 'rm -f "$log"' EXIT
# The one dependency is public, so nothing needs the logins in the keychain.
swift build --disable-keychain -c $config --package-path "$root/App" >"$log" 2>&1 || { grep -E "error:|error " "$log" | sort -u | head -30; exit 1; }
grep -E "warning:" "$log" | sort -u || true
bin="$(swift build --disable-keychain -c $config --package-path "$root/App" --show-bin-path)/NotchDeck"

if [[ ! -f "$root/Resources/Assets.car" || -n $(find "$root/Icon" -newer "$root/Resources/Assets.car" -type f) ]]; then
  "$root/tools/make_icon.sh"
fi
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Helpers"
cp "$bin" "$app/Contents/MacOS/NotchDeck"
cp "${bin:h}/notchdeck-hook" "$app/Contents/Helpers/"
cp "$root/App/Info.plist" "$app/Contents/Info.plist"
# The first NotchDeck reached build 60 and used the same feed. A lower number would "update" to it.
plutil -replace CFBundleVersion -string $((100 + $(git -C "$root" rev-list --count HEAD))) "$app/Contents/Info.plist"
[[ -n "${VERSION:-}" ]] && plutil -replace CFBundleShortVersionString -string "$VERSION" "$app/Contents/Info.plist"
ditto "${bin:h}/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
# Only sandboxed apps need these.
rm -rf "$app/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices" "$app/Contents/Frameworks/Sparkle.framework/XPCServices"
install_name_tool -add_rpath @executable_path/../Frameworks "$app/Contents/MacOS/NotchDeck" 2>/dev/null
cp "$root/Resources/Assets.car" "$root/Resources/AppIcon.icns" "$app/Contents/Resources/"

# A stable certificate keeps macOS permissions between builds. Ad hoc asks again each time.
identity=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o '"Apple Development: [^"]*"' | tr -d '"' || true)
[[ $public == 1 ]] && identity=""
sign() { codesign --force --options runtime --sign "${identity:--}" "$@" 2>&1 | grep -v "replacing existing" || true; }
# Inside first: each signature covers the ones within.
framework="$app/Contents/Frameworks/Sparkle.framework/Versions/B"
sign "$framework/Autoupdate"; sign "$framework/Updater.app"; sign "$framework"
sign "$app/Contents/Helpers/notchdeck-hook"
entitlements=$(mktemp); cp "$root/App/NotchDeck.entitlements" "$entitlements"
# Without a team, macOS would refuse to load the framework next to the app.
[[ -z "$identity" ]] && plutil -insert "com\.apple\.security\.cs\.disable-library-validation" -bool true "$entitlements"
sign --entitlements "$entitlements" "$app"
rm -f "$entitlements"
codesign --verify --deep --strict "$app"
[[ -z "$identity" ]] && echo "Signed ad hoc: macOS will ask for permissions again after every build."

if [[ $install == 1 ]]; then
  target="/Applications/NotchDeck.app"
  if [[ -d "$target" ]]; then
    found=$(defaults read "$target/Contents/Info" CFBundleIdentifier 2>/dev/null || true)
    [[ "$found" == com.navjotdhanawat.NotchDeck ]] || { echo "$target is another app. Not touched."; exit 1; }
    pkill -f "^$target/Contents/MacOS/NotchDeck" 2>/dev/null || true
    rm -rf "$target"
  fi
  ditto "$app" "$target"; app="$target"
fi
echo "$app"
if [[ $open == 1 ]]; then
  pkill -f "^$app/Contents/MacOS/NotchDeck" 2>/dev/null || true
  for _ in {1..20}; do pgrep -f "^$app/Contents/MacOS/NotchDeck" >/dev/null || break; sleep 0.1; done
  open "$app"
fi
