import Foundation

// swiftc -O -whole-module-optimization Sources/Core/*.swift Tests/ShotDifficultyTests.swift -o /private/tmp/baize-shapes
// /private/tmp/baize-shapes 500 125
// Add "fixed", "clear" or "defence" to isolate a group and optional skill
// numbers after both sample counts to filter levels. Seed 9607 by default.
// Data here are simulation benchmarks, not estimates of tour performance.
// Follow-up play includes defensive shots; scoring per attack excludes them.
// Compare e.g. Collingwood et al., doi:10.1016/j.ejor.2022.11.012.
// First argument = trials per called shot, second = autonomous choices per layout.
// A fixed, verified, nominal route goes through the production delivery model
// with fresh stroke errors. Every trial counts even if the player would pass it.
// In the second sample a safety is a decision, not a missed attacking shot.
private typealias Profile = (Double, Style)
private let profiles: [Profile] = [
    (0.15, .balanced), (0.34, .balanced), (0.49, .position), (0.60, .long),
    (0.72, .bank), (0.84, .safety), (0.94, .middle)
]

private struct Count {
    var n = 0, hit = 0
    mutating func add(_ success: Bool) { n += 1; if success { hit += 1 } }
    var pct: Double { n == 0 ? 0 : 100 * Double(hit)/Double(n) }
    var label: String { n == 0 ? "—" : String(format:"%.1f%%(%d/%d)", pct, hit, n) }
}

private struct Fixture {
    let label: String
    let frame: Frame
    let ball: Int
    let pocket: Int?
    let bank: Bool
    init(_ label: String, _ frame: Frame, _ id: Int, _ pocket: Int?, bank: Bool = false) {
        self.label = label; self.frame = frame; self.ball = id; self.pocket = pocket; self.bank = bank
    }
    func suggestion() -> Plan? {
        let proposals = bank ? Opponent.banks(balls: frame.balls, target: frame.target) :
                               Opponent.pots(balls: frame.balls, target: frame.target)
        return proposals.first { $0.ball == ball && ($0.pocket == pocket || pocket == nil) }
    }
}

private func position(_ cue: V, _ balls: [Int:V], target: Int = 1, run: Int = 0) -> Frame {
    var f = Frame()
    f.inHand = false
    f.run = run
    f.scores = [run, run]
    f.target = target
    for i in f.balls.indices where i > 0 { f.balls[i] = Ball(i, balls[i] ?? .zero, on: balls[i] != nil) }
    f.balls[0] = Ball(0, cue)
    return f
}

private func colours(continuing: Bool) -> Frame {
    let yellow = Table.spot(2)
    let cue = yellow - (Table.pockets[1]-yellow).unit*0.47
    let layout = Dictionary(uniqueKeysWithValues: (2...7).map { ($0 + 14, Table.spot($0)) })
    return position(cue, layout, target: 2, run: continuing ? 22 : 0)
}

private let shots: [Fixture] = {
    let diag = V(1,1).unit, top = Table.pockets[5]
    let lip = top - diag * 0.135
    let short = top - diag * 0.49
    let common = V(0.45,1.02), long = V(0.51,1.06)
    let a = (top-common).unit
    let coloursOn: [Int:V] = [19: .zero, 20: Table.spot(6), 21: Table.spot(7)]
    let open: [Int:V] = [1: V(0.18,0)]
    return [
        Fixture("lip", position(lip - V(0.85,0.58).unit*0.65, [1:lip]), 1, 5),
        Fixture("lipLong", position(lip - V(0.49,0.87).unit*2.24,[1:lip]), 1, 5),
        Fixture("short", position(short - diag*0.42, [1:short]), 1, 5),
        Fixture("open", position(V(-0.50,0), open), 1, 3),
        Fixture("traffic", position(V(-0.50,0), [1:V(0.18,0),16:V(-0.10,0.053)]), 1, 3),
        Fixture("routine", position(common - a*0.53,[1:common]),1,5),
        Fixture("medCut", position(common - V(-0.2,0.98).unit*0.76,[1:common]),1,5),
        Fixture("rail", position(V(-0.588,1.55),[1:V(-0.06,1.740)]),1,5),
        Fixture("blue", position(V(-0.54,-0.08),[19:.zero,1:V(-0.6,0.9)],target:0,run:1),19,3),
        Fixture("blueClean", position(V(-0.54,-0.08),coloursOn,target:5,run:9),19,3),
        Fixture("blueRail", position(V(-0.845,-0.12),coloursOn,target:5,run:9),19,3),
        Fixture("blueThin", position(V(-0.45,-0.75),coloursOn,target:5,run:9),19,3),
        Fixture("long", position(long - (top-long).unit*2.51,[1:long]),1,5),
        Fixture("longCut", position(V(0.62,-1.23),[1:V(0.2,0.68)]),1,5),
        Fixture("double", position(V(-0.11,-0.72),[1:V(0.318,0.16)]),1,nil,bank:true),
        Fixture("yellow", colours(continuing:true),16,1)
    ]
}()

