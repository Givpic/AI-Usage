#!/bin/zsh
set -eu
cd "$(dirname "$0")"
app="build/AI Usage.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
cp AppIcon.icns installer.py claude_usage.py read.py usage.js "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'EOF'
<plist version="1.0"><dict><key>CFBundleIconFile</key><string>AppIcon.icns</string><key>CFBundleExecutable</key><string>QuotaPeek</string><key>CFBundleIdentifier</key><string>org.givpic.AIUsage</string><key>CFBundleName</key><string>AI Usage</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>14</string><key>CFBundleShortVersionString</key><string>1.8.1</string><key>LSMultipleInstancesProhibited</key><true/><key>LSUIElement</key><true/></dict></plist>
EOF
swiftc -target arm64-apple-macosx14.0 main.swift Names.swift GeminiWeb.swift -o "$app/Contents/MacOS/QuotaPeek"
if [[ -n "${APP_BUNDLE_ID:-}" ]]; then
    plutil -replace CFBundleIdentifier -string "$APP_BUNDLE_ID" "$app/Contents/Info.plist"
fi
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
