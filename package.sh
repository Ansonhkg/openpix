#!/bin/sh
set -eu
cd "$(dirname "$0")"
swift build -c release
bin=$(swift build -c release --show-bin-path)
app=.build/OpenPix.app
mkdir -p "$app/Contents/MacOS"
cp "$bin/OpenPix" "$app/Contents/MacOS/OpenPix"
icons=.build/OpenPix.iconset
mkdir -p "$icons" "$app/Contents/Resources"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Assets/OpenPix.png --out "$icons/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" Assets/OpenPix.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/OpenPix.icns"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIconFile</key><string>OpenPix.icns</string>
<key>CFBundleExecutable</key><string>OpenPix</string>
<key>CFBundleIdentifier</key><string>org.openpix.measure</string>
<key>CFBundleName</key><string>OpenPix</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.9</string>
<key>CFBundleVersion</key><string>10</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSScreenCaptureUsageDescription</key><string>OpenPix reads screen pixels to measure visible objects and save selected screenshots.</string>
</dict></plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
# Fail if the selected identity is unavailable. Never silently change the
# identity that macOS uses to recognize this app between releases.
identity=${OPENPIX_IDENTITY:-Apple Development}
if [ "$identity" = "-" ]; then
  echo "Ad hoc signing is for temporary builds. Screen access may break on rebuild." >&2
fi
codesign --force --timestamp=none --sign "$identity" "$app"
codesign --verify --strict "$app"
echo "$app"
