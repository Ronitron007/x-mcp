#!/usr/bin/env bash
# Regenerate dist/*.plugin files from marketplace/plugins/* sources.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$ROOT/dist"
mkdir -p "$DIST"

for plugin_dir in "$ROOT"/marketplace/plugins/*/; do
  name=$(basename "$plugin_dir")
  out="$DIST/$name.plugin"
  rm -f "$out" "/tmp/$name.plugin"
  (cd "$plugin_dir" && zip -r "/tmp/$name.plugin" . -x ".git/*" "node_modules/*" >/dev/null)
  cp "/tmp/$name.plugin" "$out"
  echo "  $out  ($(wc -c < "$out" | awk '{print $1}') bytes)"
done

echo
echo "Done. Upload these files to Cowork via the plugin UI."
