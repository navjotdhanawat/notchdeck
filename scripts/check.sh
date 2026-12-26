#!/bin/zsh
# Every automatic check: unit tests in all packages, then the self-test of the built app.
#   scripts/check.sh           everything
#   scripts/check.sh --unit    unit tests only
set -uo pipefail
root=${0:A:h:h}
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
failed=0
packages=(Core DesignSystem Services Shell Features)
for name in $packages; do
  ( swift test --package-path "$root/Packages/$name" >"$work/$name" 2>&1; echo $? >"$work/$name.exit" ) &
done
# The app builds alongside the tests.
[[ "${1:-}" == --unit ]] || ( "$root/scripts/build.sh" >"$work/build" 2>&1; echo $? >"$work/build.exit" ) &
wait
for name in $packages; do
  grep -E 'Test run with' "$work/$name" | sed "s/^/$name: /"
  if [[ $(<"$work/$name.exit") != 0 ]]; then failed=1; grep -E "error:|✘" "$work/$name" | sort -u | head -20; fi
done
# Boundaries the compiler cannot see: the shell and core never name a card.
if grep -rnE '(Agents|Files|Clipboard|Media|Levels|Calendar|Pilot|Hello)Card' "$root/Packages/Shell/Sources" "$root/Packages/Core/Sources"; then
  echo "The shell or core names a card."; failed=1
fi
if [[ "${1:-}" != --unit ]]; then
  app=$(tail -1 "$work/build")
  if [[ $(<"$work/build.exit") == 0 ]]; then
    grep warning: "$work/build"
    if grep -q "This card proves the deck" "$app/Contents/MacOS/NotchDeck"; then echo "Release contains the Hello card."; failed=1; fi
    if grep -q "Does things on this Mac when you ask by voice" "$app/Contents/MacOS/NotchDeck"; then echo "Release contains the Pilot mock."; failed=1; fi
    "$app/Contents/MacOS/NotchDeck" --selftest >"$work/self" 2>&1 || failed=1
    grep -v ^PASS "$work/self"
    echo "Self-test: $(grep -c ^PASS "$work/self") passed, $(grep -c ^FAIL "$work/self") failed"
  else
    cat "$work/build"; failed=1
  fi
fi
exit $failed
