#!/bin/bash
# Uses each launcher with the real mouse and keyboard, and casts cards into real apps.
# It takes over the screen, so it runs in CI.
# On your own Mac: SPELLBOOK_USE_SCREEN=1 tests/drag/run.sh
set -euo pipefail
if [[ -z ${CI:-} && -z ${SPELLBOOK_USE_SCREEN:-} ]]; then
  echo "This test needs the screen. Set SPELLBOOK_USE_SCREEN=1."
  exit 2
fi
cd "$(dirname "$0")"
app=$PWD/../../apps/macos/build/Spellbook.app/Contents/MacOS/Spellbook
work=$(mktemp -d)
out=${DRAG_OUTPUT:-$work}
mkdir -p "$out"
failed=0

photo() { screencapture -x -t jpg "$out/$1.jpg" || true; }
finish() {
  photo last
  # shellcheck disable=SC2046
  kill $(jobs -p) 2>/dev/null || true
  cat "$work/app.log" "$work/receiver.log" 2>/dev/null || true
}
trap finish EXIT
ok() { echo "ok    $1"; }
fail() {
  echo "FAIL  $1"
  failed=1
  photo "fail-$RANDOM"
}

swiftc drag.swift -o "$work/screen"
swiftc receiver.swift -o "$work/receiver"
screen=$work/screen

export SPELLBOOK_HOME=$work/home
mkdir -p "$SPELLBOOK_HOME/.agents/skills/tdd"
printf -- '---\nname: tdd\ndescription: Test first\n---\n' >"$SPELLBOOK_HOME/.agents/skills/tdd/SKILL.md"
db=$SPELLBOOK_HOME/spellbook/spellbook.db

"$work/receiver" "$work/receiver.txt" >"$work/receiver.log" &
printf '#!/bin/bash\nprintf "\\e[3;440;60t\\e[8;12;60t"\nexec python3 "%s/terminal.py" "%s/terminal.txt"\n' \
  "$PWD" "$work" >"$work/terminal.command"
chmod +x "$work/terminal.command"
open -a Terminal "$work/terminal.command"

# window <app> [width height]: waits for a window and prints its place.
window() {
  for _ in {1..24}; do
    "$screen" window "$@" && return
    sleep 0.25
  done
  echo "No window: $*" >&2
  "$screen" list "$1" >&2 || true
  return 1
}
gone() {
  for _ in {1..12}; do
    "$screen" window "$@" >/dev/null || return 0
    sleep 0.25
  done
  return 1
}
sql() { sqlite3 -cmd ".timeout 5000" "$db" "$1"; }

# start <settings json>: starts the app again with these settings.
running=""
start() {
  [[ -n $running ]] && { kill "$running"; wait "$running" 2>/dev/null || true; }
  [[ -f $db ]] && sql "INSERT OR REPLACE INTO settings (id, json) VALUES (1, '$1');"
  # The pointer waits in a corner, so that it opens nothing.
  "$screen" move 30 700
  "$app" >>"$work/app.log" 2>&1 &
  running=$!
  sleep 3
}

start '{}'
[[ -f $db ]] || { fail "the app made no database"; exit 1; }
# The CI Mac asks for reduced motion, and then a drop shows only one soft circle.
full='"motion":"full"'
sql "INSERT INTO prompts (id, title, body, category) VALUES ('multi', 'Multi', 'one' || char(10) || 'two — café ✓', '');
  INSERT INTO favourites VALUES ('prompt:multi'), ('skill:tdd');
  INSERT INTO casts (card, target, method) VALUES ('skill:tdd', '', 'copy'), ('prompt:multi', '', 'copy');"

read -r x y _ _ <<<"$(window receiver)"
receiver="$((x + 200)) $((y + 150))"
light="$((x + 200)) $((y + 260))"
title_bar="$((x + 300)) $((y + 14))"
read -r x y w h <<<"$(window Terminal)"
terminal="$((x + w / 2)) $((y + h / 2))"
one_line="b'one two \\xe2\\x80\\x94 caf\\xc3\\xa9 \\xe2\\x9c\\x93'"

check() {
  local actual
  actual=$(cat "$2" 2>/dev/null || true)
  if [[ $actual == "$3" ]]; then ok "$1"; else fail "$1: got [$actual], expected [$3]"; fi
  : >"$2"
}
# film <name>: a photo every 0.3 seconds. A slow machine needs a second for one photo.
film() {
  for i in $(seq 1 16); do
    sleep 0.3
    photo "$1-$(printf %02d "$i")" &
  done
  wait
}

