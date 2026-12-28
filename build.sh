#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
app="$PWD/巅峰斯诺克.app"
temp="$(mktemp -d /private/tmp/baize-build.XXXXXXXX)"
contents="$temp/巅峰斯诺克.app/Contents"
trap 'if [[ "$temp" = /private/tmp/baize-build.???????? ]]; then /bin/rm -rf -- "$temp"; fi' EXIT
mkdir -p "$contents/MacOS" "$contents/Resources"
arch="$(uname -m)"
swiftc -swift-version 5 -warnings-as-errors -whole-module-optimization -O -target "$arch-apple-macosx13.0" \
 -module-cache-path /private/tmp/BaizeSwiftCache Sources/{Core,Game,Renderer,App}/*.swift -o "$contents/MacOS/BaizeSnooker"
cp Resources/Baize.icns "$contents/Resources/"
plutil -lint Tools/Info.plist
cp Tools/Info.plist "$contents/Info.plist"
cp -R Resources/{Arena.png,Arena.metal,CueAtelier.png,SFX,Players} "$contents/Resources"
codesign --force --sign - --timestamp=none "$temp/巅峰斯诺克.app"
codesign --verify --strict "$temp/巅峰斯诺克.app"
ditto "$temp/巅峰斯诺克.app" "$app"
codesign --verify --strict "$app"
du -sh "$app"
