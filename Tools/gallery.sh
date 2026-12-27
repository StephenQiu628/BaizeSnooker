#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
swiftc -module-cache-path /private/tmp/BaizeSwiftCache -D UI_TEST Sources/{Core,Game,Renderer,App}/*.swift Tests/{Render,Snapshots}.swift -o /private/tmp/baize-gallery