private func play(_ plan: Plan, frame: inout Frame) -> (Ruling, Bool) {
    if let p = plan.cuePlacement { precondition(frame.place(p)) }
    var sim = Physics(balls:frame.balls,shot:plan.shot)
    sim.finish()
    let r = frame.apply(sim.report, balls: sim.balls, nominated: frame.target == 0 ? plan.ball : nil,
                        freeBall: plan.freeBall)
    let called = sim.report.potted.firstIndex(of: plan.ball).map { sim.report.pockets[$0] == plan.pocket } ?? false
    let bank = plan.tactic != .bank || sim.report.rails.contains(plan.ball)
    return (r, called && bank && r.points > 0)
}

private func sweep(_ profile: Profile, n: Int, m: Int, seed: UInt64) {
    print("\nSkill", profile.0, profile.1, "· fixed called route | actual choice")
    var rates: [String:Double] = [:]
    for item in shots {
        guard let nominal = item.suggestion() else { preconditionFailure("No verified route for \(item.label)") }
        var fixed = Count(), chosen = Count(), attack = Count(), safe = Count(), fixedFoul = Count()
        for i in 0..<n {
            var f = item.frame
            let p = Opponent.attempt(nominal,frame:f,skill:profile.0,style:profile.1,seed:seed &+ UInt64(i))
            let (r,ok) = play(p, frame:&f)
            fixed.add(ok)
            fixedFoul.add(r.penalty > 0)
        }
        for i in 0..<m {
            var f = item.frame
            let p = Opponent.plan(frame:f,skill:profile.0,style:profile.1,seed:seed &+ 100000 &+ UInt64(i))
            let (_,ok) = play(p,frame:&f)
            safe.add(p.pocket == nil)
            if p.pocket != nil {attack.add(ok)}
            if p.pocket == nominal.pocket && p.ball == nominal.ball && p.tactic == nominal.tactic { chosen.add(ok) }
        }
        precondition(fixed.n == n && fixedFoul.n == n && safe.hit + attack.n == m)
        rates[item.label] = fixed.pct
        print(item.label, "fixed", fixed.label, "foul",fixedFoul.label,
              "| chosen",chosen.label,"all attacks",attack.label,"defend",safe.label)
    }
    if n >= 200 {
        precondition(rates["lip"]! >= 95 && rates["blue"]! >= 85)
        precondition(rates["blueThin"]! < rates["blueClean"]!)
        if profile.0 < 0.50 { precondition(rates["traffic"]! < rates["open"]!) }
        precondition(rates["long"]! < rates["routine"]!)
        precondition(rates["longCut"]! < rates["short"]!)
    }
    fflush(stdout)
}

private func clearance(_ profile: Profile, n: Int, seed: UInt64) {
    for isBreak in [false, true] {
        var whole = Count(), every = Count(), attempts = Count(), safe = Count(), stage = [Count](repeating: Count(),count:6)
        for i in 0..<n {
            var f = colours(continuing: isBreak)
            var made = 0
            for step in 0..<6 {
                let key = seed &+ UInt64(i * 31 + step)
                let p = Opponent.plan(frame:f,skill:profile.0,style:profile.1,seed:key)
                let (r,_) = play(p,frame:&f)
                let success = r.points == step + 2
                safe.add(p.pocket == nil)
                every.add(success)
                stage[step].add(success)
                if p.pocket != nil { attempts.add(success) }
                guard success, f.turn == 0 else { break }
                made += 1
            }
            whole.add(made == 6)
        }
        if n >= 100 {
            if profile.0 > 0.90 { precondition(whole.pct > 60) }
            if profile.0 < 0.20 { precondition(whole.pct < 50) }
            precondition(stage[0].pct > 78)
        }
        precondition(stage[0].n == n && stage[5].hit == whole.hit)
        precondition(attempts.n + safe.hit == every.n)
        print("clearance", profile.0, isBreak ? "continuing" : "new", "all six",whole.label,
              "shots",every.label,"attacks",attempts.label,"defend",safe.label,"by colour",stage.map(\.label))
        fflush(stdout)
    }
}

