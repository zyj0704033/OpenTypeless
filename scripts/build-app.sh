#!/bin/bash
# Builds dist/OpenTypeless.app and a zip of it. Runs on Apple silicon Macs.
#   VERSION         version string, default 0.0.0
#   SIGN_IDENTITY   codesign identity, default "-" (ad hoc; macOS then forgets
#                   granted permissions after every rebuild)
set -euo pipefail
cd "$(dirname "$0")/.."
version=${VERSION:-0.0.0}
scripts/fetch-sherpa.sh
scripts/fetch-llama.sh
swift build -c release --product OpenTypeless
bin=$(swift build -c release --show-bin-path)/OpenTypeless

app=dist/OpenTypeless.app
rm -rf dist
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/"
mkdir -p "$app/Contents/Frameworks"
# Only the names the loader asks for (libX.1.dylib), as real files.
for lib in vendor/llama/lib/*.1.dylib; do cp -L "$lib" "$app/Contents/Frameworks/"; done
"$bin" --render-icon dist/AppIcon.iconset
iconutil -c icns dist/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
rm -rf dist/AppIcon.iconset
cp LICENSE THIRD_PARTY_NOTICES.md "$app/Contents/Resources/"
cp -R licenses "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.zyj0704033.OpenTypeless</string>
<key>CFBundleName</key><string>OpenTypeless</string>
<key>CFBundleExecutable</key><string>OpenTypeless</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSMicrophoneUsageDescription</key><string>OpenTypeless 需要麦克风来把你说的话变成文字。录音只在本机处理。</string>
</dict></plist>
P
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign "${SIGN_IDENTITY:--}" "$app"/Contents/Frameworks/*.dylib
codesign --force --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict --verbose=2 "$app"
codesign -d -r- "$app"
ditto -c -k --keepParent "$app" "dist/OpenTypeless-$version.zip"
