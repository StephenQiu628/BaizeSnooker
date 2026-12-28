import Foundation

// swiftc -O -whole-module-optimization Sources/Core/*.swift Sources/Game/*.swift Tests/PositionTests.swift -o /private/tmp/position
// /private/tmp/position 16 2 7 12 16    # games per pro, then pro IDs
// Sample the first 18 strokes from actual break-offs in self-play. The
// counterfactual branch never feeds the game, and never changes the target,
// pocket, aiming line, player, skill, frame seed or realized delivery errors.
// Both seats use the same named pro. A foul is played from the resulting
// position. Only paired, legal makes into the called pocket enter leave rates.

private struct Final {
    let after: Frame
    let called: Bool
    let axis: V

    init(_ before: Frame, _ p: Plan, direction: Bool = false) {
        var f = before
        if let cue = p.cuePlacement, !f.place(cue) { preconditionFailure("Illegal placement") }
        var sim = Physics(balls:f.balls,shot:p.shot)
        var roll = V.zero
        if direction {
            // Last direction of motion, including rebound and draw. Keep the
            // signed projection of the error distinct from its total length.
            while !sim.settled {
                let old = sim.balls[0].p
                sim.tick()
                let step = sim.balls[0].p - old
                if step.len2 > 1e-10 { roll = step.unit }
            }
        } else { sim.finish() }
        precondition(sim.settled)
        let r = f.apply(sim.report,balls:sim.balls,nominated:f.target == 0 ? p.ball:nil,
                        freeBall:p.freeBall,direction:p.shot.direction)
        called = r.points > 0 && sim.report.potted.firstIndex(of:p.ball).map {
            sim.report.pockets[$0] == p.pocket
        } == true
        after = f
        axis = roll
    }
}

// Opponent.pots chooses a verified centre strike where possible, otherwise
// a standard drag/follow option to make the current pot and avoid an in-off.
// No scoring or positional evaluation of the next shot enters this baseline.
private func ordinary(_ f: Frame, _ plan: Plan, _ delivered: Plan) -> (shot: Plan, centre: Bool)? {
    guard var base=plan.ordinaryPot(f) else {return nil}
    let plain = base.shot
    let speed = plain.speed * (delivered.shot.speed / plan.shot.speed)
    let tip = base.shot.spin + (delivered.shot.spin - plan.shot.spin)
    // Discard an unrepresentable pair rather than clipping only one arm.
    guard (0.14...6.10).contains(speed), tip.len <= 1 else { return nil }
    base.shot.yaw = delivered.shot.yaw
    base.shot.power = Shot.power(forSpeed:speed)
    base.shot.spin = tip
    precondition((base.shot.direction - delivered.shot.direction).len < 1e-10)
    precondition(abs(base.shot.speed / plain.speed - delivered.shot.speed / plan.shot.speed) < 1e-10)
    return (base,plain.spin == .zero)
}

private struct Leaves {
    // Both the easy-pot test and the direct-pot list use the production
    // physics-verified routes. No listed pot is not proof of impossibility.
    var easy = 0, noDirectPot = 0, defend = 0, escape = 0

    mutating func add(_ f: Frame, _ pro: Pro, _ seed: UInt64) -> Bool {
        let simple = Opponent.simplePot(f)
        if simple { easy += 1 }
        else if Opponent.pots(balls:f.balls,target:f.target).isEmpty { noDirectPot += 1 }
        let reply = Opponent.plan(frame:f,skill:pro.skill,style:pro.style,seed:seed,profile:pro.profile)
        if reply.tactic == .safety { defend += 1 }
        if reply.tactic == .escape { escape += 1 }
        return simple
    }

    var text: String { "easy \(easy) no-direct-pot \(noDirectPot) safety \(defend) escape \(escape)" }
}

private struct Pairs {
    var eligible = 0, paired = 0, centre = 0, masterIn = 0, standardIn = 0, both = 0, packed = 0
    var gained = 0, lost = 0, next = 0, retained = 0, unverified = 0
    var position = Leaves(), standard = Leaves()
    var error = 0.0, long = 0, short = 0, wayward = 0

