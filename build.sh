#!/bin/bash
# Run on a Mac with Xcode: bash build.sh
# Makes Arpana-NCLEX.ipa (not signed yet; Sideloadly signs it with an Apple ID) and a copy for the iPhone simulator.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf out && mkdir -p out/Payload out/sim
make_app() { # sdk, target, platform name, folder
  local app="$4/NCLEXStudio.app"; mkdir -p "$app"
  xcrun -sdk "$1" swiftc -swift-version 5 -parse-as-library -O -target "$2" -module-name NCLEXStudio App.swift -o "$app/NCLEXStudio"
  sed -e "s/>VERSION</>$(cat version.txt)</" -e "s/>BUILD</>$(date +%Y%m%d%H%M)</" -e "s/>PLATFORM</>$3</" Info.plist > "$app/Info.plist"
  plutil -lint "$app/Info.plist"
  cp icons/*.png "$app/"; cp -R www "$app/www"
}
make_app iphoneos arm64-apple-ios16.4 iPhoneOS out/Payload
make_app iphonesimulator "$(uname -m)-apple-ios16.4-simulator" iPhoneSimulator out/sim
codesign --force --sign - out/sim/NCLEXStudio.app
(cd out && zip -qry Arpana-NCLEX.ipa Payload)
ls -lh out/Arpana-NCLEX.ipa
