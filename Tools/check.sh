#!/bin/zsh
# Native offline regression tests. All products live in a private scratch folder.
set -euo pipefail
cd "$(dirname "$0")/.."
t=$(mktemp -d /private/tmp/baize-check.XXXXXXXX)
trap '[[ "$t" = /private/tmp/baize-check.???????? ]] && /bin/rm -rf -- "$t"' EXIT
flags=(-swift-version 5 -warnings-as-errors -O -whole-module-optimization -module-cache-path /private/tmp/BaizeSwiftCache)
core=(Sources/Core/*.swift)
case "${1:-quick}" in
    quick) stress=2000; games=2; fixed=100; choices=15; layouts=0; escapes=16 ;;
    full) stress=250000; games=125; fixed=500; choices=125; layouts=2000; escapes=300 ;;
    *) print -u2 'Usage: zsh Tools/check.sh [quick|full]';exit 64 ;;
esac
swiftc $flags Sources/Core/{Table,Physics}.swift Tests/PhysicsTests.swift -o "$t/physics"
"$t/physics" "$stress"
swiftc $flags -D GAME_PHYSICS -D STRESS_RULES $core Tests/RulesTests.swift -o "$t/rules"
"$t/rules"
swiftc $flags $core Sources/Game/*.swift Tests/GameTests.swift -o "$t/game"
"$t/game"
swiftc $flags Sources/Core/Table.swift Sources/Game/CueCollection.swift Sources/Renderer/Lens.swift Tests/CueTests.swift -o "$t/cues"
"$t/cues"
swiftc $flags -D GAME_CLOCK $core Sources/Game/*.swift Tests/SpecialRulesTests.swift -o "$t/special"
"$t/special"
swiftc $flags $core Sources/Game/OpeningLag.swift Tests/OpeningLagTests.swift -o "$t/lag"
"$t/lag"
for test in ProTests WorldDrawTests CircuitTests TourGameplayTests TourIntegrityTests; do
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
swiftc $flags $core Sources/Game/*.swift Tests/TargetChoiceTests.swift -o "$t/selection"
"$t/selection" "$layouts"
swiftc $flags $core Sources/Game/*.swift Tests/EscapeTests.swift -o "$t/escapes"
"$t/escapes" "$escapes"
swiftc $flags $core Sources/Game/*.swift Tests/PositionTests.swift -o "$t/position"
swiftc $flags $core Sources/Game/*.swift Tests/BreakBuildingTests.swift -o "$t/breaks"
if [[ "${1:-quick}" == full ]]; then
    "$t/position" 16
    BAIZE_SEED=20260418 "$t/breaks" first 734
    "$t/breaks" 64 2 7 12 16
else
    "$t/position" 2
    "$t/breaks" 4
fi
zsh Tools/input-test.sh
