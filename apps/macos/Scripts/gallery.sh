#!/bin/bash
# Makes one page with every card style, spell and window in every state. No window opens.
# It takes about a minute, then prints the page.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$PWD/build/gallery
rm -rf "$out"
mkdir -p "$out"
[[ -d Generated ]] || Scripts/engine.sh
PICTURES=$out swift test --quiet

{
  cat <<'HTML'
<!doctype html><html lang="en"><meta charset="utf-8"><title>Spellbook gallery</title>
<style>
  :root { color-scheme: light dark; font: 15px/1.5 system-ui; }
  body { margin: 32px; background: light-dark(#e9e9ec, #1c1c1e); }
  section { display: flex; flex-wrap: wrap; gap: 24px; align-items: start; margin-bottom: 48px; }
  figure { margin: 0; max-width: 100%; }
  img { display: block; max-width: min(100%, 720px); border-radius: 8px; }
</style><h1>Spellbook gallery</h1>
HTML
  group() {
    echo "<h2>$1</h2><section>"
    shift
    for name in "$@"; do
      # A state without a picture is an error, not an empty place.
      [[ -s $out/$name.png ]] || { echo "No picture: $name" >&2; exit 1; }
      echo "<figure><img src='$name.png' alt=''><figcaption>${name//-/ }</figcaption></figure>"
    done
    echo "</section>"
  }
  styles=(ticket trading arcane tarot desk)
  group "Cards" "${styles[@]/#/style-}" photo hands
  group "While a card is dragged" "${styles[@]/#/drag-}"
  group "After the drop" "${styles[@]/#/cast-}"
  group "Window" window-{light,dark} window-skills-{light,dark} window-{fill,none,worst}
  group "Dock" dock-{light,dark} dock-search-{light,dark}
  group "Notch" notch notch-worst notch-closed
  group "Library" details-{light,dark} details-prompt-{light,dark} stack-{light,dark}
  group "Settings" settings-{open,cards,text}-{light,dark}
} >"$out/index.html"
echo "$out/index.html"
