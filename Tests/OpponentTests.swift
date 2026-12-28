import Foundation

// Build against Sources/Core/*.swift with swiftc -O -whole-module-optimization.
// A fixed-seed exhibition uses the real referee and exactly the same strikes as
// gameplay. Attacks, follow-up scoring and safety outcomes have separate bases.
// Reproduce all self-play groups with "125 career", or play successive levels
// head-to-head using "200 duel". "1 0.72 bank trace" prints a frame stroke by
// stroke. BAIZE_SEED overrides the first seed, all later seeds are consecutive.
// The club-level reference *follow* is each scoring shot followed by another
// scoring shot in the same visit. It does not measure potting accuracy.
// https://www.mysnookerstats.com/positional-play-improvement/
// https://www.mysnookerstats.com/why-mysnookerstats/ (rating bands)
private typealias Profile = (skill: Double, style: Style)
private let ladder: [Profile] = [
    (0.15,.balanced), (0.34,.balanced), (0.49,.position), (0.60,.long),
    (0.72,.bank), (0.84,.safety), (0.94,.middle)
]
private struct Rate {
    var n = 0
    var hits = 0
    mutating func add(_ b: Bool) { n += 1; if b { hits += 1 } }
    var percent: Double { 100 * Double(hits) / Double(max(1, n)) }
    var label: String { n == 0 ? "—" : String(format: "%4.1f", percent) + "%(\(hits)/\(n))" }
}

// All .safety strokes count in each relevant denominator, including fouls,
// flukes and losing the frame. A cushion escape is tallied separately.
// A player who needed penalties is removed from the preceding layout buckets.
private struct Defence {
    var safe = Rate(), hook = Rate(), foul = Rate()
    mutating func record(_ contained: Bool, _ screened: Bool, _ penalty: Bool) {
        safe.add(contained)
        hook.add(screened)
        foul.add(penalty)
    }
    var summary: String { "no-simple-pot \(safe.label), hook \(hook.label), foul \(foul.label)" }
}

private struct Stats {
    var frames = 0, stalls = 0, shots = 0, high = 0, maxShots = 0
    var attack = Rate(), direct = Rate(), middle = Rate(), bank = Rate(), long = Rate()
    var safety = Rate(), hook = Rate(), escape = Rate(), foul = Rate(), follow = Rate()
    var seconds = 0.0, latency = 0.0, worst = 0.0
    var guestWins = Rate()
    var coloursFresh = Rate(), coloursContinue = Rate(), coloursAttack = Rate()
    var lateNeeds = Rate()
    var fullyHidden = Rate(), partial = Rate(), keptSafe = Rate(), noDirect = Rate()
    var stages = [Defence](repeating: Defence(), count: 8)
    var attackingCover = Defence(), returning = Defence()

    // Safety is judged by the resulting layout, not by the opponent's skill.
    // Simple = legal direct pot, cut ≤ about 49°, both legs short, unobstructed.
    // A snooker is recorded separately using the actual referee's two-edge test.

