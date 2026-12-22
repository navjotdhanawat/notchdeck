#!/bin/zsh
# Prepares a release: scripts/release.sh 1.0.0
#
# Makes dist/NotchDeck.dmg and enters it in appcast.xml and the Homebrew cask. Publishes nothing:
# the last lines say how. Signing uses the Sparkle key in the login keychain, or the file named in
# SPARKLE_KEY_FILE.
set -euo pipefail
root=${0:A:h:h}
version=${1:?Which version? For example: scripts/release.sh 1.0.0}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "A version looks like 1.0.0."; exit 2; }
grep -q "shortVersionString=\"$version\"" "$root/appcast.xml" && { echo "$version is in appcast.xml already."; exit 1; }

app=$(VERSION=$version "$root/scripts/build.sh" --public | tail -1)
results=$("$app/Contents/MacOS/NotchDeck" --selftest) || { grep "^FAIL" <<< "$results"; echo "The self-test failed."; exit 1; }
build=$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")
minimum=$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")

mkdir -p "$root/dist"; dmg="$root/dist/NotchDeck.dmg"; rm -f "$dmg"
folder=$(mktemp -d); trap 'rm -rf "$folder"' EXIT
ditto "$app" "$folder/NotchDeck.app"; ln -s /Applications "$folder/Applications"
hdiutil create -quiet -volname NotchDeck -srcfolder "$folder" -format UDZO "$dmg"

signature=$("$root/App/.build/artifacts/sparkle/Sparkle/bin/sign_update" ${SPARKLE_KEY_FILE:+--ed-key-file} ${SPARKLE_KEY_FILE:-} "$dmg")
sum=$(shasum -a 256 "$dmg" | cut -d' ' -f1)
VERSION=$version BUILD=$build MINIMUM=$minimum SIGNATURE=$signature SUM=$sum ROOT=$root python3 - <<'P'
import os, re
from email.utils import formatdate
e = os.environ
item = f'''        <item>
            <title>Version {e["VERSION"]}</title>
            <pubDate>{formatdate()}</pubDate>
            <sparkle:minimumSystemVersion>{e["MINIMUM"]}</sparkle:minimumSystemVersion>
            <enclosure
                url="https://github.com/navjotdhanawat/notchdeck/releases/download/v{e["VERSION"]}/NotchDeck.dmg"
                sparkle:version="{e["BUILD"]}"
                sparkle:shortVersionString="{e["VERSION"]}"
                {e["SIGNATURE"].strip()}
                type="application/octet-stream" />
        </item>
'''
path = e["ROOT"] + "/appcast.xml"; text = open(path).read()
open(path, "w").write(text.replace("        <item>\n", item + "        <item>\n", 1))
path = e["ROOT"] + "/Casks/notchdeck.rb"; text = open(path).read()
text = re.sub(r'version ".*?"', f'version "{e["VERSION"]}"', text, count=1)
text = re.sub(r'sha256 ".*?"', f'sha256 "{e["SUM"]}"', text, count=1)
text = re.sub(r'depends_on macos: .*', 'depends_on macos: :tahoe', text, count=1)
open(path, "w").write(text)
P
xmllint --noout "$root/appcast.xml"
cat <<T
dist/NotchDeck.dmg is version $version, build $build. To publish it, in this order:
  git switch -c release-$version && git commit -am "Release $version" && git push -u origin HEAD
  gh release create v$version dist/NotchDeck.dmg --target release-$version --title "NotchDeck $version" --notes-file <notes>
  gh pr create --fill, then merge it      # installed copies see the update after this
T
