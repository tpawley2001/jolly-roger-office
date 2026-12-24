#!/usr/bin/env bash
# Copy the files the suite's repos share (bundle/shared/) into each of them: the colour themes
# into all four, the apps' Check for Updates into the three apps.
#   bundle/sync-themes.sh           copy
#   bundle/sync-themes.sh --check   fail if a repo's working copy differs
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$HERE")"
sync() { # <file> <crate folder>...
  local file="$1" dst; shift
  for crate in "$@"; do
    dst="$ROOT/$crate/src/$file"
    if [[ "$MODE" == --check ]]; then
      cmp -s "$HERE/shared/$file" "$dst" || { echo "$dst differs from bundle/shared/$file" >&2; exit 1; }
    else
      install -m644 "$HERE/shared/$file" "$dst"
    fi
  done
}
MODE="${1:-}"
APPS=(wordcraft/crates/ui-egui gridcraft/crates/ui-egui deckcraft/crates/ui-egui)
sync suite_themes.rs craft-launcher/crates/office "${APPS[@]}"
sync suite_updates.rs "${APPS[@]}"
