import Foundation

/// Standalone with Sources/Core/*.swift. Add Sources/Game/*.swift and
/// -D GAME_CLOCK for integration with the tournament clock. No user saves.
@main
struct SpecialRulesTests {
    private static var checked = 0
    private static func check(_ pass: @autoclosure () -> Bool, _ description: String,
                              line: Int = #line) {
        if !pass() { print("Special event regression at \(line): \(description)"); exit(1) }
        checked += 1
    }

    @discardableResult
    private static func strike(_ f: inout Frame, _ first: [Int], _ pots: [Int] = [],
                               rails: [Int] = [], nominated: Int? = nil,
                               free: Int? = nil, jaw: Int? = nil) -> Ruling {
        var balls = f.balls
        for id in pots { balls[id].on = false }
        let report = StrokeReport(first:first,potted:pots,pockets:pots.map { _ in 4 },
                                  rails:rails,blueJawPocket:jaw)
        return f.apply(report, balls:balls, nominated:nominated, freeBall:free)
    }

    private static func resume(_ frame: Frame) throws -> Frame {
        let raw = try JSONEncoder().encode(frame)
        let restored = try JSONDecoder().decode(Frame.self, from:raw)
        check(restored == frame && restored.specialStateValid,"save and resume")
        return restored
    }

    private static func rack() throws {
        var ordinary = Frame()
        check(ordinary.special == nil && ordinary.specialStateValid && ordinary.balls.count == 22,
              "ordinary rack unchanged")
        let old = try JSONEncoder().encode(ordinary)
        let data = try JSONSerialization.jsonObject(with:old) as! [String:Any]
        check(data["special"] == nil && data["shootout"] == nil,"legacy keys optional")
        let normal = try resume(ordinary)
        ordinary.shotTimeout()
        ordinary.finishClock()
        check(normal == ordinary,"special callbacks have no effect in normal play")
        var f = Frame(special:.gold)
        check(f.balls.count == 23 && f.goldOn && f.remaining == 147 && f.maximumLive,
              "gold is a separate ball, not eight extra points")
        check(f.balls[22].p == V(0,-Table.l+Table.r) && Table.names[8] == "金球","bottom cushion")
        f.balls[0].p = V(0,Table.baulk-0.12)
        var sim = Physics(balls:f.balls,shot:Shot(yaw:.pi,power:0.30))
        sim.finish()
        check(sim.report.first == [22] && sim.report.rails.contains(22),"real collision with frozen gold")
        let hit = f.apply(sim.report,balls:sim.balls)
        check(hit.penalty == 4 && f.goldOn && f.scores == [0,4],"early first contact")
        check(f.balls[22].p != Table.spot(8),"gold keeps its new position")
        var early = Frame(special:.gold)
        let foul = strike(&early,[1],[22])
        check(foul.penalty == 4 && early.goldOn && early.balls[22].p == Table.spot(8),
              "illegal pot re-spots gold while maximum still available")
        strike(&early,[1])
        check(early.goldOn,"a safety before the first red keeps gold")
        strike(&early,[2],[2])
        check(!Opponent.pots(balls:early.balls,target:0).contains { $0.ball == 22 },
              "gold not a playable colour")
        var cannotNominate = early
        let illegal = strike(&cannotNominate,[22],[22],nominated:22)
        check(illegal.penalty == 7 && illegal.points == 0 && !cannotNominate.goldOn,
              "cannot call gold as a colour")
        strike(&early,[20],[20])
        check(!early.goldOn && early.balls.count == 23 && early.run == 7 && early.specialStateValid,
              "red pink removes gold, indices stay stable")
        var pair = Frame(special:.gold)
        strike(&pair,[1,2],[1,2])
        check(!pair.goldOn && pair.specialStateValid,"double red ends maximum")
        var missed = Frame(special:.gold)
        strike(&missed,[1],[1])
        let before = missed
        let penalty = strike(&missed,[],nominated:21)
        check(penalty.miss && !missed.goldOn,"unfinished visit removes gold")
        check(missed.requestReplay(from:before,restore:true) && !missed.goldOn && missed.specialStateValid,
              "restoring after a miss cannot restore the break")
        var free = Frame(special:.gold)
        free.inHand = false
        free.balls[0].p = V(0,-0.15)
        strike(&free,[19])
        check(free.freeBallAvailable && free.goldOn && free.specialStateValid,
              "free ball can still be declined")
        var declined = free
        strike(&declined,[1],[1])
        check(declined.goldOn && declined.maximumLive,"natural red preserves a normal maximum")
        let moved = V(0.36,-1.52)
        var after = free.balls
        after[19].on = false
        after[22].p = moved
        let score = free.apply(StrokeReport(first:[19],potted:[19],pockets:[3]),balls:after,freeBall:19)
        check(score.points == 1 && free.goldOn && !free.maximumLive && free.balls[22].p == moved,
              "the break uses a free ball, but another visit can still start with all 15 reds")
        free = try resume(free)

        var change = free
        strike(&change,[19])
        check(change.turn != free.turn && change.remaining == 147 && change.maximumLive &&
              change.goldOn && change.balls[22].p == moved,"missed colour leaves a fresh maximum")
        change = try resume(change)
        for red in 1...15 {
            strike(&change,[red],[red])
            strike(&change,[21],[21])
        }
        for colour in 16...21 { strike(&change,[colour],[colour]) }
        check(change.run == 147 && change.target == 8 && change.balls[22].p == moved,
              "next visit earns the attempt from the actual gold position")
        _ = try resume(change)

        var continued = free
        strike(&continued,[21],[21])
        check(continued.run == 8 && !continued.maximumLive && continued.goldOn,
              "a free-ball pair leaves all 15 natural reds")
        continued = try resume(continued)
        strike(&continued,[1],[1])
        check(continued.run == 9 && !continued.maximumLive && !continued.goldOn,
              "taking the first physical red in this same visit ends the opportunity")
        strike(&continued,[19])
        check(!continued.goldOn && continued.remaining == 139,"no fresh maximum with only 14 reds")
        _ = try resume(continued)

        var replaced = free
        let foulOnRed = strike(&replaced,[1],[1],nominated:19)
        check(foulOnRed.miss && !replaced.goldOn,"red down on the foul removes gold")
        var playedFromHere = replaced
        check(playedFromHere.requestReplay(from:free,restore:false) && !playedFromHere.goldOn,
              "playing again from the new position keeps only 14 reds")
        _ = try resume(playedFromHere)
        check(replaced.requestReplay(from:free,restore:true) && replaced.goldOn &&
              replaced.run == 0 && replaced.target == 0 && replaced.balls[22].p == moved,
              "restoring the 15th red restores the gold at its previous location, not the break")
        replaced = try resume(replaced)
        var unpaired = replaced
        strike(&unpaired,[19],[19])
        check(unpaired.goldOn && !unpaired.maximumLive,"a replayed opening colour leaves 15 reds")
        strike(&unpaired,[1],[1])
        check(!unpaired.goldOn,"the extra colour disqualifies this visit")
        strike(&unpaired,[16],[16])
        check(unpaired.run+unpaired.remaining == 147 && !unpaired.maximumLive && !unpaired.goldOn,
              "an opening blue plus red-yellow cannot revive an apparent maximum")
        _ = try resume(unpaired)
        strike(&replaced,[19])
        check(replaced.goldOn && replaced.maximumLive,"fresh maximum after a replacement and handover")
        _ = try resume(replaced)
    }

