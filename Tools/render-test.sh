#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
swiftc -module-cache-path /private/tmp/BaizeSwiftCache -D RENDER_TEST Sources/Core/Table.swift Sources/Renderer/*.swift Tests/Render.swift -o /private/tmp/baize-render
