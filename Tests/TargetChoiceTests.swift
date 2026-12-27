import Foundation

@main struct TargetChoiceTests {
    static func main() {
        var checks = 0
        func check(_ condition: Bool, _ message: String, _ line: Int = #line) {
            if !condition { fatalError("Line \(line): " + message) }
            checks += 1
        }
        func position(_ cue: V, _ objects: [Int: V], target: Int = 1) -> Frame {
            var f = Frame()
            f.inHand = false
            f.target = target
            for i in f.balls.indices { f.balls[i].on = false }
            f.balls[0] = Ball(0, cue)
            for (id,p) in objects { f.balls[id] = Ball(id, p) }
            return f
        }
        func recommend(_ f: Frame, _ id: Int, _ pocket: Int?, _ reason: String, _ line: Int = #line) {
            let initial = f
            let options = Coach.targetChoices(f)
            check(options.first?.id == id && options.first?.pocket == pocket, reason + " \(options)", line)
            check(options.map(\.id) == Coach.targets(f), "Tab follows the same order")
            check(Set(options.map(\.id)).count == options.count, "one entry per ball")
            check(options.allSatisfy { $0.score.isFinite }, "finite scores")
            check(f == initial && Coach.targetChoices(f) == options, "repeatable, no changes to frame")
        }
        // A centre strike along +y crosses a ball offset by x at this
        // analytic contact point. Cue speed must never move the ghost.
        for x in [0.0,0.033,-0.033,0.049] {
            let cut=position(V(0,-0.65),[1:V(x,0)])
            let expected=V(0,-sqrt(Table.d*Table.d-x*x))
            for power in [0.30,0.45,0.65,0.80,0.95] {
                let preview=Prediction(balls:cut.balls,shot:Shot(yaw:0,power:power))
                check(preview.first==1 && preview.ghost.map{($0-expected).len<1e-7}==true,
                      "contact marker stays at impact for offset \(x), power \(power)")
            }
        }
        let match = Match(.ranking, Career().opponent, 0, seed: 147)
        let opening = match.frame
        recommend(opening, 15, nil, "keep the break-off on the outside red")
        let wing = opening.balls[15].p - opening.balls[0].p
        check(Coach.aim(match) == Shot(yaw: wing.yaw + asin(0.43 * Table.d / wing.len), power: 0.56),
              "the opening stroke keeps its own pace and angle")
        let straight = Match(.practice, Career().opponent, 0, drill: .straight)
        let trial = Prediction(balls: straight.frame.balls, shot: Coach.aim(straight))
        check(trial.pot == 5, "preserve the introductory one-key shot")
        let safety = Match(.practice, Career().opponent, 0, drill: .safety)
        check(Coach.aim(safety) == Coach.opener(safety.frame.balls), "preserve guided safety")

        // Resolve two actual strokes. The white moves past the black after
        // the red, then returns towards red 2 as the blue is re-spotted.
        let visit = Match(.ranking, Career().opponent, 0, seed: 147)
        visit.frame = position(V(0.30,0), [1:V(0.60,0), 2:V(-0.17,0.22), 3:V(-0.80,1.704),
                                          19:.zero, 21:V(0.65,0.10)])
        func play(_ shot: Shot) {
            var sim = Physics(balls: visit.frame.balls, shot: shot)
            sim.finish()
            visit.resolve(sim, Stroke(shot: shot))
        }
        play(Shot(yaw: .pi/2, power: 0.23))
        check(visit.frame.run == 1 && formerChoice(visit.frame) == 21, "closer black after red")
        recommend(visit.frame, 19, 2, "new view favours blue to the left middle")
        play(Shot(yaw: -.pi/2, power: 0.31))
        check(visit.frame.run == 6 && visit.frame.balls[19].on, "blue re-spotted")
        check(formerChoice(visit.frame) == 2, "closer red after blue")
        recommend(visit.frame, 3, 4, "new view favours the corner hanger")

        // The black is closer and scores more, but the blue has an open middle.
        var blue = position(V(-0.43,0.019), [19:.zero, 21:V(-0.42,0.12)], target: 0)
        recommend(blue, 19, 3, "open blue over a harder black")
        check(Coach.targets(blue) == [19,21], "both colours remain available")
        blue.balls[1] = Ball(1,V(0.55,0.005))
        recommend(blue, 21, 4, "blocked path between blue and pocket")
        blue.target = 5
        check(Coach.targets(blue) == [19], "never skip a required clearance colour")
        let tied = position(.zero, [16:V(-0.45,0),21:V(0.45,0)], target: 0)
        recommend(tied, 21, 3, "high value separates equivalent shots")
        let twin = position(.zero, [1:V(-0.45,0),2:V(0.45,0)])
        check(Coach.targets(twin) == [1,2], "stable order for equal reds")

        var reds = position(V(-0.12,0.08), [1:V(-0.12,0.17),2:V(0.76,0.018)])
        recommend(reds, 2, 3, "middle hanger over the nearest red")
        match.frame = reds
        let shot = Coach.aim(match)
        let centre = (reds.balls[2].p - reds.balls[0].p).yaw
        check(shot.yaw == centre && shot.spin == .zero, "centre view, no shot solution")
        check(shot == Coach.aim(match, preferred: 2), "same result with precomputed target")
        match.draft = Shot(yaw: 2.432, power: 0.47, spin: V(0.22,-0.30))
        check(Coach.aim(match, preferred: 1) == match.draft, "resume preserves the player's own aim")
        match.draft = nil
        reds.balls[21] = Ball(21,V(0.30,0.02))
        recommend(reds, 1, 4, "obstruction between cue and contact point")
        reds.balls[21] = Ball(21,V(-0.15,0.22))
        recommend(reds, 2, 3, "near red in a cluster")
        let corner = position(V(0,0.08), [1:V(-0.12,0.17), 2:V(0.835,1.737)])
        recommend(corner, 2, 5, "corner hanger despite the long white-ball run")
        let lip = position(V(0.4,0), [1:V(0.4,0.25), 2:V(0.857,0)])
        recommend(lip, 2, 3, "a hanger that needs a drag shot to avoid following in")

        // With no direct pot, prefer an open contact or a visible edge to
        // blindly pointing at the closest hidden object.
        let hidden = position(.zero, [1:V(0,-0.30),2:V(0,0.80),21:V(0,-0.12),
                                      16:V(0.50,1.33),17:V(-0.50,1.33)])
        recommend(hidden, 2, nil, "prefer a playable safety")
        let edge = position(.zero, [1:V(0,-0.30),2:V(0,1.745),21:V(0,-0.12),20:V(0.043,0.50)])
        recommend(edge, 2, nil, "part of the far red is still visible")
        check(Coach.targetChoices(edge).allSatisfy { !$0.centreVisible }, "neither centre can be struck")
        let beyond = position(.zero, [1:V(0,0.50), 21:V(0.048,0.472)])
        check(Coach.targetChoices(beyond).first?.centreVisible == true, "stop at first contact")
        let touching = position(.zero, [1:V(0,Table.d)])
        match.frame = touching
        check(Coach.aim(match).direction.y < 0, "play away from a touching red")
        var free = position(.zero, [1:V(0,0.90),21:V(0,0.22)])
        free.apply(StrokeReport(first:[21]), balls: free.balls)
        check(free.freeBallAvailable && Coach.targets(free, free: 21) == [21], "respect free ball")
        check(Coach.targets(free) == [1], "no automatic nomination")

        var inHand = position(Table.cue, [15:V(0.31,1.08)])
        inHand.inHand = true
        match.frame = inHand
        check(Coach.aim(match).yaw == (inHand.balls[15].p - Table.cue).yaw,
              "a white returned to the D is not another opening")
        inHand.concede(0)
        check(Coach.targetChoices(inHand).isEmpty, "no further targets after a completed frame")
        print("Target choice · \(checks) checks")
        if let count = CommandLine.arguments.dropFirst().first.flatMap(Int.init), count > 0 {
            compare(count)
        }
    }