echo "== Window"
start "{$full,\"launcher\":\"window\"}"
read -r x y _ _ <<<"$(window Spellbook 640 444)"
photo window
film cast &
filming=$!
# The first row of the history is the newest cast.
# shellcheck disable=SC2086
"$screen" drag $((x + 200)) $((y + 163)) $receiver
wait "$filming"
check "a prompt from the history keeps its line break in a text view" "$work/receiver.txt" $'one\ntwo — café ✓'
if gone Spellbook 640 444; then ok "the window closes after a cast"; else fail "the window stayed open"; fi
"$screen" key 49 option
read -r x y _ _ <<<"$(window Spellbook 640 444)" && ok "the hotkey opens the window"
# Point at Skills to open its list.
"$screen" move $((x + 470)) $((y + 84))
sleep 0.6
photo window-skills
# shellcheck disable=SC2086
"$screen" drag $((x + 200)) $((y + 163)) $receiver $terminal
check "a skill is a command in a terminal" "$work/terminal.txt" "b'/tdd '"
printf '' | pbcopy
"$screen" key 49 option
window Spellbook 640 444 >/dev/null
sleep 0.3
"$screen" type multi
sleep 0.4
photo window-search
"$screen" key 36
sleep 0.3
if [[ $(pbpaste) == $'one\ntwo — café ✓' ]]; then ok "typing and Return copy a card"; else fail "the clipboard has [$(pbpaste)]"; fi
gone Spellbook 640 444 || fail "the window stayed open after a copy"
"$screen" key 49 option
window Spellbook 640 444 >/dev/null
"$screen" key 53
if gone Spellbook 640 444; then ok "Escape closes the window"; else fail "Escape did nothing"; fi

"$screen" key 49 option
read -r x y _ _ <<<"$(window Spellbook 640 444)"
# A title bar takes no text, but it is part of an app window: the card goes to that app's field.
: >"$work/receiver.txt"
# shellcheck disable=SC2086
"$screen" drag $((x + 200)) $((y + 163)) $title_bar
sleep 1.5
check "a card dropped on a window goes to its input field" "$work/receiver.txt" $'one\ntwo — café ✓'
if gone Spellbook 640 444; then ok "the window closes after a drop on a window"; else fail "the window stayed open after a drop on a window"; fi
"$screen" key 49 option
read -r x y _ _ <<<"$(window Spellbook 640 444)"
# The menu bar takes no text and belongs to no window, so this drag is cancelled.
"$screen" drag $((x + 200)) $((y + 163)) 600 10
sleep 1.2
if window Spellbook 640 444 >/dev/null; then
  ok "the window comes back after a cancelled drag"
  "$screen" key 53
  if gone Spellbook 640 444; then ok "the window has the keyboard after a cancelled drag"; else fail "Escape did nothing after a cancelled drag"; fi
else
  fail "the window is gone after a cancelled drag"
fi
for _ in {1..20}; do "$screen" key 49 option; done
sleep 0.5
if gone Spellbook 640 444; then ok "20 fast hotkeys end with a closed window"; else fail "the window is open after 20 hotkeys"; fi

echo "== Dock"
start "{$full,\"launcher\":\"dock\",\"dock_shows\":\"always\"}"
# The start opens the search next to the dock.
window Spellbook 360 392 >/dev/null
photo dock-search
"$screen" key 53
gone Spellbook 360 392 || fail "the list stayed open"
read -r x y _ _ <<<"$(window Spellbook 56 160)" && ok "the dock stays on the screen"
"$screen" move $((x + 28)) $((y + 32))
read -r lx ly _ _ <<<"$(window Spellbook 360 392)" && ok "pointing at Prompts opens the list"
sleep 0.4
photo dock
# shellcheck disable=SC2086
"$screen" drag $((lx + 150)) $((ly + 65)) $terminal
check "a prompt from the dock is one line in a terminal" "$work/terminal.txt" "$one_line"
"$screen" move $((x + 28)) $((y + 128))
window Spellbook 360 392 >/dev/null
"$screen" move 400 700
if gone Spellbook 360 392; then ok "the list closes when the pointer leaves"; else fail "the list stayed open"; fi
"$screen" shake $((x + 28)) $((y + 32)) 400 700 20
if gone Spellbook 360 392; then ok "20 fast movements end with a closed list"; else fail "the list stayed open after fast movements"; fi
"$screen" shake 400 700 $((x + 28)) $((y + 128)) 20
sleep 0.4
if window Spellbook 360 392 >/dev/null; then ok "20 fast movements end with an open list"; else fail "the list is closed below the pointer"; fi
"$screen" move 400 700
gone Spellbook 360 392 || fail "the list stayed open"
start "{$full,\"launcher\":\"dock\",\"dock_shows\":\"apps\",\"dock_apps\":[\"com.apple.Terminal\"]}"
"$screen" key 53
osascript -e 'tell application "Finder" to activate' || true
open -a Finder
if gone Spellbook 56 160; then ok "the dock hides over other apps"; else fail "the dock shows over Finder"; fi
open -a Terminal
window Spellbook 56 160 >/dev/null && ok "the dock shows over a chosen app"