    mutating func play(_ home: Profile, seed: UInt64, trace: Bool = false, guest: Profile? = nil) {
        var f = Frame(first: guest == nil ? 0 : frames % 2, seed: seed)
        var count = 0
        frames += 1
        while f.winner == nil && count < 220 {
            if let winner = f.blackChoice { f.chooseBlack(winner) }
            let player = f.turn
            let key = (seed &* 2147483647) &+ UInt64(count)
            let t = Date.timeIntervalSinceReferenceDate
            let profile = player == 1 ? (guest ?? home) : home
            let needs = f.scores[1-f.turn] > f.scores[f.turn] + f.remaining
            let reds = f.balls.reduce(0) { $0 + ($1.on && $1.value == 1 ? 1 : 0) }
            let phase = needs ? 3 : (reds >= 7 ? 0 : (reds > 0 ? 1 : 2))
            let decision = Opponent.decision(frame: f, skill: profile.skill, style: profile.style, seed: key)
            let p = decision.plan
            precondition(!decision.seeksCover || p.tactic == .safety)
            if let location = p.cuePlacement { precondition(f.place(location)) }
            if let free = p.freeBall {
                precondition(f.freeBallAvailable && free == p.ball && Table.value(free) != f.target)
            }
            let elapsed = Date.timeIntervalSinceReferenceDate - t
            latency += elapsed
            worst = max(worst, elapsed)
            let legal = f.target == 0 ? Table.value(p.ball) > 1 : f.target == Table.value(p.ball)
            precondition(f.balls[p.ball].on && (legal || p.freeBall == p.ball))
            precondition((0...1).contains(p.shot.power) && p.shot.yaw.isFinite && p.shot.spin.len <= 1.00001)
            let snooker = !f.inHand && !f.freeBallAvailable && f.isSnookered()
            let blocked = snooker && !f.hasDirectContact(fullOnly:false)
            #if RECORD_HIDDEN_LAYOUTS
            if blocked {
                let file = "fixtures/\(profile.style.rawValue)-\(seed)-\(count).json"
                try! JSONEncoder().encode(f).write(to:URL(fileURLWithPath:file))
            }
            #endif
            let range = (f.balls[p.ball].p - f.balls[0].p).len
            let previous = f.run > 0
            let target = f.target
            var sim = Physics(balls: f.balls, shot: p.shot)
            sim.finish()
            precondition(sim.settled && sim.report.time < 60)
            seconds += sim.report.time
            let r = f.apply(sim.report, balls: sim.balls, nominated: target == 0 ? p.ball : nil, freeBall: p.freeBall)
            if trace {
                print(count, player, p.tactic.rawValue, "ball", p.ball, "pocket", p.pocket ?? -1,
                      "on",target, "first",sim.report.first, "potted",sim.report.potted, "run",f.run,
                      "scores",f.scores, r.message)
            }
            let hit = r.points > 0
            foul.add(r.penalty > 0)
            if blocked {
                noDirect.add(r.penalty == 0)
                if r.penalty == 0 {keptSafe.add(hit || f.winner != nil || !Opponent.simplePot(f))}
            } else if snooker {partial.add(r.penalty == 0)}
            if previous { follow.add(hit) }
            if target >= 2 && !needs {
                if previous { coloursContinue.add(hit) } else { coloursFresh.add(hit) }
                if p.pocket != nil { coloursAttack.add(hit) }
            }

            if p.pocket != nil {
                attack.add(hit)
                if range >= Table.l { long.add(hit) }
                let called = sim.report.potted.firstIndex(of: p.ball).map {
                    sim.report.pockets[$0] == p.pocket
                } ?? false
                if p.tactic == .bank { bank.add(hit && called && sim.report.rails.contains(p.ball)) }
                else { direct.add(hit) }
                if p.tactic == .middle { middle.add(hit && called) }
            } else if p.tactic == .safety {
                let clean = r.penalty == 0 && !hit && f.winner == nil
                let contained = clean && !Opponent.simplePot(f)
                let hidden = clean && f.isSnookered()
                safety.add(contained)
                hook.add(hidden)
                fullyHidden.add(hidden && f.fullyBlocked)
                if needs { lateNeeds.add(hidden) }
                stages[2 * phase + (decision.seeksCover ? 1 : 0)].record(contained,hidden,r.penalty > 0)
                if decision.seeksCover { attackingCover.record(contained,hidden,r.penalty > 0) }
                else { returning.record(contained,hidden,r.penalty > 0) }
            } else { escape.add(r.penalty == 0) }
            count += 1
            shots += 1
            if f.turn != player && f.computerWouldConcede {
                f.concede(f.turn)
            }
        }
        if f.winner == nil { stalls += 1 }
        guestWins.add(f.winner == 1)
        maxShots = max(maxShots, count)
        high = max(high, f.high.max() ?? 0)
    }

    func summary(_ skill: Double, _ style: Style) {
        print("skill \(skill) \(style) · \(frames) frames · stalls \(stalls) · maxShots \(maxShots) · high \(high) · " +
              String(format: "%.1f shots/frame · %.1fs/stroke · %.2fms/plan · max %.2fms", Double(shots)/Double(frames),
                     seconds/Double(shots), 1000*latency/Double(shots), 1000*worst))
        print("    attacks", attack.label, "direct", direct.label, "long",long.label,"next",follow.label,
              "middle",middle.label, "bank", bank.label)
        print("    colours-new",coloursFresh.label,"continuing",coloursContinue.label,"attacks",coloursAttack.label,
              "snookers-needed",lateNeeds.label)
        print("    safe",safety.label, "hook",hook.label,"escape",escape.label,"fouls",foul.label)
        print("    completely hidden / safeties",fullyHidden.label,"clean first escapes:",noDirect.label,
              "contained / clean",keptSafe.label,"clean partial edges:",partial.label)
        precondition(fullyHidden.hits<=hook.hits && fullyHidden.n==hook.n && keptSafe.n==noDirect.hits)
        precondition(shots == attack.n + safety.n + escape.n)
        precondition(safety.n == returning.safe.n + attackingCover.safe.n)
        precondition(stages.reduce(0) { $0 + $1.hook.n } == safety.n)
        precondition(stages.reduce(0) { $0 + $1.hook.hits } == hook.hits)
        print("    overall | return", returning.summary, "| cover", attackingCover.summary)
        for (i,label) in ["7–15 reds","1–6 reds","colours","penalties"].enumerated() {
            let ordinary = stages[i*2], screened = stages[i*2+1]
            print("   ",label, "| return",ordinary.summary,"| cover",screened.summary)
        }
        fflush(stdout)
    }
}

@main private struct OpponentTests {
    private static func table(_ layout: [Int: V], target: Int = 1) -> Frame {
        var f = Frame()
        f.inHand = false
        f.target = target
        for i in f.balls.indices {
            f.balls[i] = Ball(i, layout[i] ?? .zero, on: layout[i] != nil)
        }
        return f
    }

