#!/bin/sh
# Eksport web i wdrożenie do /mobile/ (GitHub Pages). Użycie: sh godot/tools/web/deploy.sh (z katalogu repo)
set -e
cd "$(dirname "$0")/../.."
rm -rf build/web && mkdir -p build/web
godot --headless --path . --export-release "Web" build/web/index.html 2>&1 | grep -iE "error|fail" || true
cd ..
rm -rf mobile/* && cp godot/build/web/* mobile/
cp godot/tools/web/index.service.worker.js mobile/index.service.worker.js
echo "wdrożono do mobile/"
