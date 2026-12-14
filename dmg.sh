#!/bin/zsh
set -eu
cd "$(dirname "$0")"
mkdir -p build
tmp=$(mktemp -d "$PWD/build/dmg.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/source" "$tmp/image" "$tmp/mount"
# Build in isolation so local profiles and previous build products stay out.
cp build.sh AppIcon.icns installer.py claude_usage.py read.py usage.js main.swift Names.swift GeminiWeb.swift "$tmp/source/"
unset APP_BUNDLE_ID
zsh "$tmp/source/build.sh"
mv "$tmp/source/build/AI Usage.app" "$tmp/image/"
ln -s /Applications "$tmp/image/Applications"
dmg="$tmp/AI-Usage.dmg"
hdiutil create -volname "AI Usage" -srcfolder "$tmp/image" -fs HFS+ -format UDZO "$dmg"
hdiutil verify "$dmg"
hdiutil attach -readonly -nobrowse -mountpoint "$tmp/mount" "$dmg"
trap 'hdiutil detach "$tmp/mount" && rm -rf "$tmp"' EXIT
app="$tmp/mount/AI Usage.app"
codesign --verify --deep --strict "$app"
[[ "$(readlink "$tmp/mount/Applications")" == /Applications ]]
[[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == org.givpic.AIUsage ]]
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
hdiutil detach "$tmp/mount"
trap 'rm -rf "$tmp"' EXIT
mv -f "$dmg" build/AI-Usage.dmg
(cd build && shasum -a 256 AI-Usage.dmg > AI-Usage.dmg.sha256)
echo "$version" > build/version.txt
