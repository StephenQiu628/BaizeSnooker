#!/bin/zsh
# Reconstruct, then replay, a fixed v1.3 sample with both native engines.
# Requires the development history locally. No checkout, network or user saves.
set -euo pipefail
cd "$(dirname "$0")/.."
old=2405b7ba27a468116e1ccace9346c4a592dd2b5e
git cat-file -e "$old^{commit}"
t=$(mktemp -d /private/tmp/baize-escapes.XXXXXXXX)
trap '[[ "$t" = /private/tmp/baize-escapes.???????? ]] && /bin/rm -rf -- "$t"' EXIT
mkdir "$t/fixtures" "$t/core"
flags=(-swift-version 5 -warnings-as-errors -O -whole-module-optimization -module-cache-path /private/tmp/BaizeSwiftCache)
for file in Table Physics Escape Opponent Rules; do
    git show "${old}:Sources/Core/$file.swift" > "$t/core/$file.swift"
done
git show "${old}:Sources/Game/Pros.swift" > "$t/Pros.swift"
swiftc $flags -D RECORD_HIDDEN_LAYOUTS "$t"/core/*.swift Tests/OpponentTests.swift -o "$t/generate"
swiftc $flags -D LEGACY "$t"/core/*.swift "$t/Pros.swift" Tests/EscapeReplay.swift -o "$t/legacy"
swiftc $flags Sources/Core/*.swift Sources/Game/{Pros,TourStats}.swift Tests/EscapeReplay.swift -o "$t/current"
(
    cd "$t"
    export BAIZE_SEED=147
    ./generate 125 0.94 balanced > /dev/null
    ./generate 125 0.94 middle > /dev/null
    ./generate 125 0.84 safety > /dev/null
    print "v1.3"
    ./legacy
    print "Current"
    ./current
)
