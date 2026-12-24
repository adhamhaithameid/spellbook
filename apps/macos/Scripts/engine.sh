#!/bin/bash
# Builds the Rust engine and writes its Swift interface. Run it after a change in crates/engine.
#   engine.sh [debug|release]
set -euo pipefail
cd "$(dirname "$0")/../../.."
profile=${1:-debug}
# The rustup toolchain, not another cargo in PATH.
export PATH="$HOME/.cargo/bin:$PATH" MACOSX_DEPLOYMENT_TARGET=14.0
flags=()
[[ $profile == release ]] && flags=(--release)
cargo build -p spellbook-engine ${flags[@]+"${flags[@]}"}
library=target/$profile/libspellbook_engine.a
out=apps/macos/Generated
mkdir -p "$out/Engine" "$out/EngineFFI/include" "$out/lib"
# A new date on the library makes Swift link again, so copy it only if it changed.
cmp -s "$library" "$out/lib/libspellbook_engine.a" || cp -f "$library" "$out/lib/"
work=$(mktemp -d)
cargo run -q -p bindgen -- "$library" "$work" --swift-sources --headers
for file in "$work"/*; do
  case $file in
    *.swift) to=$out/Engine/Engine.swift ;;
    *.h) to=$out/EngineFFI/include/$(basename "$file") ;;
  esac
  cmp -s "$file" "$to" || cp -f "$file" "$to"
done
# A C target needs one source file.
[[ -f $out/EngineFFI/empty.c ]] || : >"$out/EngineFFI/empty.c"
rm -rf "$work"
