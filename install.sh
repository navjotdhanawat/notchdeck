#!/bin/bash
# Installs the latest NotchDeck: curl -fsSL https://notchdeck.app/install.sh | bash
set -euo pipefail

main() {
  local url="https://github.com/navjotdhanawat/notchdeck/releases/latest/download/NotchDeck.dmg"
  local target="/Applications/NotchDeck.app" folder needs has
  [[ "$(uname)" == Darwin ]] || { echo "NotchDeck needs a Mac."; exit 1; }
  folder=$(mktemp -d)
  trap 'hdiutil detach -quiet "'"$folder"'/volume" 2>/dev/null || true; rm -rf "'"$folder"'"' EXIT

  echo "Downloading NotchDeck…"
  curl -fL --progress-bar "$url" -o "$folder/NotchDeck.dmg"
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "$folder/volume" "$folder/NotchDeck.dmg"
  codesign --verify --deep --strict "$folder/volume/NotchDeck.app"

  needs=$(plutil -extract LSMinimumSystemVersion raw "$folder/volume/NotchDeck.app/Contents/Info.plist")
  has=$(sw_vers -productVersion)
  if (( ${has%%.*} < ${needs%%.*} )); then
    echo "This version needs macOS $needs, and this Mac has $has."
    echo "The last one for older Macs: https://github.com/navjotdhanawat/notchdeck/releases/tag/v0.3.1"
    exit 1
  fi

  osascript -e 'if application id "com.navjotdhanawat.NotchDeck" is running then quit application id "com.navjotdhanawat.NotchDeck"' >/dev/null 2>&1 || true
  ditto "$folder/volume/NotchDeck.app" "$folder/NotchDeck.app"
  rm -rf "$target"
  mv "$folder/NotchDeck.app" "$target"
  open "$target"
  echo "NotchDeck is in Applications and running. Move the pointer to the notch."
}

# All at the end, so a download that stops halfway runs nothing.
main
