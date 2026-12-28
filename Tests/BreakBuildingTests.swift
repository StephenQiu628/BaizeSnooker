import Foundation

// swiftc -O -whole-module-optimization Sources/Core/*.swift Sources/Game/*.swift Tests/BreakBuildingTests.swift -o /private/tmp/breaks
// /private/tmp/breaks 64 all    |   BAIZE_SEED=20260418 BAIZE_SKILL=0.84 /private/tmp/breaks 64 2 7
// /private/tmp/breaks first 734   # Both players choose their strokes from the break-off
// Without "first" the count applies to EACH stratum per player. With "first"
// it is the total number of frames across the roster. Extra arguments = pro IDs.
// Same break-offs, frame seeds and stroke sequence for all players. More than
// 64 trials reuse layouts with fresh match seeds. These deliberately selected
// chances are not the distribution of openings, frames or visits on tour.

// First 64 qualifying legal, scoreless break-offs by increasing index under
// v1.3.0. Keep them fixed even when selection, styles and execution change.
// A neutral openPots best route met the simple geometry below (ease > .72)
// or ran at least half a table to the red and >= .44 m to the pocket (ease
// > .20 and <= .51, no simple alternative). No CPU shot outcomes were screened.
// On these long-shot boards any attacking choice counts, including a double.
// Packed/spread = >=11 / <=7 reds within .215 m of the original pack centre.
private let packIDs = [
    135, 316, 370, 588, 631, 659, 846, 887, 969, 1134, 1691, 1729, 1775, 1825, 1841, 2222,
    2361, 2387, 2403, 2456, 2534, 2575, 2579, 2659, 2762, 2933, 2987, 3082, 3137, 3218, 3367, 3476,
    3584, 3663, 3709, 3725, 3731, 3799, 3912, 3968, 4110, 4141, 4202, 4239, 4275, 4444, 4714, 4728,
    4918, 4990, 5001, 5002, 5139, 5217, 5251, 5299, 5363, 5439, 5710, 5722, 5865, 6090, 6173, 6295
]
private let spreadIDs = [
    86, 232, 329, 708, 1162, 1366, 1504, 1638, 1735, 1747, 2007, 2267, 2648, 2670, 2728, 2769,
    2995, 3328, 3503, 3872, 4119, 4595, 4610, 4848, 5018, 5137, 5154, 5244, 5613, 5625, 5943, 6157,
    6244, 7021, 7138, 7150, 7155, 7303, 7577, 7626, 7682, 7932, 8097, 8546, 8663, 9459, 9755, 9923,
    9976, 10003, 10030, 10132, 10518, 11062, 11108, 11380, 11402, 11705, 12043, 12708, 12946, 13184, 13189, 13733
]
private let longIDs = [
    3, 5, 12, 22, 25, 27, 28, 35, 39, 46, 51, 52, 62, 63, 64, 65,
    77, 90, 92, 95, 107, 109, 119, 125, 126, 131, 143, 145, 149, 154, 158, 166,
    170, 172, 175, 178, 186, 189, 190, 197, 199, 211, 214, 223, 224, 246, 250, 251,
    267, 268, 269, 271, 273, 280, 282, 295, 308, 309, 311, 323, 324, 325, 328, 335
]

private func simple(_ f: Frame, _ id: Int, _ pocket: Int) -> Bool {
    let toRed = f.balls[id].p - f.balls[0].p
    let toBag = Table.pockets[pocket] - f.balls[id].p
    return toRed.len <= 1 && toBag.len <= 1.20 && toRed.unit.dot(toBag.unit) >= 0.82
}

private struct Layout {
    let id: Int, cue: V, shot: Shot, result: Physics

