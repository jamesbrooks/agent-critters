#!/bin/bash
# Renders the README GIFs into docs/. Run from anywhere in the repo: docs/render/render.sh [scene ...]
set -euo pipefail
cd "$(dirname "$0")/../.."

export ROOT=$PWD
export CHROME=${CHROME:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}
export PAGE="file://${ROOT// /%20}/docs/render/render.html"
export WORK=$(mktemp -d "${TMPDIR:-/tmp}/critters-render.XXXXXX")
trap 'rm -rf "$WORK"' EXIT

[ -x "$CHROME" ] || { echo "Chrome not found at $CHROME (set CHROME)"; exit 1; }
command -v ffmpeg >/dev/null || { echo "ffmpeg is needed (brew install ffmpeg)"; exit 1; }

dump() {
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --no-first-run --no-default-browser-check \
    --user-data-dir="$1/profile" --allow-file-access-from-files --dump-dom "$2" 2>"$1/chrome.log"
}

render_one() {
  local scene=$1 dir=$WORK/$1
  mkdir -p "$dir"
  dump "$dir" "$PAGE?scene=$scene" > "$dir/dom.html"
  if grep -q "<pre>ERROR " "$dir/dom.html"; then grep -o "<pre>ERROR [^<]*" "$dir/dom.html" | cut -c6-; return 1; fi
  local fps n=0
  fps=$(grep -o 'META fps=[0-9]*' "$dir/dom.html" | cut -d= -f2)
  [ -n "$fps" ] || { echo "$scene: no frames (see $dir/chrome.log)"; return 1; }
  grep -o 'FRAME data:image/png;base64,[A-Za-z0-9+/=]*' "$dir/dom.html" | while read -r line; do
    printf '%s' "${line#*,}" | base64 -D > "$dir/$(printf 'f%04d.png' $n)"
    n=$((n + 1))
  done
  ffmpeg -v error -y -framerate "$fps" -i "$dir/f%04d.png" \
    -vf "scale=iw/2:ih/2:flags=area,split[a][b];[a]palettegen=max_colors=160:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
    -loop 0 "$ROOT/docs/$scene.gif"
  printf '%-32s %5s KB\n' "docs/$scene.gif" "$(( $(stat -f %z "$ROOT/docs/$scene.gif") / 1024 ))"
  [ -z "${VERBOSE:-}" ] || grep -o 'LOG [^<]*' "$dir/dom.html" | sed "s/^LOG/    $scene/"
}
export -f dump render_one

if [ $# -gt 0 ]; then
  scenes=("$@")
else
  mkdir -p "$WORK/list"
  read -r -a scenes <<< "$(dump "$WORK/list" "$PAGE?list=1" | grep -o 'SCENES [^<]*' | cut -d' ' -f2-)"
fi
printf '%s\n' "${scenes[@]}" | xargs -P "${JOBS:-4}" -I{} bash -c 'render_one "$1"' _ {}