echo "== Notch"
start "{$full,\"launcher\":\"notch\"}"
"$screen" key 53
gone Spellbook 720 412 || fail "the notch stayed open"
width=$(osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSScreen.mainScreen.frame.size.width')
"$screen" move $((width / 2)) 8
read -r x y _ _ <<<"$(window Spellbook 720 412)" && ok "pointing at the notch opens it"
sleep 0.7
photo notch
# The right half holds the skills. The first row is below the search field.
# shellcheck disable=SC2086
"$screen" drag $((x + 480)) $((y + 122)) $receiver
check "a skill from the notch is a sentence in a text view" "$work/receiver.txt" "Use the tdd skill."
"$screen" move $((width / 2)) 8
window Spellbook 720 412 >/dev/null
"$screen" move 400 760
if gone Spellbook 720 412; then ok "the notch closes when the pointer leaves"; else fail "the notch stayed open"; fi
"$screen" shake $((width / 2)) 8 400 760 20
if gone Spellbook 720 412; then ok "20 fast movements end with a closed notch"; else fail "the notch stayed open after fast movements"; fi
"$screen" shake 400 760 $((width / 2)) 8 20
sleep 0.6
if window Spellbook 720 412 >/dev/null; then ok "20 fast movements end with an open notch"; else fail "the notch is closed below the pointer"; fi
photo notch-shaken
"$screen" key 53

echo "== Settings"
start "{$full,\"launcher\":\"window\"}"
"$screen" key 43 command
sleep 1.5
photo settings
list=$("$screen" list Spellbook)
# Layer 3 is above the windows of other apps.
if gone Spellbook 640 444 && [[ $list == *"layer 3"*"Width = 640"* ]]; then ok "Command and comma opens Settings"; else fail "Settings did not open in front: $list"; fi

echo "== Cards"
start "{$full,\"launcher\":\"cards\"}"
sleep 2
photo cards
"$screen" list Spellbook
# The only skill is the middle card of the left hand: a quarter into the space after the sidebar.
read -r x y w h <<<"$(window Spellbook)"
card="$((x + 190 + (w - 190) / 4 + 6)) $((y + 52 + (h - 112) / 2))"
# shellcheck disable=SC2086
value=$("$screen" light "$out/cards.jpg" $card)
if [[ $value -lt 200 ]]; then ok "the 3D cards are on the screen: brightness $value"; else fail "the library is blank: brightness $value"; fi
# macOS still counts Command as held after the last test. A held key must not stop a cast.
# shellcheck disable=SC2086
"$screen" drag $card $receiver
check "a skill from the left hand is a sentence in a text view" "$work/receiver.txt" "Use the tdd skill."

rows=$(sql "SELECT count(*) FROM casts WHERE method = 'drag'")
if [[ $rows == 6 ]]; then ok "each cast is counted once"; else fail "expected 6 counted casts, got $rows"; fi

# The spell makes the white window behind it darker, so that the light shows.
darkest=255
for picture in "$out"/cast-*.jpg; do
  # shellcheck disable=SC2086
  value=$("$screen" light "$picture" $light)
  echo "$(basename "$picture"): brightness $value"
  [[ $value -lt $darkest ]] && darkest=$value
done
if [[ $darkest -gt 215 ]]; then fail "the spell is not on the screen: brightness $darkest"; else ok "the spell is on the screen: brightness $darkest"; fi
for picture in "$out"/*.jpg; do sips -Z 1100 "$picture" >/dev/null; done
exit $failed
