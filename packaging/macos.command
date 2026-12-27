#!/bin/zsh -f
set -euo pipefail
cd "${0:A:h:h}"
# The Swift compiler explicitly targets arm64. Native tests use the host CPU.
[[ "$(uname -s)" == Darwin ]]
# Give all test subprocesses one physical path, outside macOS's /var aliases.
if [[ -n "${RUNNER_TEMP:-}" ]]; then
    export TMPDIR="$(cd -P "$RUNNER_TEMP" && pwd -P)/"
    export NSUnbufferedIO=YES
fi
zsh macos/test.command
scratch="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/jubai-release.XXXXXXXX")"
mkdir -p "$scratch/disk" "$scratch/mount" dist
app="$scratch/disk/橘白.app"
zsh macos/build.command "$app"
cp LICENSE "$scratch/disk/LICENSE.txt"
ln -s /Applications "$scratch/disk/Applications"
dmg="$PWD/dist/JuBai-2.4.0-macOS-arm64.dmg"
hdiutil create -volname '橘白 2.4.0' -srcfolder "$scratch/disk" -fs HFS+ -format UDZO -ov "$dmg"
hdiutil verify "$dmg"
hdiutil attach -readonly -nobrowse -mountpoint "$scratch/mount" "$dmg"
{
    [[ "$(readlink "$scratch/mount/Applications")" == /Applications ]]
    ditto "$scratch/mount/橘白.app" "$scratch/copied.app"
    codesign --verify --deep --strict --verbose=2 "$scratch/copied.app"
    [[ "$(lipo -archs "$scratch/copied.app/Contents/MacOS/CodexSwitchMac")" == arm64 ]]
    [[ "$(plutil -extract CFBundleShortVersionString raw "$scratch/copied.app/Contents/Info.plist")" == 2.4.0 ]]
    echo 'PASS mounted DMG, copied bundle signature, version and arm64 architecture'
} always {
    hdiutil detach "$scratch/mount"
}
