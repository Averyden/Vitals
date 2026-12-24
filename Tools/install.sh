#!/bin/bash
# Build Release and install into ~/Applications, replacing any old copy.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodebuild -project Vitals.xcodeproj -scheme Vitals -configuration Release \
           -derivedDataPath .build build -quiet

DEST="$HOME/Applications/Vitals.app"
pkill -x Vitals 2>/dev/null || true
rm -rf "$DEST"
cp -R .build/Build/Products/Release/Vitals.app "$DEST"
open "$DEST"
echo "installed $DEST"
