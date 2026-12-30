#!/bin/zsh
# Builds "Fish Lector.app" and installs it into ~/Applications. With --no-install it only builds.
# A reinstall needs the Accessibility permission again.
set -e
W=${0:A:h}; B="$W/build/Fish Lector.app"; C="$B/Contents"
[[ -x "$W/tools/bws-2.1.0/bws" ]] || { echo "Missing tools/bws-2.1.0/bws (see README.md)" >&2; exit 1; }
rm -rf "$W/build"; mkdir -p "$C/MacOS" "$C/Resources/scripts" "$C/Resources/tools/bws-2.1.0"
swiftc -O -swift-version 5 -o "$C/MacOS/FishLector" "$W/main.swift"
cp "$W/scripts/fish_say.py" "$C/Resources/scripts/"; cp "$W/tools/bws-2.1.0/bws" "$C/Resources/tools/bws-2.1.0/"
cat > "$C/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.fish-lector</string><key>CFBundleName</key><string>Fish Lector</string><key>CFBundleExecutable</key><string>FishLector</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>1.0</string><key>CFBundleVersion</key><string>1</string><key>LSMinimumSystemVersion</key><string>13.0</string><key>LSUIElement</key><true/></dict></plist>
P
codesign --force -s - "$B"; codesign --verify --strict "$B"
[[ "$1" == --no-install ]] && { echo "built $B"; exit 0; }
mkdir -p ~/Applications; rm -rf ~/Applications/"Fish Lector.app"; cp -R "$B" ~/Applications/; echo installed
