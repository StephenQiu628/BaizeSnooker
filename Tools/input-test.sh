#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
tmpdir=$(mktemp -d /private/tmp/baize-controls-test.XXXXXXXX)
trap '[[ "$tmpdir" = /private/tmp/baize-controls-test.???????? ]] && /bin/rm -rf -- "$tmpdir"' EXIT
swiftc -swift-version 5 -O -whole-module-optimization -warnings-as-errors -module-cache-path /private/tmp/BaizeSwiftCache -D UI_TEST Sources/{Core,Game,Renderer,App}/*.swift Tests/{InteractionTests,AudioMixTests,TourControls,LagControls}.swift -o "$tmpdir/controls"
"$tmpdir/controls"
