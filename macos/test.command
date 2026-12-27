#!/bin/zsh -f
set -eu
cd "${0:A:h}"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/CodexSwitchTests.XXXXXX")"
trap '[[ -n "$scratch" && -d "$scratch" && ! -L "$scratch" ]] && /bin/rm -rf -- "$scratch"' EXIT
swiftc -swift-version 5 -module-cache-path "${SWIFT_MODULE_CACHE:-$scratch/cache}" Core.swift Bridge.swift Official.swift Storage.swift Incremental.swift Engine.swift Desktop.swift Dashboard.swift HomeView.swift Model.swift Views.swift Tests/Tests.swift Tests/DefaultTests.swift Tests/DesktopTests.swift -o "$scratch/Tests"
"$scratch/Tests" "$scratch"
