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
# Ícone
mkdir -p "$APP/Contents/Resources" build/Icone.iconset
swiftc Assets/gerar-icone.swift -o build/gerar-icone
build/gerar-icone Assets/umbu-logo.svg build/icone.png
for S in 16 32 128 256 512; do
  sips -z $S $S build/icone.png --out "build/Icone.iconset/icon_${S}x${S}.png" >/dev/null
  sips -z $((S * 2)) $((S * 2)) build/icone.png --out "build/Icone.iconset/icon_${S}x${S}@2x.png" >/dev/null
done
iconutil -c icns build/Icone.iconset -o "$APP/Contents/Resources/Icone.icns"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>AK820</string>
<key>CFBundleIdentifier</key><string>local.ak820control</string>
<key>CFBundleName</key><string>AK820 Control</string>
<key>CFBundleIconFile</key><string>Icone</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.3.1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
EOF
# SIGN_IDENTITY="Developer ID Application" assina para distribuição; sem ela, assinatura local.
if [ -n "$SIGN_IDENTITY" ]; then
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
  codesign --force --sign - "$APP"
fi
echo "Pronto: $APP"
