#!/usr/bin/env bash
# Install GodotSteam GDExtension into the Godot project.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$ROOT/shaders-godot/godot-project"
ADDON="$PROJECT/addons/godotsteam"
VERSION="${GODOTSTEAM_VERSION:-v4.19.1-gde}"
ZIP="godotsteam-4.19.1-gdextension-plugin-4.4.zip"
URL="https://codeberg.org/GodotSteam/GodotSteam/releases/download/${VERSION}/${ZIP}"

if [[ -f "$ADDON/godotsteam.gdextension" && "${GODOTSTEAM_FORCE:-0}" != "1" ]]; then
	echo "GodotSteam already installed at $ADDON (set GODOTSTEAM_FORCE=1 to reinstall)"
	exit 0
fi

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

echo "Downloading GodotSteam ${VERSION}..."
curl -fsSL -o "$tmpdir/$ZIP" "$URL"
mkdir -p "$PROJECT/addons"
# Windows CI images often lack unzip; Python's zipfile is always available.
if command -v unzip >/dev/null 2>&1; then
	unzip -q "$tmpdir/$ZIP" -d "$PROJECT"
else
	python3 - "$tmpdir/$ZIP" "$PROJECT" <<'PY'
import sys, zipfile
zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])
PY
fi
echo "Installed GodotSteam to $ADDON"