    mutating func compare(_ f: Frame, _ pro: Pro, _ seed: UInt64, _ thought: MasterPlan,
                          _ delivered: Plan, _ actual: Final) {
        let plan = thought.intended
        guard plan.pocket != nil, plan.tactic != .bank, f.target <= 1, !f.inHand, !f.freeBallAvailable,
              f.balls[1...15].filter({$0.on}).count >= 2 else { return }
        precondition(plan.ball == delivered.ball && plan.pocket == delivered.pocket)
        eligible += 1
        guard let control = ordinary(f,plan,delivered) else { return }
        let alternate = Final(f,control.shot)
        paired += 1
        if control.centre { centre += 1 }
        if actual.called { masterIn += 1 }
        if alternate.called { standardIn += 1 }
        guard actual.called, alternate.called, actual.after.target == alternate.after.target else { return }
        precondition(actual.after.target == 1-f.target)
        both += 1
        if f.balls[1...15].filter({$0.on && ($0.p - V(0,1.04)).len < 0.215}).count >= 8 { packed += 1 }
        // Compare the next tactical decision with the same next stroke seed.
        let a = position.add(actual.after,pro,seed)
        let b = standard.add(alternate.after,pro,seed)
        if a && !b { gained += 1 }
        if b && !a { lost += 1 }
        let intended = Final(f,plan,direction:true)
        precondition(intended.called)
        let miss = actual.after.balls[0].p - intended.after.balls[0].p
        error += miss.len
        if miss.len > 2 * Table.d { wayward += 1 }
        if miss.dot(intended.axis) > Table.d { long += 1 }
        if miss.dot(intended.axis) < -Table.d { short += 1 }
        if let called = thought.next {
            if Final(intended.after,called).called {
                next += 1
                if Opponent.pots(balls:actual.after.balls,target:actual.after.target).contains(where:{
                    $0.ball == called.ball && $0.pocket == called.pocket
                }) { retained += 1 }
            } else { unverified += 1 }
        }
    }

    func report(_ label: String) {
        precondition(position.easy - standard.easy == gained - lost)
        precondition(both <= min(masterIn,standardIn) && max(masterIn,standardIn) <= paired)
        print(label,"matched \(paired)/\(eligible) centre \(centre) called master \(masterIn) ordinary \(standardIn) both \(both) packed \(packed)")
        print("  master",position.text,"| ordinary",standard.text,"| improved",gained,"lost",lost)
        let mean = both > 0 ? String(format:"%.1f",100 * error / Double(both)) : "-"
        print("  master cue error cm",mean,"over 2 diameters",wayward,"long/short >1 diameter \(long)/\(short)",
              "next pot still listed \(retained)/\(next) nominal unverified \(unverified)")
    }
}

@main private struct PositionTests {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        let count = max(1,args.first.flatMap(Int.init) ?? 2)
        let defaults = [2,7,12,16]
        let ids = args.count > 1 ? args.dropFirst().map { Int($0) ?? 0 } : defaults
        let pros = ids.compactMap(Pro.byID)
        guard pros.count == ids.count && Set(ids).count == ids.count else {
            print("Usage: position games-per-player [distinct player IDs 1...32]")
            exit(64)
        }
        let base = ProcessInfo.processInfo.environment["BAIZE_SEED"].flatMap(UInt64.init) ?? 20260418
        let step: UInt64 = 0x9e3779b97f4a7c15
        var red = Pairs(), colour = Pairs()
        for pro in pros {
            for i in 0..<count {
                var key = base &+ UInt64(i) &* 0xd1342543de82ef95
                var f = Frame(seed:key)
                for _ in 0..<18 {
                    if f.winner != nil { break }
                    let pick = Opponent.decision(frame:f,skill:pro.skill,style:pro.style,seed:key,profile:pro.profile)
                    let actual = Final(f,pick.plan)
                    key &+= step
                    guard let intent = pick.insight else { preconditionFailure("Missing master plan") }
                    if f.target == 1 { red.compare(f,pro,key,intent,pick.plan,actual) }
                    if f.target == 0 { colour.compare(f,pro,key,intent,pick.plan,actual) }
                    f = actual.after
                }
            }
        }
        print("Matched position tests",pros.map(\.short),"games each",count,"seed",base)
        red.report("red → colour")
        colour.report("colour → red")
        // Distribution checks only on the full fixed reference sample.
        if ids == defaults && count >= 16 && base == 20260418 {
            for group in [red,colour] {
                precondition(group.both >= 100 && group.packed > 0)
                precondition(group.gained > group.lost && group.wayward > 0 && group.next > 0)
            }
        }
    }
}