    private static func goldenMaximum() throws {
        var f = Frame(first:1,special:.gold)
        for id in 1...15 {
            strike(&f,[id],[id])
            check(f.target == 0 && f.goldOn && f.maximumLive,"red \(id)")
            strike(&f,[21],[21])
            check(f.run == 8*id && f.goldOn && f.specialStateValid,"black \(id)")
        }
        for id in 16...21 {
            check(f.maximumLive && f.goldOn && f.winner == nil,"ordered colour \(id)")
            if id == 21 {
                var finalBlack = f
                finalBlack.balls[0].p = V(-0.4,0.7)
                let finish = Opponent.decision(frame:finalBlack,skill:0.95,style:.position,seed:243,
                    profile:PlayerProfile(aggression:0.18,position:0.74,black:0.82,scoring:0.86,maximums:13))
                check(finish.insight?.intended.ball == 21 && finish.insight?.next?.ball == 22,
                      "last black plans a leave for gold")
                var black = Physics(balls:finalBlack.balls,shot:finish.insight!.intended.shot)
                black.finish()
                finalBlack.apply(black.report,balls:black.balls)
                var gold = Physics(balls:finalBlack.balls,shot:finish.insight!.next!.shot)
                gold.finish()
                finalBlack.apply(gold.report,balls:gold.balls)
                check(finalBlack.run == 167,"both strokes in the intended finish are viable")
            }
            strike(&f,[id],[id])
        }
        check(f.target == 8 && f.high == [0,147] && f.run == 147 && f.remaining == 20 &&
              f.winner == nil && f.goldOn && !f.maximumLive,"one attempt after the black")
        f = try resume(f)
        var miss = f
        strike(&miss,[22])
        check(miss.winner == 1 && miss.high == [0,147] && !miss.goldOn,"miss preserves ordinary 147")
        check(strike(&miss,[22],[22]).points == 0,"no second attempt")
        var scratch = f
        let foul = strike(&scratch,[22],[22,0])
        check(foul.penalty == 4 && foul.points == 0 && scratch.winner == 1 && scratch.balls[0].on,
              "in-off cannot complete a gold maximum")
        let profile = PlayerProfile(scoring:0.9,maximums:12)
        for white in [V(0,1),V(0.3,-1.4),V(-0.7,-1.5)] {
            var game = f
            game.balls[0].p = white
            let decision = Opponent.decision(frame:game,skill:0.96,style:.safety,seed:9,profile:profile)
            let plan = decision.insight!.intended
            check(plan.ball == 22 && plan.pocket != nil && !decision.seeksCover,"gold AI chooses a pot")
            if white.x == 0 {
                check(Opponent.banks(balls:game.balls,target:8).first == plan,
                      "straight-on frozen gold has a verified double hint")
            }
            var sim = Physics(balls:game.balls,shot:plan.shot)
            sim.finish()
            let rank = game.apply(sim.report,balls:sim.balls)
            check(sim.report.pockets.first == plan.pocket && rank.points == 20,
                  "physical intended \(plan.tactic) gold pot")
            check(game.run == 167 && game.high == [0,167] && game.scores == [0,167] &&
                  game.winner == 1 && !game.goldOn && game.remaining == 0,"golden maximum")
            _ = try resume(game)
        }
    }

