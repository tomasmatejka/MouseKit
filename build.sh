#!/bin/zsh
# Runs the tests and builds build/MouseKit.app. `./build.sh install` also copies it to /Applications.
# SIGN_IDENTITY=- signs without a certificate; such an app loses the Accessibility permission with every build.
set -euo pipefail
cd "${0:A:h}"

mkdir -p build
swiftc -o build/tests Sources/Core.swift Tests/main.swift
build/tests

swiftc -o build/icon Sources/Core.swift Sources/Artwork.swift Tools/main.swift
build/icon build/AppIcon.iconset

app=build/MouseKit.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
iconutil -c icns -o "$app/Contents/Resources/AppIcon.icns" build/AppIcon.iconset
swiftc -O -target arm64-apple-macos14.0 -o "$app/Contents/MacOS/MouseKit" Sources/*.swift
identity=${SIGN_IDENTITY:-MouseKit Local Signing}
if [[ "$identity" != - ]] && ! security find-certificate -c "$identity" >/dev/null 2>&1; then
  echo "Run ./make-certificate.sh first."; exit 1
fi
codesign --force --sign "$identity" "$app"
echo "built $app"

if [[ "${1:-}" == install ]]; then
  if pgrep -xq MouseKit; then echo "Quit MouseKit from its menu first."; exit 1; fi
  rm -rf /Applications/MouseKit.app
  cp -R "$app" /Applications/
  echo "installed /Applications/MouseKit.app"
fi