    private static func fixtures() {
        let line = table([0: V(-0.45, -0.84), 1: .zero])
        let straight = Opponent.pots(balls: line.balls, target: 1)
        let bank = Opponent.banks(balls: line.balls, target: 1)
        precondition(!straight.isEmpty && !bank.isEmpty, "Expected direct and bank options")
        for plan in straight + bank {
            var shot = Physics(balls: line.balls, shot: plan.shot)
            shot.finish()
            precondition(shot.report.potted == [1] && shot.report.pockets.first == plan.pocket)
            if plan.tactic == .bank { precondition(shot.report.rails.contains(1)) }
        }

        let stuck = table([0: V(0,-0.45), 1: V(0,1.05), 19: V(0,0.3)])
        precondition(stuck.isSnookered())
        let kick = Opponent.plan(frame: stuck, skill: 0.94, style: .safety, seed: 412)
        precondition(kick.tactic == .escape)
        var escape = Physics(balls: stuck.balls, shot: kick.shot)
        escape.finish()
        precondition(escape.report.rails.first == 0 && escape.report.first == [1], "Hit through cushion")

        var free = table([0: V(0,-0.75), 1: V(0,0.75), 16: V(0.41355,-0.4125), 19: .zero])
        free.apply(StrokeReport(), balls: free.balls)
        precondition(free.freeBallAvailable)
        let nom = Opponent.plan(frame: free, skill: 0.95, style: .middle, seed: 831)
        precondition(nom.freeBall == 16 && nom.ball == 16)
        var freeShot = Physics(balls: free.balls, shot: nom.shot)
        freeShot.finish()
        let r = free.apply(freeShot.report, balls: freeShot.balls, freeBall: nom.freeBall)
        precondition(r.points == 1 && free.balls[16].on && free.target == 0)

        var touching = table([0: .zero, 1: V(Table.d,0)])
        let away = Opponent.plan(frame: touching, skill: 0.7, style: .balanced, seed: 12)
        precondition(away.shot.direction.x < 0)
        var awayShot = Physics(balls: touching.balls, shot: away.shot)
        awayShot.finish()
        let awayResult = touching.apply(awayShot.report, balls: awayShot.balls)
        precondition(awayResult.penalty == 0)

        var behind = table([0: V(0,-0.6), 20: V(0.35,-0.3), 21: V(0,0.6)], target: 6)
        behind.scores = [0,14]
        let safe = Opponent.decision(frame: behind, skill: 0.84, style: .safety, seed: 21)
        precondition(safe.plan.tactic == .safety && safe.seeksCover)
        var last = table([0: V(0,-0.6),21: V(0,0.6)], target:7)
        last.scores = [0,7]
        let final = Opponent.decision(frame:last,skill:0.84,style:.safety,seed:21)
        precondition(!final.seeksCover, "No colour left to hide behind")

        var inHand = table([0:Table.cue, 1: V(0.44,-0.45)])
        inHand.inHand = true
        let chosen = Opponent.plan(frame: inHand, skill: 0.82, style: .position, seed: 771)
        precondition(chosen == Opponent.plan(frame: inHand, skill: 0.82, style: .position, seed: 771))
        precondition(chosen.cuePlacement != nil && inHand.place(chosen.cuePlacement!))
        print("✓ Physical hints, escape, free ball, touching ball, trailing score, D placement and seeded replay")
    }

    static func main() {
        fixtures()
        let args = CommandLine.arguments.dropFirst()
        let n = max(1, Int(args.first ?? "2") ?? 2)
        let duel = args.contains("duel")
        let seed = ProcessInfo.processInfo.environment["BAIZE_SEED"].flatMap { UInt64($0) } ?? (duel ? 1847 : 147)
        let trace = args.contains("trace")
        if duel {
            for (home, guest) in zip(ladder, ladder.dropFirst()) {
                var stats = Stats()
                for i in 0..<n {
                    stats.play(home, seed: seed &+ UInt64(i), trace: trace, guest: guest)
                }
                print("\(home) → \(guest) · higher tier wins \(stats.guestWins.label) · stalls \(stats.stalls)")
                fflush(stdout)
                precondition(stats.stalls == 0)
                if n >= 200 { precondition(stats.guestWins.percent > 50) }
            }
            return
        }
        let style = args.compactMap { Style(rawValue: $0) }.first ?? .balanced
        var levels = args.dropFirst().compactMap { Double($0) }
        if levels.isEmpty { levels = [0.10,0.35,0.60,0.82,0.98] }
        let controls: [Profile] = [(0.72,.balanced), (0.84,.balanced), (0.94,.balanced)]
        let profiles: [Profile] = args.contains("career") ? ladder + controls : levels.map { ($0, style) }
        for profile in profiles {
            var stats = Stats()
            for i in 0..<n { stats.play(profile, seed: seed &+ UInt64(i), trace: trace) }
            stats.summary(profile.skill,profile.style)
            precondition(stats.stalls == 0)
        }
    }
}
