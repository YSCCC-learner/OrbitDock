#!/bin/zsh
set -euo pipefail

rm -rf OrbitDock.app
mkdir -p OrbitDock.app/Contents/MacOS OrbitDock.app/Contents/Resources
cp Info.plist OrbitDock.app/Contents/Info.plist

swiftc -O -parse-as-library \
  -sdk "$(xcrun --show-sdk-path)" \
  -framework AppKit \
  -framework SwiftUI \
  -framework UniformTypeIdentifiers \
  -framework ApplicationServices \
  Sources/*.swift \
  -o OrbitDock.app/Contents/MacOS/OrbitDock

codesign --force --deep --sign - OrbitDock.app
echo "Built OrbitDock.app successfully!"
