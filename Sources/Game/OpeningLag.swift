import Foundation

/// WPBSA Shootout §10. The two whites are struck simultaneously on
/// parallel lanes. With no side or cut the lanes cannot interfere, so
/// each can use the same one-cue-ball solver as an ordinary shot.
struct OpeningLag: Codable, Equatable {
    static let starts = [V(-0.39,Table.baulk), V(0.39,Table.baulk)]
    static let sampleStep = Physics.step * 4
    let attempt: Int
    let powers: [Double]
    let automatic: Bool
    private let tracks: [Track]

    var paths: [[V]] { tracks.map(\.points) }
    var duration: Double { max(tracks[0].time,tracks[1].time) }
    var distances: [Double] { tracks.map(\.distance) }
    var legal: [Bool] { tracks.map(\.legal) }
    var winner: Int? {
        let a = tracks[0], b = tracks[1]
        if a.legal != b.legal { return a.legal ? 0 : 1 }
        // A dead heat within half a millimetre is played again.
        guard a.legal, abs(a.distance-b.distance) > 0.0005 else { return nil }
        return a.distance < b.distance ? 0 : 1
    }

    func positions(at seconds: Double) -> [V] {
        tracks.map { $0.position(at:seconds) }
    }

    /// Find the pace that just reaches the bottom cushion on the return.
    /// Recalibrates with cloth resistance, cushion rebound and table size.
    private static let referencePower: Double = {
        var lower = 0.0, upper = 1.0
        for _ in 0..<19 {
            let power = (lower+upper)/2
            var sim = Physics(balls:[Ball(0,starts[0])],shot:Shot(yaw:0,power:power))
            sim.finish()
            if sim.report.rails.count >= 2 { upper = power } else { lower = power }
        }
        return upper
    }()
    // An approachable starting value, leaving the last few centimetres
    // to the player's adjustment. Manual deliveries have no hidden error.
    static let suggestedPower = ((referencePower-0.007)*1000).rounded()/1000

    init(seed: UInt64, skill: Double, power: Double? = nil, attempt: Int = 1) {
        let round = clamp(attempt,1,1_000_000_000)
        let key = seed &+ UInt64(round) &* 0x9e3779b97f4a7c15
        func simulated(_ ability: Double, _ lane: UInt64) -> Double {
            let a = max(1e-12,Self.unit(key &+ lane))
            let b = Self.unit(key &+ lane &+ 1)
            let normal = sqrt(-2*log(a))*cos(2*Double.pi*b)
            // Game tuning, not measured tournament statistics. The player's
            // touch affects the strike, never the resulting ball position.
            let sigma = 0.003 + 0.015*(1-clamp(ability,0,1))
            return clamp(Self.referencePower + normal*sigma,0,1)
        }
        let home = power.map { $0.isFinite ? clamp($0,0,1) : Self.suggestedPower } ?? simulated(0.78,0)
        let away = simulated(skill.isFinite ? skill : 0.5,2)
        self.init(powers:[home,away],attempt:round,automatic:power == nil)
    }

    private static func unit(_ key: UInt64) -> Double {
        var x = key
        x = (x ^ (x >> 30)) &* 0xbf58476d1ce4e5b9
        x = (x ^ (x >> 27)) &* 0x94d049bb133111eb
        return Double((x ^ (x >> 31)) >> 11) / 9_007_199_254_740_992
    }

    private struct Track: Equatable {
        let points: [V]
        let time: Double
        let legal: Bool
        var distance: Double { points.last!.y + Table.l }

        init(start: V, power: Double) {
            var sim = Physics(balls:[Ball(0,start)],shot:Shot(yaw:0,power:power))
            var samples = [start]
            var ticks = 0, top = false, validRails = true
            while !sim.settled {
                sim.tick()
                ticks += 1
                for event in sim.events where event.kind == .rail {
                    if event.other == 3 { top = true }
                    else if event.other != 0 { validRails = false }
                }
                if ticks % 4 == 0 || sim.settled { samples.append(sim.balls[0].p) }
            }
            points = samples
            time = sim.report.time
            legal = top && validRails && sim.balls[0].on
        }

        func position(at seconds: Double) -> V {
            guard seconds > 0 else { return points[0] }
            if seconds >= time { return points.last! }
            let step = OpeningLag.sampleStep
            let i = min(Int(seconds/step),points.count-2)
            let start = Double(i)*step
            let fraction = clamp((seconds-start)/min(step,time-start),0,1)
            return points[i] + (points[i+1]-points[i])*fraction
        }
    }

    // Save only the two delivered powers. Rebuild both trajectories and
    // the winner without consuming another random draw on an interrupted lag.
    private enum CodingKeys: String, CodingKey { case powers, attempt, automatic }
    private init(powers: [Double], attempt: Int, automatic: Bool) {
        self.powers = powers
        self.attempt = attempt
        self.automatic = automatic
        tracks = (0...1).map { Track(start:Self.starts[$0],power:powers[$0]) }
    }
    private static func valid(_ powers: [Double], _ attempt: Int) -> Bool {
        (1...1_000_000_000).contains(attempt) && powers.count == 2 &&
            powers.allSatisfy { (0...1).contains($0) }
    }
    var valid: Bool { Self.valid(powers,attempt) }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy:CodingKeys.self)
        let powers = try box.decode([Double].self,forKey:.powers)
        let attempt = try box.decode(Int.self,forKey:.attempt)
        guard Self.valid(powers,attempt) else {
            throw DecodingError.dataCorruptedError(forKey:.powers,in:box,debugDescription:"Invalid lag")
        }
        self.init(powers:powers,attempt:attempt,automatic:try box.decode(Bool.self,forKey:.automatic))
    }
}