    private static func fastRules() throws {
        for target in 1...7 {
            var timeout = Frame(special:.shootout)
            timeout.target = target
            if target > 1 {
                for id in 1..<(14+target) { timeout.balls[id].on = false }
            }
            var rail = timeout
            let timeFoul = timeout.shotTimeout()
            let railFoul = strike(&rail,[target == 1 ? 1 : 14+target])
            check(timeFoul.penalty == max(5,target) && timeout.scores[1] == max(5,target),
                  "ordered time foul on \(target)")
            check(railFoul.penalty == timeFoul.penalty,"cushion rule value on \(target)")
            check(target == 7 ? timeout.winner == 1 : timeout.handAnywhere,"timeout turn on \(target)")
            if target > 1 {
                var called = Frame(special:.shootout)
                strike(&called,[1],[1])
                check(called.shotTimeout(nominated:14+target).penalty == max(5,target),
                      "time foul on nominated \(target)")
            }
        }
        var f = Frame(special:.shootout)
        check(!f.handAnywhere && !f.place(V(0.2,0.3)),"opening placement limited to D")
        let opening = f
        let foul = strike(&f,[1])
        check(foul.penalty == 5 && f.scores == [0,5] && f.inHand && f.handAnywhere,
              "no cushion or pocket is a five point foul")
        check(!f.requestReplay(from:opening,restore:false) && !f.requestReplay(from:opening,restore:true),
              "no play-again option")
        check(f.place(V(0.3,0.4)) && !f.place(Table.spot(5)) && !f.place(V(Table.w,0.3))
              && !f.place(V(.nan,0)) && !f.place(V(Table.w-Table.r,Table.l-Table.r)),
              "whole-table placement rejects occupied, off-table and pocket positions")
        f = try resume(f)
        let safety = strike(&f,[2],rails:[0])
        check(safety.penalty == 0 && !f.inHand && !f.handAnywhere,"a legal safety")
        let escape = f.apply(StrokeReport(first:[1],rails:[0],railsBeforeContact:1),balls:f.balls)
        check(escape.penalty == 0,"the escape cushion counts under shootout §17")
        let miss = strike(&f,[],rails:[0])
        check(!miss.miss && miss.penalty == 4 && f.handAnywhere,"ordinary foul with a cushion")
        let scratch = strike(&f,[1],[0])
        check(scratch.penalty == 4 && f.handAnywhere && f.balls[0].on,"in-off with hand")
        let red = strike(&f,[1],[1])
        check(red.points == 1 && red.penalty == 0 && f.target == 0,"no rail needed on a pot")
        let timeout = f.shotTimeout(nominated:21)
        check(timeout.penalty == 7 && f.target == 1 && f.run == 0 && f.handAnywhere,
              "timeout on black")
        let saved = try resume(f)
        let note = f.shotTimeout()
        check(note.penalty == 5 && f.handAnywhere && saved.balls.dropFirst() == f.balls.dropFirst(),
              "timeout never moves objects")
        f.finishClock()
        check(f.winner != nil && !f.inHand && !f.handAnywhere && !f.blueDecider,
              "leader wins on the buzzer")
        let final = f
        f.shotTimeout()
        f.finishClock()
        check(f == final,"clock callbacks are idempotent at match end")

        var attack = Frame(special:.shootout)
        for id in 2...15 { attack.balls[id].on = false }
        attack.balls[1].p = V(0.34,0.07)
        attack.shotTimeout()
        let pick = Opponent.plan(frame:attack,skill:0.95,style:.position,seed:11,
                                 profile:PlayerProfile(scoring:0.82))
        check(attack.handAnywhere && pick.cuePlacement != nil,"AI uses ball in hand")
        check(!Frame.insideD(pick.cuePlacement!) && attack.place(pick.cuePlacement!),
              "AI places white outside D legally")
        var shot = Physics(balls:attack.balls,shot:pick.shot)
        shot.finish()
        let pot = attack.apply(shot.report,balls:shot.balls)
        check(pot.points == 1 && !attack.handAnywhere,"actual AI delivery after foul")

        var enclosed = Frame(special:.shootout)
        for id in 2...15 { enclosed.balls[id].on = false }
        enclosed.balls[1].p = .zero
        for id in 16...21 { enclosed.balls[id].p = V.dir(Double(id-16)*Double.pi/3)*0.075 }
        enclosed.shotTimeout()
        check(enclosed.handAnywhere && enclosed.isSnookered() && enclosed.freeBallAvailable,
              "exceptional free ball when no legal placement can reach the red")
        enclosed.balls[16].p = Table.spot(2)
        enclosed.shotTimeout()
        check(enclosed.handAnywhere && !enclosed.isSnookered() && !enclosed.freeBallAvailable,
              "a single legal channel is enough to withdraw the free ball")

        var black = Frame(special:.shootout)
        for id in 1...20 { black.balls[id].on = false }
        black.target = 7
        black.inHand = false
        black.scores = [7,0]
        var tied = black
        tied.scores = [0,7]
        strike(&tied,[21],[21])
        check(tied.blueDecider && !tied.tieBreak && tied.winner == nil,"tied black starts blue shootout")
        let timeFoul = black.shotTimeout()
        check(timeFoul.penalty == 7 && black.blueDecider && black.specialStateValid,"tied final time foul")

        var late = Frame(special:.shootout)
        strike(&late,[1],[1])
        late.finishClock()
        check(late.scores == [1,0] && late.winner == 0,"in-flight pot counted before expiry")
    }

