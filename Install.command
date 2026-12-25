#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if ! /usr/bin/xcrun --find swiftc >/dev/null 2>&1; then
 echo "Для сборки нужны инструменты Apple. После установки снова открой Install.command."
 /usr/bin/xcode-select --install || true
 exit 1
fi
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
dest="$HOME/Applications/Jarvis $version.app"
if [[ -e "$dest" ]]; then echo "Уже существует $dest. Перенеси его в другую папку для повторной сборки."; exit 1; fi
mkdir -p "$HOME/Applications"
work=$(mktemp -d "$HOME/Applications/.Jarvis.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
app="$work/Jarvis.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
echo "Сборка Jarvis $version…"
/usr/bin/xcrun swiftc -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macosx14.0" Source/*.swift -o "$app/Contents/MacOS/Jarvis"
mkdir -p "$app/Contents/Resources"
"$app/Contents/MacOS/Jarvis" --make-icon "$work/Jarvis.iconset"
/usr/bin/iconutil -c icns "$work/Jarvis.iconset" -o "$app/Contents/Resources/Jarvis.icns"
test -s "$app/Contents/Resources/Jarvis.icns"
mkdir -p "$app/Contents/Resources/ProjectSource/Source"
cp Info.plist Install.command "$app/Contents/Resources/ProjectSource/"
cp Source/*.swift "$app/Contents/Resources/ProjectSource/Source/"
/usr/bin/codesign --force --sign - "$app"
/usr/bin/codesign --verify --strict "$app"
"$app/Contents/MacOS/Jarvis" --test
mv "$app" "$dest"
/usr/bin/open -n "$dest"