    // Reproduce 1.2.2's distance/value heuristic in the comparison only.
    static func formerChoice(_ frame: Frame) -> Int {
        let origin = frame.balls[0].p
        var best: (id: Int, distance: Double)?
        for ball in frame.balls where ball.on && ball.id > 0 &&
            (frame.target == 0 ? ball.value > 1 : ball.value == frame.target) {
            let d = ball.p - origin
            var cost = d.len - Double(ball.value) * 0.045
            for other in frame.balls where other.on && other.id > 0 && other.id != ball.id {
                let v = other.p - origin
                if v.dot(d) > 0 && v.dot(d) < d.len2 && abs(v.dot(d.unit.perp)) < Table.d - 0.00002 {
                    cost += 4
                    break
                }
            }
            if cost < (best?.distance ?? .infinity) { best = (ball.id, cost) }
        }
        return best!.id
    }

    /// Synthetic open layouts, alternating colours and reds. Report absence of
    /// a validated route separately from tolerance on comparable playable shots.
    /// Equal-and-opposite errors are fixed probes, not a player accuracy model.
    static func compare(_ count: Int) {
        var state: UInt64 = 147
        func unit() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / 9007199254740992
        }
        func sample(_ target: Int) -> Frame {
            var f = Frame()
            f.inHand = false
            f.target = target
            for i in f.balls.indices { f.balls[i].on = false }
            let reds = Int(unit() * 15) + 1
            for i in f.balls.indices where i <= reds || i >= 16 {
                var p: V
                repeat {
                    p = V((unit()*2-1) * (Table.w-Table.r), (unit()*2-1) * (Table.l-Table.r))
                } while f.balls.contains { $0.on && ($0.p-p).len < Table.d+0.0001 } ||
                    Table.pockets.contains { ($0-p).len < 0.066 }
                f.balls[i] = Ball(i,p)
            }
            return f
        }
        let angles = [-0.18,-0.10,-0.05,0.05,0.10,0.18]
        func made(_ plan: Plan, _ f: Frame) -> Int {
            var successes = 0
            for angle in angles {
                var shot = plan.shot
                shot.yaw += angle * .pi / 180
                var sim = Physics(balls: f.balls, shot: shot)
                sim.finish()
                guard let slot = sim.report.potted.firstIndex(of: plan.ball),
                      sim.report.pockets[slot] == plan.pocket else { continue }
                var after = f
                let ruling = after.apply(sim.report, balls: sim.balls,
                                         nominated: f.target == 0 ? plan.ball : nil, direction: shot.direction)
                if ruling.points > 0 { successes += 1 }
            }
            return successes
        }
        var changed = 0, formerNone = 0, currentNone = 0
        var probes = 0, formerMade = 0, currentMade = 0
        var elapsed = [Double]()
        for i in 0..<count {
            let f = sample(i % 2)
            let start = DispatchTime.now().uptimeNanoseconds
            let choices = Coach.targetChoices(f)
            elapsed.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
            let old = formerChoice(f), current = choices[0]
            if current.pocket == nil { currentNone += 1 }
            if choices.first(where: { $0.id == old })?.pocket == nil { formerNone += 1 }
            precondition(current.pocket != nil || choices.allSatisfy { $0.pocket == nil })
            guard old != current.id else { continue }
            changed += 1
            // A separate practice planner supplies both reference shots.
            let plans = Opponent.pots(balls: f.balls, target: f.target)
            guard let a = plans.first(where: { $0.ball == old }),
                  let b = plans.first(where: { $0.ball == current.id }) else { continue }
            probes += angles.count
            formerMade += made(a, f)
            currentMade += made(b, f)
        }
        elapsed.sort()
        print("Target choice · \(count) layouts, changed \(changed), no verified route \(formerNone) → \(currentNone)")
        print("Different choices, both with practice shots · ±0.05/0.10/0.18° · \(formerMade) → \(currentMade) of \(probes)")
        print(String(format: "Selection median %.2f ms, p95 %.2f ms", elapsed[count/2], elapsed[95*count/100]))
        if count >= 500 {
            precondition(currentNone < formerNone && currentMade > formerMade)
        }
    }
}
