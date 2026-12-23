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
  screencapture -x "$out/last.png" || true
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
sqlite3 -cmd ".timeout 5000" "$db" "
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
  screencapture -x "$out/panel-$card.png" || true
  casts=$((casts + 1))
  # The card is over the target now and the button is still down.
  (sleep 1.2; "$work/screen" list spellbook | tr -d "\n" | tr -s " " | sed "s/^/while dragging: /" >>"$work/windows.log"; echo >>"$work/windows.log"; screencapture -x "$out/drag-$casts.png") &
  "$work/screen" drag $((x + card_x)) $((y + card_y)) "$@"
  sleep 0.4
  screencapture -x "$out/spell-$casts.png" || true
  "$work/screen" list spellbook | tr -d "\n" | tr -s " " >>"$work/windows.log"
  echo >>"$work/windows.log"
  sleep 1
}

check() {
  local actual
  actual=$(cat "$2" 2>/dev/null || true)
  if [[ $actual == "$3" ]]; then
    echo "ok    $1"
  else
    echo "FAIL  $1: got [$actual], expected [$3]"
    failed=1
    screencapture -x "$out/fail-$RANDOM.png" || true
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
cat "$work/app.log" "$work/receiver.log" "$work/windows.log"
# The spell makes the white window behind it darker, so that the light shows.
read -r x y _ _ <<<"$receiver_window"
light=$("$work/screen" light "$out/spell-1.png" $((x + 200)) $((y + 260)))
if [[ $light -gt 215 ]]; then
  echo "FAIL  the spell is not on the screen: brightness $light"
  failed=1
else
  echo "ok    the spell is on the screen: brightness $light"
fi
if ! grep -q "3D cards: [1-9]" "$work/app.log" || ! grep -q "spell: [1-9]" "$work/app.log"; then
  echo "FAIL  the 3D cards or the spells did not run"
  failed=1
fi
exit $failed
