#!/usr/bin/env bash
set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_DIR="${HOME}/.config/omarchy/plugins/thecountwaits.patchbay"

mkdir -p "$TARGET_DIR/i18n"

for f in manifest.json Panel.qml PatchBoard.qml PatchCanvas.qml PatchJackRow.qml PatchModel.js PlainText.qml patchbay-ctl.py; do
  cp -f "$SRC_DIR/$f" "$TARGET_DIR/$f"
done
cp -f "$SRC_DIR/i18n/en.json" "$TARGET_DIR/i18n/en.json"
chmod +x "$TARGET_DIR/patchbay-ctl.py"

omarchy plugin validate "$TARGET_DIR"
omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true

echo "Installed and validated: $TARGET_DIR"
echo "Enable with: omarchy plugin enable thecountwaits.patchbay"
echo "Add to bar:  omarchy bar put thecountwaits.patchbay --section right"
