#!/bin/zsh
# Follows ADDING_A_CARD.md in a temporary copy: adds the example card, touches only the files the
# page names, and builds the app. Your own folder is not changed.
set -euo pipefail
root=${0:A:h:h}
copy=$(mktemp -d); trap 'rm -rf "$copy"' EXIT
rsync -a --exclude .build "$root/App" "$root/Packages" "$copy/"
cd "$copy"
mkdir -p Packages/Features/Sources/WaterCard
awk '/^```swift$/{on=1;next} /^```$/{on=0} on' "$root/ADDING_A_CARD.md" > Packages/Features/Sources/WaterCard/WaterCard.swift
sed -i '' 's/let cards = \[/let cards = ["WaterCard", /' Packages/Features/Package.swift
sed -i '' 's/\.product(name: "FilesCard", package: "Features"),/.product(name: "WaterCard", package: "Features"), &/' App/Package.swift
sed -i '' -e 's/^import NotchCore$/import WaterCard\
&/' -e 's/^        \]$/            WaterCard(),\
&/' App/Sources/NotchDeck/CardCatalog.swift
echo "Changed files:"; diff -rq --exclude .build "$root/App" App | sed 's/ and .*//; s/Files //' || true
diff -rq --exclude .build "$root/Packages" Packages | sed 's/ and .*//; s/Files //' || true
swift package --package-path Packages/Features describe >/dev/null
if swift build --disable-keychain --package-path App -c release >build.log 2>&1; then
  binary=$(swift build --disable-keychain --package-path App -c release --show-bin-path)/NotchDeck
  grep -q "Counts glasses of water" "$binary" && echo "PASS a new card needs one folder and three list entries"
else
  grep error: build.log | sort -u | head; echo "FAIL the example in ADDING_A_CARD.md does not build"; exit 1
fi