// Same table, same seeds, only the score changes. A legal scoring shot
// (including an accidental pot), in-off or foul cannot count as a snooker.
// A player trying to hide the white may fail even with ample cover.
private func defence(_ profile: Profile, n: Int, seed: UInt64) {
    var red = Frame()
    red.inHand = false
    for id in 2...15 { red.balls[id].on = false }
    red.balls[0] = Ball(0,V(0.33,-0.57))
    red.balls[1] = Ball(1,V(0.25,1.735))
    let pink = position(V(0,-0.6),[20:V(0.35,-0.3),21:V(0,0.6)],target:6)
    let brown = position(V(-0.25,0.45),[18:V(-0.815,0.55),19:.zero,20:V(-0.39,0.28),21:V(-0.12,0.88)],target:4)
    let black = position(V(-0.25,0.45),[21:V(-0.815,0.55)],target:7)
    for (name,frame) in [("one-red",red),("brown",brown),("pink",pink),("black",black)] {
        for trailing in [false,true] where frame.target != 7 || !trailing {
            var choices = Count(), caution = Count(), planned = Count(), hooks = Count(), fouls = Count()
            var attacks = 0, escapes = 0
            for i in 0..<n {
                var f = frame
                if trailing { f.scores[1] = f.remaining + 1 }
                let key = seed &+ UInt64(i)
                let d = Opponent.decision(frame:f,skill:profile.0,style:profile.1,seed:key)
                let (r,_) = play(d.plan,frame:&f)
                choices.add(d.plan.tactic == .safety)
                if d.plan.tactic == .escape { escapes += 1; continue }
                if d.plan.pocket != nil { attacks += 1; continue }
                let hidden = r.points == 0 && r.penalty == 0 && f.winner == nil && f.isSnookered()
                fouls.add(r.penalty > 0)
                hooks.add(hidden)
                if d.seeksCover { planned.add(hidden) } else { caution.add(hidden) }
            }
            precondition(choices.hit + attacks + escapes == n)
            precondition(hooks.n == planned.n + caution.n && hooks.n == choices.hit)
            if trailing { precondition(attacks == 0 && planned.n > 0) }
            if name == "pink" && n >= 100 {
                if trailing && profile.0 > 0.80 { precondition(hooks.pct > 45) }
                if !trailing { precondition(attacks > n * 9 / 10) }
            }
            if frame.target == 7 { precondition(planned.n == 0 && hooks.hit == 0) }
            print("defence",profile.0,name,trailing ? "penalties" : "tied",
                  "safeties",choices.label,"attacks",attacks,"escapes",escapes,
                  "hooks",hooks.label,"ordinary",caution.label,"planned",planned.label,"fouls",fouls.label)
            fflush(stdout)
        }
    }
}

@main private struct ShotDifficultyTests {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        let n = max(1,args.first.flatMap(Int.init) ?? 32)
        let m = max(1,args.dropFirst().first.flatMap(Int.init) ?? 8)
        let seed = ProcessInfo.processInfo.environment["BAIZE_SEED"].flatMap { UInt64($0) } ?? 9607
        let chosen = args.dropFirst(2).compactMap { Double($0) }
        for profile in profiles where chosen.isEmpty || chosen.contains(profile.0) {
            let all = !args.contains { ["fixed","clear","defence"].contains($0) }
            if all || args.contains("fixed") { sweep(profile,n:n,m:m,seed:seed) }
            if all || args.contains("clear") { clearance(profile,n:m,seed:seed &+ 200000) }
            if all || args.contains("defence") { defence(profile,n:m,seed:seed &+ 300000) }
        }
    }
}
