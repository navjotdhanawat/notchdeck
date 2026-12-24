#!/bin/zsh
# Makes the pictures of the README in docs/showcase from the real app with made-up data.
# Needs a build (scripts/build.sh), Google Chrome, ffmpeg and webp. Leave the Mac alone for about two minutes.
#   tools/showcase/make.sh [film|stills]    one part only
set -euo pipefail
cd "$(dirname "$0")/../.."
work=${SHOWCASE_WORK:-$(mktemp -d)}; out=docs/showcase; app=build/NotchDeck.app/Contents/MacOS/NotchDeck
mkdir -p "$out" "$work/shots" "$work/frames"

draw() { # scene, part, width, height, file
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless --disable-gpu --allow-file-access-from-files --hide-scrollbars \
        --user-data-dir="$work/chrome" --force-device-scale-factor=2 --default-background-color=00000000 --virtual-time-budget=3000 \
        --window-size="$3,$4" --screenshot="$5" "file://$PWD/tools/showcase/scene.html?scene=$1&part=$2&shots=file://$work/shots" 2>/dev/null
}

if [[ ${1:-all} != film ]]; then
    # An old set can be used again while only the text changes.
    [[ -f $work/shots/calendar.png ]] || CLEAR_SHOTS=1 "$app" --selftest "$work/shots" > "$work/selftest.txt" || { grep ^FAIL "$work/selftest.txt"; exit 1; }
    for still in files:544 clipboard:544 agents:614 calendar:544; do
        name=${still%:*}
        draw "still-$name" all 984 "${still#*:}" "$work/$name.png"
        cwebp -quiet -q 86 -alpha_q 100 "$work/$name.png" -o "$out/$name.webp"
    done
fi

if [[ ${1:-all} != stills ]]; then
    for scene in home clipboard agents files; do draw $scene screen 960 540 "$work/scene-$scene.png"; done
    draw home frame 984 564 "$work/frame.png"
    draw home all 984 564 "$work/mask.png"
    [[ -f $work/tour.mov ]] || "$app" --showcase "$work"
    # The start is only the wait for the recorder. 1312 px wide is sharp enough in GitHub's column.
    rm -f "$work"/frames/*(N)
    ffmpeg -v error -y -ss "${START:-1.6}" -t "${LENGTH:-15.6}" -i "$work/tour.mov" -loop 1 -i "$work/frame.png" -loop 1 -i "$work/mask.png" -filter_complex \
        "[0]fps=20,pad=1968:1128:24:24:black,format=rgba[film];[film][1]overlay=shortest=1[framed];[2]format=rgba,alphaextract[mask];[framed][mask]alphamerge=shortest=1,scale=1312:-1:flags=lanczos" "$work/frames/%04d.png"
    img2webp -loop 0 -lossy -q 82 -m 6 -d 50 "$work"/frames/*.png -o "$out/tour.webp"
fi
ls -la "$out"; echo "Working files: $work"
