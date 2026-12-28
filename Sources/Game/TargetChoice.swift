import Foundation

/// An ordered choice of ball, never an aiming solution. The pocket is the
/// easiest verified direct pot for this ball, if there is one. Scores are
/// relative ordering keys for this layout, not real-world pot percentages.
struct TargetChoice: Equatable {
    let id: Int
    let pocket: Int?
    let score: Double
    let centreVisible: Bool
}

extension Coach {
    private static let initialRack = Table.rack()

    static func breakOff(_ frame: Frame) -> Bool {
        // A white returned to the D after an in-off is not a new opening.
        frame.inHand && !frame.handAnywhere && frame.target == 1 && frame.balls.count > 15 &&
            (1...15).allSatisfy { frame.balls[$0].on && frame.balls[$0].p == initialRack[$0].p }
    }

    static func targets(_ frame: Frame, free: Int? = nil) -> [Int] {
        targetChoices(frame, free: free).map(\.id)
    }

    static func targetChoices(_ frame: Frame, free: Int? = nil) -> [TargetChoice] {
        guard frame.winner == nil, let cue = frame.balls.first, cue.on else { return [] }
        let live = frame.balls.dropFirst().filter(\.on)
        if let free, frame.freeBallAvailable, (16...21).contains(free),
           let ball = live.first(where: { $0.id == free && $0.value != frame.target }) {
            let access = contacts(cue.p, ball, live)
            return [TargetChoice(id: free, pocket: nil, score: 0, centreVisible: access.centre)]
        }
        let opening = breakOff(frame)
        var best: [Int: (pocket: Int, ease: Double)] = [:]
        if !opening {
            for route in Opponent.openPots(frame) {
                if let old = best[route.id], old.ease >= route.ease { continue }
                best[route.id] = (route.pocket, route.ease)
            }
        }
        var choices: [TargetChoice] = []
        for ball in live where frame.target == 0 ? (2...7).contains(ball.value) : ball.value == frame.target {
            let access = contacts(cue.p, ball, live)
            let ease: Double
            if opening && ball.id == 15 {
                ease = 2
            } else if let pot = best[ball.id] {
                // A few comparable colours can be virtually routine. Give
                // value a small say only after evaluating the actual shot.
                let value = frame.target == 0 ? Double(ball.value - 2) * 0.006 : 0
                ease = max(0.001, pot.ease + value - (access.centre ? 0 : 0.09))
            } else {
                // No reliable direct pot. Start with a reachable safety,
                // then targets with an edge visible, then fully hidden balls.
                let category = access.centre ? -1.0 : access.edges > 0 ? -2.0 : -3.0
                let distance = (ball.p - cue.p).len
                ease = category + Double(access.edges) * 0.026 - 0.085 * distance
            }
            choices.append(TargetChoice(id: ball.id, pocket: best[ball.id]?.pocket,
                                        score: ease, centreVisible: access.centre))
        }
        return choices.sorted { $0.score == $1.score ? $0.id < $1.id : $0.score > $1.score }
    }

    /// For the safety fallback, check the path of the white's centre up to
    /// first contact, not through the object ball. An adjacent red beyond the
    /// impact point cannot block this path. These samples only rank fallback
    /// targets; the referee uses its own exact snooker and full-hit tests.
    private static func contacts(_ cue: V, _ ball: Ball, _ live: [Ball]) -> (centre: Bool, edges: Int) {
        let delta = ball.p - cue
        let length = delta.len
        guard length > Table.d + 1e-6 else { return (false, 0) }
        let axis = delta / length
        func clear(_ edge: Double) -> Bool {
            let sine = edge * Table.d / length
            let cosine = sqrt(1 - sine * sine)
            let direction = axis * cosine + axis.perp * sine
            let run = length * cosine - Table.d * sqrt(1 - edge * edge)
            for other in live where other.id != ball.id {
                let p = other.p - cue
                let along = clamp(p.dot(direction), 0, run)
                if (p - direction * along).len2 < Table.d * Table.d - 1e-12 { return false }
            }
            return true
        }
        var edges = 0
        for edge in [-0.99, -0.80, -0.55, -0.28, 0.28, 0.55, 0.80, 0.99] where clear(edge) {
            edges += 1
        }
        return (clear(0), edges)
    }
}
