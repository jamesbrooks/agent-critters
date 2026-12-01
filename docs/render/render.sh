#!/bin/bash
# Renders the docs images. Run from anywhere in the repo: docs/render/render.sh [scene ...]
set -euo pipefail
cd "$(dirname "$0")/../.."

export ROOT=$PWD
export CHROME=${CHROME:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}
export PAGE="file://${ROOT// /%20}/docs/render/render.html"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/critters-render.XXXXXX")
export WORK
trap 'rm -rf "$WORK"' EXIT

[ -x "$CHROME" ] || { echo "Chrome not found at $CHROME (set CHROME)"; exit 1; }
command -v ffmpeg >/dev/null || { echo "ffmpeg is needed (brew install ffmpeg)"; exit 1; }

dump() {
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --no-first-run --no-default-browser-check \
    --user-data-dir="$1/profile" --allow-file-access-from-files --dump-dom "$2" 2>"$1/chrome.log"
}

size() { printf '%-32s %5s KB\n' "${1#"$ROOT"/}" "$(( $(stat -f %z "$1") / 1024 ))"; }

render_one() {
  local scene=$1 dir=$WORK/$1
  mkdir -p "$dir"
  dump "$dir" "$PAGE?scene=$scene" > "$dir/dom.html"
  if grep -q "<pre>ERROR " "$dir/dom.html"; then grep -o "<pre>ERROR [^<]*" "$dir/dom.html" | cut -c6-; return 1; fi
  local meta fps outputs still n=0
  meta=$(grep -o 'META [^<]*' "$dir/dom.html" || true)
  [ -n "$meta" ] || { echo "$scene: no frames (see $dir/chrome.log)"; return 1; }
  fps=$(sed 's/.* fps=\([0-9]*\).*/\1/' <<< "$meta")
  outputs=$(sed 's/.* outputs=\([a-z,]*\).*/\1/' <<< "$meta")
  still=$(sed 's/.* still=\([0-9]*\).*/\1/' <<< "$meta")
  grep -o 'FRAME data:image/png;base64,[A-Za-z0-9+/=]*' "$dir/dom.html" | while read -r line; do
    printf '%s' "${line#*,}" | base64 -D > "$dir/$(printf 'f%04d.png' $n)"
    n=$((n + 1))
  done

  local out=$ROOT/docs
  if [ -z "$outputs" ]; then outputs=gif; out=$ROOT/docs/render/out; mkdir -p "$out"; fi
  for kind in ${outputs//,/ }; do
    case $kind in
      gif)
        # GIFs stay at 15 fps or less to keep them small; frames are scaled to 1x with area averaging.
        ffmpeg -v error -y -framerate "$fps" -i "$dir/f%04d.png" \
          -vf "fps=$(( fps > 15 ? 15 : fps )),scale=iw/2:ih/2:flags=area,split[a][b];[a]palettegen=max_colors=160:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
          -loop 0 "$out/$scene.gif"
        size "$out/$scene.gif" ;;
      avif)
        command -v avifenc >/dev/null || { echo "avifenc is needed for $scene.avif (brew install libavif)"; return 1; }
        avifenc -q 70 -s 6 --fps "$fps" -j all "$dir"/f*.png "$out/$scene.avif" >/dev/null
        size "$out/$scene.avif" ;;
      png)
        ffmpeg -v error -y -i "$dir/$(printf 'f%04d.png' "$still")" \
          -vf "split[a][b];[a]palettegen=max_colors=256:stats_mode=full[p];[b][p]paletteuse=dither=sierra2_4a" "$out/$scene.png"
        size "$out/$scene.png" ;;
    esac
  done
  [ -z "${VERBOSE:-}" ] || grep -o 'LOG [^<]*' "$dir/dom.html" | sed "s/^LOG/    $scene/"
}
export -f dump size render_one

if [ $# -gt 0 ]; then
  scenes=("$@")
else
  mkdir -p "$WORK/list"
  read -r -a scenes <<< "$(dump "$WORK/list" "$PAGE?list=${ALL:+all}" | grep -o 'SCENES [^<]*' | cut -d' ' -f2-)"
fi
printf '%s\n' "${scenes[@]}" | xargs -P "${JOBS:-4}" -I{} bash -c 'render_one "$1"' _ {}
