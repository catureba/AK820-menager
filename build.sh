#!/bin/sh
# Compila o AK820 Control.app
set -e
cd "$(dirname "$0")"
APP="build/AK820 Control.app"
mkdir -p "$APP/Contents/MacOS"
# Universal: Apple Silicon e Intel, a partir do macOS 14.
for ARCH in arm64 x86_64; do
  swiftc -O -parse-as-library -target "$ARCH-apple-macos14.0" Sources/*.swift -o "build/AK820-$ARCH"
done
lipo -create build/AK820-arm64 build/AK820-x86_64 -output "$APP/Contents/MacOS/AK820"
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>AK820</string>
<key>CFBundleIdentifier</key><string>local.ak820control</string>
<key>CFBundleName</key><string>AK820 Control</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
EOF
codesign --force --sign - "$APP"
echo "Pronto: $APP"
