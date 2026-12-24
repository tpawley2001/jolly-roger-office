#!/usr/bin/env bash
# Copy the shared colour themes (bundle/shared/suite_themes.rs) into every repo of the suite.
#   bundle/sync-themes.sh           copy
#   bundle/sync-themes.sh --check   fail if a repo's working copy differs
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$HERE")"
for f in craft-launcher/crates/office wordcraft/crates/ui-egui gridcraft/crates/ui-egui deckcraft/crates/ui-egui; do
  dst="$ROOT/$f/src/suite_themes.rs"
  if [[ "${1:-}" == --check ]]; then
    cmp -s "$HERE/shared/suite_themes.rs" "$dst" || { echo "$dst differs from bundle/shared/suite_themes.rs" >&2; exit 1; }
  else
    install -m644 "$HERE/shared/suite_themes.rs" "$dst"
  fi
done
