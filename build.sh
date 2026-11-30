#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ $(uname -s) != Darwin ]]; then echo 'Requires macOS and an approved Swift development toolchain.'; exit 1; fi
mkdir -p WeatherMac.app/Contents/MacOS
cp Info.plist WeatherMac.app/Contents/Info.plist
xcrun swiftc -O -target arm64-apple-macos13.0 Sources/main.swift -o WeatherMac.app/Contents/MacOS/WeatherMac
 echo 'Built WeatherMac.app. Run only if permitted by your device administrator.'