    init(_ id: Int) {
        self.id = id
        (cue,shot) = TacticsLesson.breakOff(id)
        var f = Frame()
        guard shot.spin.len <= 1, f.place(cue) else { preconditionFailure("Invalid break-off") }
        var sim = Physics(balls:f.balls,shot:shot)
        sim.finish()
        precondition(sim.settled && sim.report.potted.isEmpty)
        let ruling = f.apply(sim.report,balls:sim.balls,direction:shot.direction)
        precondition(ruling.penalty == 0 && f.turn == 1 && f.remaining == 147)
        if longIDs.contains(id) {
            precondition(!Opponent.simplePot(f))
        } else {
            let pack = f.balls[1...15].filter { ($0.p - V(0,1.04)).len < 0.215 }.count
            precondition(packIDs.contains(id) ? pack >= 11 : pack <= 7)
            precondition(Opponent.pots(balls:f.balls,target:1).contains { simple(f,$0.ball,$0.pocket!) })
        }
        result = sim
    }
}

private struct Visit {
    var attack = false, short = false, scored = false, called = false
    var safety = false, contained = false, foul = false
    var points = 0, colour = 0, over = false, shots = 0, pairs = 0
}

@discardableResult private func deliver(_ m: Match, _ rival: Rival) -> Plan {
    let profile = Pro.byID(rival.proID!)!.profile
    let pick = Opponent.decision(frame:m.frame,skill:rival.skill,style:rival.style,seed:m.sequence,profile:profile)
    let p = pick.plan
    if let intent=pick.insight {
        precondition(intent.intended.ball==p.ball && intent.intended.pocket==p.pocket &&
            intent.intended.tactic==p.tactic && intent.intended.cuePlacement==p.cuePlacement)
        if intent.goal == .maximum {precondition(m.frame.maximumLive && (profile.maximums ?? 0)>0)}
    }
    if let cue = p.cuePlacement, !m.frame.place(cue) { preconditionFailure("Invalid cue position") }
    var sim = Physics(balls:m.frame.balls,shot:p.shot)
    sim.finish()
    precondition(sim.settled && (0...1).contains(p.shot.power) && p.shot.spin.len <= 1.000001)
    let stroke = Stroke(shot:p.shot,nominated:m.frame.target == 0 ? p.ball:nil,
                        freeBall:p.freeBall,tactic:p.tactic,
                        choice:ShotChoice(id:p.ball,pocket:p.pocket,seeksCover:pick.seeksCover))
    m.resolve(sim,stroke)
    return p
}

private func beyondPoints(_ frame: Frame, scorer: Int) -> Bool {
    frame.winner == scorer || (frame.winner == nil && frame.scores[scorer] - frame.scores[1-scorer] > frame.remaining)
}

private func play(_ layout: Layout, _ rival: Rival, seed: UInt64, firstOnly: Bool) -> Visit {
    let m = Match(.exhibition,rival,0,seed:seed)
    guard m.frame.place(layout.cue) else { preconditionFailure("Invalid break-off") }
    m.resolve(layout.result,Stroke(shot:layout.shot))
    precondition(m.cpuTurn && m.frame.scores == [0,0] && m.frame.run == 0 && m.frame.target == 1)
    var v = Visit(), scores = [Int]()
    while m.cpuTurn {
        precondition(v.shots < 36)
        let p = deliver(m,rival)
        let h = m.memo!, r = h.ruling
        if v.shots == 0 {
            v.attack = p.pocket != nil
            v.safety = p.tactic == .safety
            v.foul = r.penalty > 0
            v.scored = r.points > 0
            v.contained = v.safety && !v.foul && !v.scored && !Opponent.simplePot(m.frame)
            if let pocket = p.pocket {
                v.short = p.tactic != .bank && simple(h.frame,p.ball,pocket)
                v.called = v.scored && h.report.potted.firstIndex(of:p.ball).map {
                    h.report.pockets[$0] == pocket && (p.tactic != .bank || h.report.rails.contains(p.ball))
                } == true
            }
        }
        if v.shots == 1 { v.colour = r.points }
        v.shots += 1
        v.points += r.points
        if r.points > 0 { scores.append(r.points) }
        precondition(m.frame.scores[1] == v.points && m.frame.high[1] == v.points && v.points <= 147)
        if firstOnly { return v }
    }
    // Measure the lead *after* any foul ending the visit, including the
    // opponent's free-ball allowance. A lead beyond points left can be lost.
    v.over = beyondPoints(m.frame,scorer:1)
    precondition(m.stats[1].centuries == (v.points >= 100 ? 1 : 0))
    // Count the uninterrupted red-black prefix, not later recovery runs.
    while v.pairs < 15 && 2*v.pairs + 1 < scores.count {
        guard scores[2*v.pairs] == 1 && scores[2*v.pairs+1] == 7 else { break }
        v.pairs += 1
    }
    if v.points == 147 {
        print("Verified maximum",rival.proID!,layout.id,seed)
        precondition(v.pairs == 15 && Array(scores.suffix(6)) == Array(2...7))
        precondition(m.frame.winner == 1 && v.shots == 36)
        print("147",rival.name,"break-off",layout.id,"match seed",seed)
    }
    return v
}