    private static func buzzerBeater() throws {
        // Pink to the middle for a tie, or a harder black for a win. Use
        // identical seed, ability, table and normal delivery in both cases.
        var f = Frame(first:1,special:.shootout)
        for id in 1...15 { f.balls[id].on = false }
        f.target = 0
        f.inHand = false
        f.balls[0].p = V(-0.15,1.0)
        f.scores = [7,1]
        f.run = 1
        f.high = f.scores
        let profile = PlayerProfile(aggression:0.1,position:0.54,black:0.22,scoring:0.91,maximums:2)
        func play(_ seconds: Double) -> Plan {
            Opponent.decision(frame:f, skill:0.96, style:.safety, seed:0,
                              profile:profile, secondsLeft:seconds).plan
        }
        let early = play(300), last = play(1)
        check(early.ball == 20 && early.tactic == .middle,"open middle pink with time for the colours")
        check(last.ball == 21 && last.tactic == .direct,"with one second left choose the winning black")
        var sim = Physics(balls:f.balls,shot:last.shot)
        sim.finish()
        check(sim.report.time > 1 && sim.report.potted == [21],"physical black settles after the buzzer")
        #if GAME_CLOCK
        let index = CareerCircuit.calendar.firstIndex { $0.rule == .shootOut }!
        let m = Match(.circuit,Rival("对手",0.96,.safety),0,seed:0,eventIndex:index)
        check(m.clock != nil && m.clock!.allowance == 15,"15 s at opening")
        let _ = m.clock?.roll(300)
        check(m.clock!.allowance == 10,"10 s with five minutes left")
        let _ = m.clock?.roll(299)
        m.frame = f
        let saved = try JSONEncoder().encode(m)
        let game = try JSONDecoder().decode(Match.self,from:saved)
        check(game.clock?.seconds == 1 && game.timed,"restore last second")
        let delay = game.opponentTime
        check(delay > 0 && delay < 1 && game.spendTime(delay) == nil,"opponent rushes the last stroke")
        let stroke = Stroke(shot:last.shot,nominated:21,tactic:last.tactic)
        game.resolve(sim,stroke)
        check(game.clock?.seconds == 0 && game.frame.scores == [7,8] && game.frame.winner == 1,
              "allow the last shot to settle, then compare")
        check(game.frames == [0,1] && game.done && game.stats[1].scores == 1,"count the frame once")
        #else
        f.apply(sim.report,balls:sim.balls,nominated:21)
        f.finishClock()
        check(f.scores == [7,8] && f.winner == 1,"last legal strike wins")
        #endif
    }

