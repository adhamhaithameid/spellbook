#!/bin/bash
# Casts cards into real apps with the real mouse. It takes over the screen, so it runs in CI.
# On your own Mac: SPELLBOOK_USE_SCREEN=1 tests/drag/run.sh
set -euo pipefail
if [[ -z ${CI:-} && -z ${SPELLBOOK_USE_SCREEN:-} ]]; then
  echo "This test needs the screen. Set SPELLBOOK_USE_SCREEN=1."
  exit 2
fi
cd "$(dirname "$0")"
app=$PWD/../../apps/desktop/src-tauri/target/debug/spellbook
work=$(mktemp -d)
out=${DRAG_OUTPUT:-$work}
mkdir -p "$out"

finish() {
  screencapture -x -t jpg "$out/last.jpg" || true
  # shellcheck disable=SC2046
  kill $(jobs -p) 2>/dev/null || true
}
trap finish EXIT

swiftc drag.swift -o "$work/screen"
swiftc receiver.swift -o "$work/receiver"

export SPELLBOOK_HOME=$work/home
mkdir -p "$SPELLBOOK_HOME/.agents/skills/tdd"
printf -- '---\nname: tdd\ndescription: Test first\n---\n' >"$SPELLBOOK_HOME/.agents/skills/tdd/SKILL.md"

"$work/receiver" "$work/receiver.txt" >"$work/receiver.log" &
printf '#!/bin/bash\nprintf "\\e[3;760;500t\\e[8;12;60t"\nexec python3 "%s/terminal.py" "%s/terminal.txt"\n' \
  "$PWD" "$work" >"$work/terminal.command"
chmod +x "$work/terminal.command"
open -a Terminal "$work/terminal.command"

"$app" >"$work/app.log" 2>&1 &
db=$SPELLBOOK_HOME/spellbook/spellbook.db
for _ in {1..60}; do
  [[ -f $db ]] && break
  sleep 0.5
done
sleep 8
# The CI Mac asks for reduced motion, and then a drop shows only one soft circle.
sqlite3 -cmd ".timeout 5000" "$db" "
  INSERT OR REPLACE INTO settings (id, json) VALUES (1, '{\"motion\":\"full\"}');
  INSERT INTO prompts (id, title, body, category) VALUES ('multi', 'Multi', 'one' || char(10) || 'two — café ✓', '');
  INSERT INTO favourites VALUES ('prompt:multi'), ('skill:tdd');"

window() {
  for _ in {1..40}; do
    "$work/screen" window "$1" && return
    sleep 0.5
  done
  echo "No window: $1" >&2
  return 1
}
receiver_window=$(window receiver)
terminal_window=$(window Terminal)
read -r x y _ _ <<<"$receiver_window"
# The panel covers the left part of this window.
receiver="$((x + 310)) $((y + 150))"
read -r x y w h <<<"$terminal_window"
terminal="$((x + w / 2)) $((y + h / 2))"

failed=0
casts=0
now() { perl -MTime::HiRes=time -e 'printf "%.2f", time'; }

# Photos of the first cast: the card over the target, then the spell after the drop.
# A slow machine needs a second for one photo, so each photo gets its own process.
film() {
  local cast=$1 start i
  start=$(now)
  for i in $(seq 1 18); do
    sleep 0.3
    [[ $cast == 1 ]] && (
      screencapture -x -t jpg "$out/film-$(printf %02d "$i").jpg"
      echo "photo $i: asked at $(perl -e "printf '%.1f', $i * 0.3") s, ready at $(perl -e "printf '%.1f', $(now) - $start") s" >>"$work/film.log"
    ) &
  done
  wait
}

# Where the test cards lie in the panel: the first prompt and the only skill.
places=("" "472 460" "215 460")

# cast <card number> <points>: opens the panel at the left edge and drags one card.
cast() {
  local card=$1 panel card_x card_y
  shift
  "$work/screen" move 100 450
  "$app" >/dev/null 2>&1 || true
  sleep 2
  panel=$(window spellbook)
  read -r x y _ _ <<<"$panel"
  read -r card_x card_y <<<"${places[$card]}"
  # The panel follows the pointer. If it did not move, it did not open again.
  if [[ $x -gt 12 || $y -lt 60 ]]; then echo "FAIL  the panel did not open at the pointer: $panel"; failed=1; fi
  screencapture -x -t jpg "$out/panel-$card.jpg" || true
  casts=$((casts + 1))
  film "$casts" &
  local filming=$!
  "$work/screen" drag $((x + card_x)) $((y + card_y)) "$@"
  wait "$filming"
}

check() {
  local actual
  actual=$(cat "$2" 2>/dev/null || true)
  if [[ $actual == "$3" ]]; then
    echo "ok    $1"
  else
    echo "FAIL  $1: got [$actual], expected [$3]"
    failed=1
    screencapture -x -t jpg "$out/fail-$RANDOM.jpg" || true
  fi
  : >"$2"
}

one_line="b'one two \\xe2\\x80\\x94 caf\\xc3\\xa9 \\xe2\\x9c\\x93'"
# shellcheck disable=SC2086
{
  cast 1 $receiver
  check "prompt keeps its line break in a text view" "$work/receiver.txt" $'one\ntwo — café ✓'
  cast 1 $receiver
  check "the same prompt lands again" "$work/receiver.txt" $'one\ntwo — café ✓'
  cast 1 $terminal
  check "prompt is one line in a terminal" "$work/terminal.txt" "$one_line"
  cast 1 $receiver $terminal
  check "text changes when the card crosses another app" "$work/terminal.txt" "$one_line"
  cast 2 $receiver $terminal
  check "skill is a command in a terminal" "$work/terminal.txt" "b'/tdd '"
  cast 2 $terminal $receiver
  check "skill is a sentence in a text view" "$work/receiver.txt" "Use the tdd skill."
}

rows=$(sqlite3 "$db" "SELECT count(*) FROM casts WHERE method = 'drag'")
if [[ $rows != 6 ]]; then
  echo "FAIL  expected 6 recorded casts, got $rows"
  failed=1
fi
cat "$work/app.log" "$work/receiver.log"
# The spell makes the white window behind it darker, so that the light shows.
read -r x y _ _ <<<"$receiver_window"
darkest=255
for photo in "$out"/film-*.jpg; do
  light=$("$work/screen" light "$photo" $((x + 200)) $((y + 260)))
  echo "$(basename "$photo"): brightness $light"
  # The drop is after 1.5 seconds. Before it, the panel covers this place.
  [[ $photo > "$out/film-05.jpg" && $light -lt $darkest ]] && darkest=$light
  sips -Z 900 "$photo" >/dev/null
done
sort -V "$work/film.log"
if [[ $darkest -gt 215 ]]; then
  echo "FAIL  the spell is not on the screen: brightness $darkest"
  failed=1
else
  echo "ok    the spell is on the screen: brightness $darkest"
fi
if ! grep -q "3D cards: [1-9]" "$work/app.log" || ! grep -q "spell: [1-9]" "$work/app.log"; then
  echo "FAIL  the 3D cards or the spells did not run"
  failed=1
fi
exit $failed