private func report(_ label: String, _ visits: [Visit]) {
    // Conversion starts at the called, direct, easy first red. A safety,
    // lucky pot, miss or more ambitious chosen starter never enters that set.
    let made = visits.filter { $0.short && $0.called }
    let total = made.reduce(0) { $0 + $1.points }
    let mean = made.isEmpty ? "-" : String(format:"%.1f",Double(total)/Double(made.count))
    let first = "attack \(visits.filter(\.attack).count)/\(visits.count) first-pot \(visits.filter(\.scored).count)"
    let start = "easy \(made.count)/\(visits.filter(\.short).count) colour \(made.filter{$0.colour>0}.count)"
    let finish = "50+ \(made.filter{$0.points>=50}.count) over \(made.filter(\.over).count) 100+ \(made.filter{$0.points>=100}.count)"
    let pairs = [1,5,10].map { n in String(made.filter{$0.pairs >= n}.count) }.joined(separator:"/")
    print(label,first,start,"RB1/5/10",pairs,finish,"147",made.filter{$0.points == 147}.count,
          "mean",mean,"high",made.map(\.points).max() ?? 0)
}

// Unscreened first scoring visit, inspired by Collingwood et al. (2023),
// doi:10.1016/j.ejor.2022.11.012. One observation per frame, whichever
// player scores first. Count the break only, never preceding foul points.
private struct FirstVisit {
    let player: Int, openingShot: Int, points: Int, over: Bool
}

private func opening(_ home: Rival, _ away: Rival, seed: UInt64) -> FirstVisit? {
    let m = Match(.exhibition,away,0,seed:seed)
    var start = 0, points = 0
    while m.frame.winner == nil && m.shotSerial < 220 {
        let striker = m.frame.turn
        deliver(m,striker == 0 ? home : away)
        let r = m.memo!.ruling
        if r.points > 0 {
            if start == 0 { start = m.shotSerial }
            points += r.points
            precondition(m.frame.high[striker] == points && points <= 155)
        }
        if start > 0 && (r.points == 0 || m.frame.winner != nil) {
            if points==147 { print("Maximum score in first visit",home.proID!,away.proID!,seed) }
            return FirstVisit(player:(striker == 0 ? home : away).proID!,openingShot:start,
                              points:points,over:beyondPoints(m.frame,scorer:striker))
        }
        // Match.resolve handles CPU replay requests. Mirror that decision
        // for the human seat when a second AI occupies it.
        if m.offeredReplay && home.skill >= 0.43 {
            let replace = r.miss && !m.frame.freeBallAvailable && !Opponent.simplePot(m.frame)
            if replace || Opponent.returnSnooker(m.frame) { _ = m.askAgain(restore:replace) }
        }
    }
    print("No completed visit",home.proID!,away.proID!,seed,"turns",m.shotSerial,"scores",m.frame.scores,
          "winner",m.frame.winner ?? -1,"final call",m.memo?.ruling.message ?? "")
    return nil
}

