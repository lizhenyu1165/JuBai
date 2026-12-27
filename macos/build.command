#!/bin/zsh -f
set -eu
cd "${0:A:h}"
out="${1:-$PWD/../橘白.app}"
if [[ -e "$out" ]]; then echo '目标已存在，请指定全新的 .app 路径。'; exit 1; fi
scratch="$(mktemp -d "${TMPDIR:-/tmp}/CodexSwitchBuild.XXXXXX")"
trap '[[ -n "$scratch" && -d "$scratch" && ! -L "$scratch" ]] && /bin/rm -rf -- "$scratch"' EXIT
cache="${SWIFT_MODULE_CACHE:-$scratch/cache}"
bundle="$scratch/橘白.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$scratch/AppIcon.iconset"
cp Info.plist "$bundle/Contents/"
swift -module-cache-path "$cache" Tools/Icon.swift "$scratch/AppIcon.iconset" "$bundle/Contents/Resources/AppIcon.icns"
swiftc -swift-version 5 -module-cache-path "$cache" -target arm64-apple-macosx14.0 -O Core.swift Bridge.swift Official.swift Storage.swift Incremental.swift Engine.swift Desktop.swift Dashboard.swift HomeView.swift Model.swift Views.swift App.swift -o "$bundle/Contents/MacOS/CodexSwitchMac"
codesign --force --sign - --timestamp=none "$bundle"
codesign --verify --strict "$bundle"
mv -n "$bundle" "$out"
echo "$out"
