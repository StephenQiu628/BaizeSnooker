import Foundation

/// These are goals, never promised scores. The route has to survive the same
/// cue error, collisions and referee as every other stroke.
enum BreakGoal: String, Codable { case frame, century, maximum }
enum ShotReason: String, Codable {
    case opening, touching, freeBall, escape, penalties, cover, warning
    case risk, noRoute, protect, counter, win, points, shape, develop, straight
}

/// A record of the options the planner actually examined. Keep it independent
/// of the random delivery so that an unfortunate shot cannot rewrite intent.
struct MasterPlan: Codable, Equatable {
    var intended: Plan
    var reason: ShotReason
    var goal: BreakGoal = .frame
    var alternative: Plan?
    var next: Plan?
    var following: Int?
    var difficulty: Int?  // 0 routine, 1 demanding, 2 speculative
    var opensReds = false
    var twoWay = false
    // A second red means another ball and a verified pocket, not simply
    // another way to pot the red already selected.
    var insurance: Plan?
    var wideLanding: Bool?
}

/// Scores at the start of the visit identify a single spell of good or bad
/// touch. No pre-selected visit length, pot result or minimum score.
struct BreakStrategy {
    let quality: Double
    let margin: Int
    let run: Int
    let minimumColour: Int
    let left: Int
    let goal: BreakGoal
    let settled: Bool

    init(_ frame: Frame, skill: Double, profile: PlayerProfile, scoring: Double) {
        let key = frame.visitKey
        let warmth = Self.unit(key) + Self.unit(key &+ 1) - 1
        quality = clamp(0.46 * skill + 0.54 * scoring + 0.24 * warmth, 0, 1)
        margin = frame.scores[frame.turn] - frame.scores[1-frame.turn]
        run = frame.run
        left = frame.remaining
        minimumColour = frame.target == 0 ? clamp(7 - left - margin, 0, 7) : 0
        settled = margin > left
        // More latitude for a proven maximum maker. Five natural red-black
        // pairs are themselves a reason to consider the maximum. A blocked
        // black or a poor leave can still justify another colour.
        let record = max(0,profile.maximums ?? 0)
        let appetite = 0.012 + 0.045 * quality + 0.020 * min(1,Double(record)/6)
        if frame.maximumLive && record > 0 &&
            (run >= 40 || Self.unit(key &+ 2) < appetite) {
            goal = .maximum
        } else if run >= 40 && run < 100 && run + left >= 100 &&
            (settled || run >= 65 || Self.unit(key &+ 3) < quality * 0.66) {
            goal = .century
        } else { goal = .frame }
    }

    var wantsBlack: Bool { goal == .maximum || minimumColour == 7 }
    var building: Bool { run > 0 && !settled }
    // The roster index affects planning, never cue accuracy.
    private static func unit(_ x: UInt64) -> Double {
        var z = x &+ 0x9e3779b97f4a7c15
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return Double((z ^ (z >> 31)) >> 11) / 9007199254740992
    }
}
