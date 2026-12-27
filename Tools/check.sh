#!/bin/zsh
# Native offline regression tests. All products live in a private scratch folder.
set -euo pipefail
cd "$(dirname "$0")/.."
t=$(mktemp -d /private/tmp/baize-check.XXXXXXXX)
trap '[[ "$t" = /private/tmp/baize-check.???????? ]] && /bin/rm -rf -- "$t"' EXIT
flags=(-swift-version 5 -warnings-as-errors -O -whole-module-optimization -module-cache-path /private/tmp/BaizeSwiftCache)
core=(Sources/Core/*.swift)
case "${1:-quick}" in
    quick) stress=2000; games=2; fixed=100; choices=15 ;;
    full) stress=250000; games=125; fixed=500; choices=125 ;;
    *) print -u2 'Usage: zsh Tools/check.sh [quick|full]';exit 64 ;;
esac
swiftc $flags Sources/Core/{Table,Physics}.swift Tests/PhysicsTests.swift -o "$t/physics"
"$t/physics" "$stress"
swiftc $flags -D GAME_PHYSICS -D STRESS_RULES $core Tests/RulesTests.swift -o "$t/rules"
"$t/rules"
swiftc $flags $core Sources/Game/*.swift Tests/GameTests.swift -o "$t/game"
"$t/game"
for test in ProTests WorldDrawTests; do
    swiftc $flags $core Sources/Game/*.swift "Tests/$test.swift" -o "$t/$test"
    "$t/$test"
done
swiftc $flags $core Tests/OpponentTests.swift -o "$t/opponent"
"$t/opponent" "$games" career
if [[ "${1:-quick}" == full ]]; then "$t/opponent" 200 duel; fi
swiftc $flags $core Tests/ShotDifficultyTests.swift -o "$t/geometry"
"$t/geometry" "$fixed" "$choices"
swiftc $flags $core Sources/Game/*.swift Tests/AudienceTests.swift -o "$t/audience"
"$t/audience" "$games"
zsh Tools/input-test.sh