    private static func decider() throws {
        var f = Frame(first:1,special:.shootout)
        f.scores = [21,21]
        f.high = [13,17]
        f.finishClock()
        check(f.blueDecider && f.turn == 1 && f.target == 5 && f.remaining == 0 &&
              !f.handAnywhere && !f.place(V(0.3,0.4)) && f.place(Table.cue),
              "blue on its spot, cue inside the D")
        let start = f
        let neutral = Opponent.decision(frame:f,skill:0.93,style:.safety,seed:12)
        check(neutral.insight?.intended.ball == 19,"a neutral player can demonstrate the blue")
        f.finishClock()
        f.shotTimeout()
        check(start == f,"no countdown during blue decider")
        strike(&f,[19],[19],rails:[19])
        check(f.bluePots == [0,0] && f.blueAttempts == [0,1] && f.winner == nil,
              "a banked blue does not count")
        strike(&f,[19],[19],rails:[19],jaw:3)
        check(f.bluePots == [0,0] && f.blueAttempts == [1,1],"other pocket jaw invalid")
        strike(&f,[19],[19],rails:[19],jaw:4)
        check(f.bluePots == [0,1] && f.winner == nil,"the attempted pocket jaw is legal")
        f = try resume(f)
        strike(&f,[19],[19])
        check(f.bluePots == [1,1] && f.winner == nil,"a tied pair continues")
        strike(&f,[19],[19,0])
        check(f.bluePots == [1,1] && f.winner == nil,"scratch is no goal")
        strike(&f,[19],[19])
        check(f.bluePots == [2,1] && f.blueAttempts == [3,3] && f.winner == 0 &&
              f.scores == [21,21] && f.high == [13,17],"decides only after an equal number of attempts")
        _ = try resume(f)
        for seed in UInt64(1)...6 {
            var game = start
            let p = Opponent.decision(frame:game,skill:0.85,style:.safety,seed:seed,
                                      profile:PlayerProfile(scoring:0.8))
            if let pos = p.plan.cuePlacement { check(game.place(pos),"AI cue inside D") }
            let plan = p.insight!.intended
            var sim = Physics(balls:game.balls,shot:plan.shot)
            sim.finish()
            check(plan.ball == 19 && plan.tactic == .direct && sim.report.directBlue && !p.seeksCover,
                  "blue shootout has no safety option")
            game.apply(sim.report,balls:sim.balls)
            check(game.bluePots == [0,1],"actual simulated blue counts")
        }
    }

    private static func validation() throws {
        var ordinary = Frame()
        ordinary.target = 8
        check(!ordinary.specialStateValid,"gold mode required")
        var gold = Frame(special:.gold)
        gold.balls[22].on = false
        check(!gold.specialStateValid,"gold missing while available")
        gold.balls.removeLast()
        check(!gold.specialStateValid,"missing slot")
        var decider = Frame(special:.shootout)
        decider.finishClock()
        let bytes = try JSONEncoder().encode(decider)
        var obj = try JSONSerialization.jsonObject(with:bytes) as! [String:Any]
        var state = obj["shootout"] as! [String:Any]
        for invalid in [[],[-1,0],[0,1],[1,3],[Int.max,0]] {
            state["attempts"] = invalid
            obj["shootout"] = state
            let data = try JSONSerialization.data(withJSONObject:obj)
            let broken = try JSONDecoder().decode(Frame.self,from:data)
            check(!broken.specialStateValid,"reject invalid blue attempts")
        }
    }

    static func main() throws {
        try rack()
        try goldenMaximum()
        try fastRules()
        try buzzerBeater()
        try decider()
        try validation()
        print("Special events: \(checked) checks passed.")
    }
}