private func firstVisits(_ players: [Rival], count: Int, base: UInt64) {
    let n = players.count
    let first = (0..<count).compactMap { i -> FirstVisit? in
        let home = i % n, away = (home + 1 + (i/n) % max(1,n-1)) % n
        return opening(players[home],players[away],seed:base &+ UInt64(i) &* 0xd1342543de82ef95)
    }
    print("Frames",count,"without completed first scoring visit",count-first.count)
    func row(_ name: String, _ v: [FirstVisit]) {
        guard !v.isEmpty else { print(name,"n 0"); return }
        let mean = Double(v.reduce(0){$0+$1.points})/Double(v.count)
        let starter = Double(v.reduce(0){$0+$1.openingShot})/Double(v.count)
        print(name,"n",v.count,String(format:"first shot %.2f mean %.2f",starter,mean),
              "50+",v.filter{$0.points>=50}.count,"over",v.filter(\.over).count,
              "100+",v.filter{$0.points>=100}.count,"147",v.filter{$0.points==147}.count,"high",v.map(\.points).max()!)
    }
    for p in players { row(p.name,first.filter { $0.player == p.proID }) }
    row("Overall",first)
}

@main private struct BreakBuildingTests {
    static func main() {
        setbuf(stdout,nil)
        var args = Array(CommandLine.arguments.dropFirst())
        let first = args.first == "first"
        if first { args.removeFirst() }
        let count = args.first.flatMap(Int.init) ?? (first ? 64 : 4)
        let ids = args.contains("all") || (first && args.count <= 1) ? Pro.all.map(\.id) :
            (args.count > 1 ? args.dropFirst().map { Int($0) ?? 0 } : [2,7,12,16,5,32])
        guard count > 0, ids.allSatisfy({ Pro.byID($0) != nil }), Set(ids).count == ids.count else {
            print("Usage: breaks [first] count [all | distinct player IDs 1...32]")
            exit(64)
        }
        precondition(Physics.step == 1.0/240)
        let env = ProcessInfo.processInfo.environment
        let base = env["BAIZE_SEED"].flatMap(UInt64.init) ?? 20260418
        let skill = env["BAIZE_SKILL"].flatMap(Double.init)
        print("Break building · trials",count,"seed",base,"skill",skill.map{String($0)} ?? "exhibition")
        let players = ids.map { id -> Rival in
            var rival = Rival(Pro.byID(id)!)
            if let skill { precondition((0...1).contains(skill)); rival.skill = skill }
            return rival
        }
        if first { firstVisits(players,count:count,base:base); return }
        let boards = [packIDs,spreadIDs,longIDs].map { $0.prefix(count).map(Layout.init) }
        precondition(Set(boards.flatMap{$0.map(\.id)}).count == min(count,64)*3)
        for (id,rival) in zip(ids,players) {
            func sample(_ group: Int) -> [Visit] {
                let groupBoards = boards[group]
                return (0..<count).map { i in
                    let key = base &+ UInt64(3*i+group) &* 0xd1342543de82ef95
                    return play(groupBoards[i % groupBoards.count],rival,seed:key,firstOnly:group == 2)
                }
            }
            let pack = sample(0), spread = sample(1), hard = sample(2)
            let name = "\(id) \(rival.name)"
            report(name+" packed",pack)
            report(name+" spread",spread)
            report(name+" both",pack+spread)
            let attack = hard.filter(\.attack), safety = hard.filter(\.safety)
            print(name,"long attack \(attack.count)/\(count) called \(attack.filter(\.called).count)",
                  "safety \(safety.count) contained \(safety.filter(\.contained).count) foul \(hard.filter(\.foul).count)")
            fflush(stdout)
        }
    }
}
