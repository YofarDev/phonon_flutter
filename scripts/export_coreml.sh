#!/bin/bash
# Exports a Phonon checkpoint as the Core ML bundle iOS and macOS load, and
# prints the `flutter: assets:` lines that bundle it in an app.
#
# Usage: scripts/export_coreml.sh <checkpoint_dir | hf://repo/id> <out_dir> [extra export args...]
#
# Needs Rust. A gated model (the Phonon 40m ones) needs `HF_TOKEN` in the
# environment, or `hf auth login`. The weights are CC BY-NC 4.0 for those
# models: see the model card before bundling them in an app.
#
# Example:
#   scripts/export_coreml.sh build/phonon-40m-multilingual example/assets/phonon_coreml
set -euo pipefail
CALLER="$PWD"
cd "$(dirname "$0")/.."

TAG=v0.8.4
TOOLCHAIN=1.100.1
WORK=build/xn-ptts

[ -d "$WORK" ] || { echo "run scripts/build_native.sh first (it clones xn-ptts into $WORK)" >&2; exit 1; }
rustup toolchain install "$TOOLCHAIN" --no-self-update
export PATH="$HOME/.cargo/bin:$PATH" RUSTUP_TOOLCHAIN="$TOOLCHAIN"

# cargo runs inside $WORK: resolve local paths against the caller's folder.
abs() { case "$1" in /*|hf://*) echo "$1" ;; *) echo "$CALLER/$1" ;; esac; }
MODEL="$(abs "$1")"
OUT="$(abs "$2")"
ASSET_DIR="assets/$(basename "$OUT")"
shift 2
EXTRA=()
while [ $# -gt 0 ]; do
  case "$1" in
    --voices|--tokenizer) EXTRA+=("$1" "$(abs "$2")"); shift 2 ;;
    *) EXTRA+=("$1"); shift ;;
  esac
done
HUB=()
case "$MODEL" in hf://*) HUB=(--features hub) ;; esac

# ${HUB[@]+...}: macOS bash 3.2 treats an empty array as unset under `set -u`.
(cd "$WORK" && cargo run --release -p ptts --example export_coreml ${HUB[@]+"${HUB[@]}"} -- \
  --model "$MODEL" "$OUT" ${EXTRA[@]+"${EXTRA[@]}"})

echo
echo "Copy '$OUT' to the app's $ASSET_DIR and add these to its pubspec.yaml:"
echo "flutter:"
echo "  assets:"
(cd "$OUT" && find . -type d | sed 's|^\.$|.|' | sort | awk '{print "    - " "'"$ASSET_DIR"'" substr($0, 2) "/"}')
