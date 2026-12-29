#!/bin/sh
# Builds "build/Photo Vault.app". Set BLOOD if the compiler isn't on PATH.
set -eu
cd "$(dirname "$0")/.."
app="build/Photo Vault.app"
version=$(sed -n 's/^ *version: "\(.*\)"/\1/p' package.blood)
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
"${BLOOD:-blood}" build photo_vault.main -o "$app/Contents/MacOS/PhotoVault"
cp native/AppIcon.icns native/licenses/*.txt "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Photo Vault</string>
    <key>CFBundleExecutable</key><string>PhotoVault</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>io.github.rutthawitc.photovault</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
# The hardened runtime keeps other programs from loading code into the app or reading its memory.
codesign --force --options runtime --sign - "$app"
echo "built $app"
