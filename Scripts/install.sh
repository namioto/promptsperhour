#!/usr/bin/env bash
# Installs /Applications/PromptsPerHour.app, updates the hook path, and launches it
set -euo pipefail
cd "$(dirname "$0")/.."

./Scripts/bundle.sh
DEST="/Applications/PromptsPerHour.app"

pkill -f "$DEST/Contents/MacOS/PromptsPerHour" || true
/bin/rm -rf "$DEST"
ditto build/PromptsPerHour.app "$DEST"

"$DEST/Contents/Helpers/pph" install
open "$DEST"
