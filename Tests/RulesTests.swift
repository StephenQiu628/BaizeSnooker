import Foundation

/// Standalone referee regression suite. Build with Sources/Core/*.swift.
/// Use -D GAME_PHYSICS and Physics.swift to exercise real collision reports too.
@main
struct RulesTests {
    private static var checked = 0
    private static func check(_ test: @autoclosure () -> Bool, _ label: String,
                              line: Int = #line) {
        if !test() { fatalError("Referee regression at \(line): \(label)") }
        checked += 1
    }

    private static func setup(_ positions: [Int: V], target: Int = 1,
                              seed: UInt64 = 0x147) -> Frame {
        var f = Frame(seed: seed)
        for i in f.balls.indices {
            if let p = positions[i] { f.balls[i] = Ball(i, p) }
            else { f.balls[i].on = i == 0 }
        }
        f.inHand = false
        f.target = target
        return f
    }

    @discardableResult private static func hit(_ f: inout Frame, _ first: [Int],
        _ potted: [Int] = [], nominated: Int? = nil, free: Int? = nil,
        rails: [Int] = [], after: [Int: V] = [:]) -> Ruling {
        var b = f.balls
        for id in potted { b[id].on = false }
        for (id, point) in after { b[id].p = point }
        let report = StrokeReport(first: first, potted: potted, rails: rails)
        return f.apply(report, balls: b, nominated: nominated, freeBall: free)
    }

    private static func placement() {
        var f = Frame(first: 1)
        check(f.balls.count == 22 && f.turn == 1 && f.remaining == 147, "initial rack")
        check(f.inHand && f.target == 1 && f.winner == nil, "initial state")
        check(!f.place(V(0, Table.baulk + 0.0001)), "no placement over line")
        check(!f.place(V(0, Table.baulk-Table.arc-0.0001)), "outside arc")
        check(!f.place(Table.spot(2)), "occupied spot")
        check(f.place(V(0, Table.baulk-Table.arc)), "exact boundary")
        check(!f.place(V(.nan, 0)), "non-finite point rejected")
        check(f.place(V(0.1, Table.baulk)), "baulk line placement")
        let safety = hit(&f, [1])
        check(safety.penalty == 0 && f.turn == 0 && f.run == 0 && f.scores == [0,0], "legal safety")
        check(!f.inHand && !f.place(Table.cue), "hand ends after stroke")
        let scratch = hit(&f, [1], [0], after: [2:Table.cue,3:V(-Table.cue.x,Table.cue.y)])
        check(scratch.penalty == 4 && f.inHand && f.scores == [0,4], "scratch")
        check(f.balls[0].on && Frame.insideD(f.balls[0].p), "scratch replaces cue automatically")
        check(!f.balls.contains { $0.on && $0.id > 0 && ($0.p - f.balls[0].p).len <= Table.d },
              "automatic placement avoids occupied preferred points")
        check(f.place(V(-0.1,Table.baulk)), "adjustable hand after scratch")
        check(f.apply(StrokeReport(), balls: []).points == 0 && f.inHand, "ignore malformed input")
    }

    private static func maximum() throws {
        var f = Frame()
        for red in 1...15 {
            let old = f.remaining
            check(f.maximumLive,"still on a maximum before pair \(red)")
            let a = hit(&f, [red], [red])
            check(a.points == 1 && f.turn == 0 && f.target == 0 && !f.balls[red].on, "red \(red)")
            check(f.remaining == old - 1, "colour bonus after red \(red)")
            let b = hit(&f, [21], [21])
            check(b.points == 7 && f.balls[21].on && f.balls[21].p == Table.spot(7), "black \(red)")
            check(f.remaining == old - 8 && f.run == red*8, "run after pair \(red)")
        }
        check(f.scores == [120,0] && f.remaining == 27 && f.target == 2, "all reds gone")
        for c in 2...7 {
            check(f.target == c && f.winner == nil, "leading striker may complete break at \(c)")
            let r = hit(&f, [c+14], [c+14])
            check(r.points == c && !f.balls[c+14].on, "colour stays down")
        }
        check(f.high == [147,0] && f.run == 147 && f.remaining == 0 && f.winner == 0, "147")
        let frozen = f
        f.concede(0)
        hit(&f, [])
        check(f == frozen, "end is final")
        let data = try JSONEncoder().encode(f)
        let restored = try JSONDecoder().decode(Frame.self, from: data)
        check(restored == frozen, "round-trip save")

        var bonus = Frame()
        bonus.inHand = false
        bonus.balls[0].p = V(0,-0.15)
        let foul = hit(&bonus, [19])
        check(foul.penalty == 5 && bonus.freeBallAvailable && bonus.remaining == 155,
              "full rack plus free ball")
        check(!bonus.maximumLive,"free ball is not a standard maximum")
        hit(&bonus, [19], [19], free:19)
        hit(&bonus, [21], [21])
        var apparent=bonus
        hit(&apparent,[1],[1]);hit(&apparent,[16],[16])
        hit(&apparent,[2],[2]);hit(&apparent,[18],[18])
        check(apparent.run+apparent.remaining==147 && !apparent.maximumLive,
              "147 points available after a free ball and lower colours is not a maximum")
        var doubled=Frame()
        hit(&doubled,[1],[1,2])
        check(!doubled.maximumLive,"two reds in one shot lose the maximum")
        for red in 1...15 { hit(&bonus, [red], [red]); hit(&bonus, [21], [21]) }
        for id in 16...21 { hit(&bonus, [id], [id]) }
        check(bonus.winner == 1 && bonus.run == 155 && bonus.high == [0,155] &&
              bonus.scores == [0,160], "free-ball 155 excludes foul from break")
    }

    private static func coloursAndFouls() {
        var f = Frame()
        check(hit(&f, [1,2], [1,2]).points == 2 && f.target == 0, "two reds at once")
        check(hit(&f, [21], [21], nominated: 21).points == 7 && f.run == 9, "double red plus one colour")
        let a = hit(&f, [1,3,18], [3,20])
        check(a.penalty == 6 && a.points == 0 && f.scores == [9,6], "highest penalty only")
        check(f.high == [9,0] && f.run == 0 && !f.balls[3].on && f.balls[20].on, "no red respot")
        let simultaneous = hit(&f, [4,21])
        check(simultaneous.penalty == 7 && simultaneous.miss, "simultaneous red and black")
        check(hit(&f, [5,6]).penalty == 0, "simultaneous reds fine")
        check(hit(&f, [20]).penalty == 6, "wrong first contact")
        check(hit(&f, []).penalty == 4, "no first contact")
        check(hit(&f, [4], [4,21]).penalty == 7, "wrong pot")
        check(hit(&f, [5], [5]).points == 1 && f.target == 0, "red before declared colour")
        check(hit(&f, [17], [17], nominated: 21).penalty == 7 && f.balls[17].on, "miss declared black")
        hit(&f, [6], [6])
        check(hit(&f, [7], [7]).penalty == 7 && !f.balls[7].on, "two red strokes without nomination")
        hit(&f, [8], [8])
        check(hit(&f, [16], [16,21]).penalty == 7 && f.balls[16].on && f.balls[21].on,
              "two different colours after red")
        hit(&f, [9], [9])
        check(hit(&f, [], nominated: 19).penalty == 5, "empty shot on nominated blue")
        hit(&f, [10], [10])
        check(hit(&f, [20], [0,20]).penalty == 6 && f.balls[20].on && f.inHand, "scratch on pink")
        hit(&f, [11], [11,12,13,14])
        hit(&f, [21])
        check(f.target == 1 && f.remaining == 35, "miss colour with red left")
        let finalRed = hit(&f, [15], [15,0])
        check(finalRed.penalty == 4 && f.target == 2 && f.remaining == 27, "foul on final red")
        let wrongClearance = hit(&f, [16], [16,19])
        check(wrongClearance.penalty == 5 && f.balls[16].on && f.balls[19].on && f.target == 2,
              "foul in ordered clearance")
        var end = setup([1:V(0.2,0.3),16:Table.spot(2),21:Table.spot(7)])
        hit(&end, [1], [1])
        hit(&end, [21])
        check(end.turn == 1 && end.target == 2 && end.remaining == 9, "legal miss after last red")
        var caution = setup([1:V(0.2,0.3),16:Table.spot(2),21:Table.spot(7)])
        hit(&caution, [1], [1])
        hit(&caution, [21], [0])
        check(caution.turn == 1 && caution.target == 2, "foul after last red")
    }

    private static func spotting() {
        var white = Frame()
        hit(&white, [1], [1])
        hit(&white, [21], [21], after: [0:Table.spot(7)])
        check(white.balls[21].p.y > Table.spot(7).y + Table.d, "white occupies black spot")
        var protect = Frame()
        hit(&protect, [1], [1,21,18], after:[0:Table.spot(7)])
        check(protect.balls[18].p == Table.spot(4) && protect.balls[21].p.y > Table.spot(7).y + Table.d,
              "reserve brown home before assigning black a fallback")
        var f = Frame()
        hit(&f, [1], [1])
        hit(&f, [18], [18], after: [2:Table.spot(4),21:V(-0.4,0.7),20:V(0.4,0.7)])
        check(f.balls[18].p == Table.spot(7), "own occupied, use highest vacant")
        var g = Frame()
        hit(&g, [1], [21,20], after: [2:Table.spot(7),3:Table.spot(6),19:V(-0.4,0.7),18:V(0.4,0.7)])
        check(g.balls[21].p == Table.spot(5) && g.balls[20].p == Table.spot(4), "highest colour first")
        var h = Frame()
        hit(&h, [1], [1])
        hit(&h, [19], [19], after: [2:Table.spot(5),3:Table.spot(5)+V(0,0.08)])
        let y = h.balls[19].p.y
        check(h.balls[19].p.x == 0 && y > Table.d+0.08 && y < Table.d+0.0801, "closest legal interval")
        check(!h.balls.contains { b in b.on && b.id != 19 && (b.p-h.balls[19].p).len <= Table.d },
              "colour never touches another")
        var k = Frame()
        var blockers = [Int:V]()
        for i in 1...5 { blockers[i] = Table.spot(7) + V(0, Double(i-1)*0.07) }
        hit(&k, [21], [21], after:blockers)
        check(k.balls[21].p.y < Table.spot(7).y - Table.d && k.balls[21].p.x == 0, "black fallback")
    }

    private static func decisionBlack() {
        let table = [0:V(-0.1,0),21:V(-0.2,0.9)]
        var f = setup(table, target: 7)
        f.scores = [52,59]
        hit(&f, [21], [21])
        check(f.scores == [59,59] && f.winner == nil && f.tieBreak && f.inHand, "black tie")
        check(f.balls[21].on && f.balls[21].p == Table.spot(7) && f.run == 0, "black respotted")
        check(f.blackChoice == f.turn && f.chooseBlack(1) && !f.chooseBlack(0) && f.turn == 1, "choose once")
        hit(&f, [21])
        check(f.winner == nil && f.turn == 0 && f.blackChoice == nil, "safety on re-black")
        hit(&f, [21], [21])
        check(f.winner == 0 && f.scores == [66,59], "golden black")
        var g = setup(table, target: 7)
        g.scores = [59,52]
        let r = hit(&g, [])
        check(r.penalty == 7 && !r.miss && g.tieBreak && g.scores == [59,59], "foul ties final black")
        let starter = g.turn
        hit(&g, [21], [21,0])
        check(g.winner == 1-starter && g.scores[1-starter] == 66, "foul ends re-black")
        var h = setup([20:Table.spot(6),21:Table.spot(7)], target:6)
        h.scores = [30,44]
        hit(&h, [20],[20])
        check(h.winner == 1, "non-striker >7 ahead")
        var k = setup([20:Table.spot(6),21:Table.spot(7)], target:6)
        k.scores = [30,43]
        hit(&k, [20],[20])
        check(k.winner == nil && k.target == 7, "exactly seven still playable")
        var drawn = Set<Int>()
        for seed in 0..<16 {
            var v = setup(table, target: 7, seed: UInt64(seed))
            v.scores = [52,59]
            var w = v
            hit(&v, [21], [21]); hit(&w, [21], [21])
            check(v == w, "reproducible draw")
            drawn.insert(v.turn)
        }
        check(drawn.count == 2, "draw permits both")
    }

    private static func visibility() {
        let base = [0:V(0,-0.7),1:V(0,0.7),19:V(0,0)]
        var f = setup(base)
        check(f.isSnookered(), "one blocker")
        check(Frame.isSnookered(balls:f.balls, target:1) && !Frame.isSnookered(balls:[],target:1),
              "shared planner visibility")
        check(hit(&f, []).miss && f.freeBallAvailable, "verified indirect contact, also entitled to play a free ball")
        check(hit(&f, [19], [19], free:19).points == 1 && f.target == 0 && f.balls[19].on,
              "free ball nominated red")
        let forced = setup([0:V(0,-0.7),1:V(0,0.7),2:V(0,0),19:V(-0.3,0)])
        check(!forced.isSnookered(), "a ball on cannot block another ball on")
        let partial = setup([0:V(0,-0.7),1:V(0,0.7),19:V(0.07,0)])
        check(partial.isSnookered(), "one edge obstructed")
        var p = partial
        check(hit(&p, []).miss, "partial snooker may still be a miss")
        var pocket = setup([0:V(Table.w-0.013,-0.032), 1:V(Table.w-0.028,1.1), 21:Table.spot(7)])
        check(!pocket.isSnookered() && !hit(&pocket, []).miss && !pocket.freeBallAvailable,
              "pocket lip alone does not create a free ball or automatic miss")
        var hand = setup(base)
        hand.inHand = true
        check(!hand.isSnookered(), "other D positions can see")
        var both = setup([0:V(0,-0.7),1:V(0,0.7),19:V(0,0),21:V(0.25,1.2)])
        hit(&both, [19])
        check(both.freeBallAvailable && both.remaining == 28, "free red adds bonus pair")
        let two = hit(&both, [19,1], [19,1], free:19)
        check(two.points == 2 && !both.balls[1].on && both.balls[19].on && both.target == 0,
              "free ball and red")
        var cols = setup([0:V(0,-0.7),16:V(0,0.7),19:V(0,0),21:V(0.25,1.2)], target: 2)
        hit(&cols, [19])
        check(cols.freeBallAvailable && cols.remaining == 16, "free ball on clearance")
        var colOnly = cols, wrong = cols, leavesSnooker = cols
        let bothColours = hit(&cols, [19,16], [19,16], free:19)
        check(bothColours.points == 2 && cols.target == 5 && cols.balls[19].on && !cols.balls[16].on,
              "both colours score once")
        let single = hit(&colOnly, [19], [19], free:19)
        check(single.points == 2 && colOnly.target == 2 && colOnly.balls[19].on, "free only same target")
        check(hit(&wrong, [16], free:19).penalty == 4, "free must be hit first")
        check(hit(&leavesSnooker, [19], free:19).penalty == 4, "cannot snooker behind nominated ball")
        var twoOnly = setup([0:V(0,-0.7),20:V(0,0.7),21:V(0,0)], target:6)
        hit(&twoOnly, [21])
        check(hit(&twoOnly, [21], free:21).penalty == 0, "pink black exception")
        var nearest = setup([0:V(0,-0.7),1:V(0,0.7),19:V(0,0),21:V(0.25,1.2)])
        hit(&nearest, [19])
        let r = hit(&nearest, [19], free:19, after:[21:V(0,-0.4)])
        check(r.penalty == 0, "closer ball is effective blocker")

        // No D placement sees both extreme edges, even though part of the
        // red can be contacted from one corner of the D.
        var hidden = setup([1:V(0.1,1), 19:V(0.1,0.93)])
        hidden.inHand = true
        check(hidden.isSnookered(), "entire D covered by blocker")
        let point = V(0.03173,Table.baulk), obj = V(0,1), delta = obj-point
        let theta = asin(Table.d / delta.len)
        let a = V.dir(delta.yaw-theta), b = V.dir(delta.yaw+theta)
        let left = point.x - point.y*a.x/a.y - Table.d/a.y - 0.00001
        let right = point.x - point.y*b.x/b.y + Table.d/b.y + 0.00001
        var narrow = setup([1:obj,16:V(left,0),17:V(right,0),18:V(-0.21,0),19:V(0.21,0)])
        check(narrow.isSnookered(), "default D point blocked")
        narrow.inHand = true
        check(!narrow.isSnookered(), "20 micrometre sight window in D")
        check(narrow.place(point), "known open D point is legal")
        narrow.inHand = false
        check(!narrow.isSnookered(), "known D opening sees both flanks")
    }

    private static func replays() throws {
        let initial = setup([0:V(0,-0.7),1:V(0,0.7),21:Table.spot(7),19:V(-0.3,0)])
        var f = initial
        let a = hit(&f, [], after:[0:V(-0.6,-0.6)])
        check(a.penalty == 4 && a.miss && f.turn == 1, "direct miss")
        var here = f
        check(here.requestReplay(from: initial, restore:false) && here.balls[0].p == V(-0.6,-0.6)
              && here.turn == 0 && !here.freeBallAvailable, "play again from here")
        check(!here.requestReplay(from: initial, restore:true), "offer consumed")
        check(f.requestReplay(from:initial, restore:true) && f.balls == initial.balls && f.scores == [0,4]
              && f.turn == 0 && !f.missWarning, "restore original, retain penalty")
        let prior = f
        hit(&f, [19], after:[0:V(-0.3,0.2)])
        check(f.requestReplay(from:prior, restore:true) && f.missWarning, "warn on second full miss")
        let data = try JSONEncoder().encode(f)
        var legal = try JSONDecoder().decode(Frame.self, from:data)
        var split = legal
        check(hit(&split,[1,19]).penalty == 5 && split.winner == 1,
              "illegal split contact on third miss (Snooker SA A5)")
        check(legal.missWarning && hit(&legal, [1]).penalty == 0 && legal.winner == nil && !legal.missWarning,
              "warning persisted, legal escape clears")
        let third = hit(&f, [])
        check(f.winner == 1 && third.penalty == 4 && f.scores == [0,13], "third miss forfeit")
        var behind = initial
        behind.scores = [0,50]
        check(!hit(&behind, []).miss && !behind.requestReplay(from:initial, restore:true), "needs snookers")
        var noMiss = initial
        let scratch = hit(&noMiss, [1], [0])
        check(!scratch.miss && !noMiss.requestReplay(from:initial, restore:true), "no scratch replacement")
        check(noMiss.requestReplay(from:initial, restore:false) && noMiss.inHand, "return scratch to offender")
        var colour = initial
        hit(&colour, [1],[1])
        let old = colour
        let noContact = hit(&colour, [], nominated:21)
        check(noContact.penalty == 7 && noContact.miss && colour.requestReplay(from:old, restore:true)
              && colour.run == 0 && colour.target == 0 && colour.high[0] == 1 && colour.scores == [1,7],
              "restore colour nomination, break ended")
        var touching = setup([0:V(0,0),1:V(0,Table.d),21:Table.spot(7)])
        check(touching.touching == [1], "touching")
        var push = touching, rebound = touching, both = touching
        check(hit(&touching, [], after:[0:V(0,-0.6)]).penalty == 0, "play away")
        check(hit(&push, [1], after:[1:V(0,0.6)]).penalty == 4, "push stroke")
        let afterCushion = StrokeReport(first:[1], rails:[0])
        check(rebound.apply(afterCushion, balls:rebound.balls, direction:V(0,-1)).penalty == 0,
              "play away then rebound onto touching ball")
        both.balls[21].p = V(0,-Table.d)
        let doubleTouch = StrokeReport(first:[21], rails:[0])
        check(both.apply(doubleTouch, balls:both.balls, direction:V(0,-1)).penalty == 7,
              "push into touching black then cue ball ricochets off rail")
        var conceded = initial
        conceded.concede(1)
        check(conceded.winner == 0, "concession")
    }

    #if GAME_PHYSICS
    private static func physicalPot() {
        var f = setup([0:V(0,0),1:V(0.46,0),21:Table.spot(7)])
        var sim = Physics(balls:f.balls, shot:Shot(yaw:.pi/2, power:0.27))
        sim.finish()
        let r = f.apply(sim.report, balls:sim.balls)
        check(sim.report.first == [1] && sim.report.potted.contains(1), "real middle pocket")
        check(r.points == 1 && f.target == 0 && f.scores == [1,0], "physical pot scores")
        var s = setup([0:V(0,0),1:V(0.46,0.2),21:Table.spot(7)])
        var scratch = Physics(balls:s.balls, shot:Shot(yaw:.pi/2, power:0.27))
        scratch.finish()
        let foul = s.apply(scratch.report, balls:scratch.balls)
        check(foul.penalty == 4 && s.inHand && s.scores == [0,4], "physical scratch")
    }
    #endif

    #if STRESS_RULES
    /// Reproducible model-level checks. These deliberately generate unusual
    /// rulings and do not measure opponent ability or gameplay balance.
    private static func stress() {
        var state: UInt64 = 0x155147
        func random() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / 9007199254740992.0
        }
        func pick(_ ids: [Int]) -> Int { ids[Int(random()*Double(ids.count))] }
        var frames = 0, strokes = 0
        for _ in 0..<250 {
            var f = Frame(first:Int(random()*2),seed:state)
            for _ in 0..<250 where f.winner == nil {
                if let choice=f.blackChoice {check(f.chooseBlack(choice),"decide a re-spotted black before play")}
                let prior = f
                let active = f.balls.filter { $0.on && $0.id != 0 }.map(\.id)
                let on = active.filter { f.target == 0 ? $0 > 15 : Table.value($0) == f.target }
                check(!on.isEmpty, "nonempty valid target")
                let declared = pick(on)
                let first = random() < 0.82 ? declared : pick(active)
                var pots = [Int]()
                if random() < 0.65 { pots.append(first) }
                if random() < 0.05 { pots.append(pick(active)) }
                if random() < 0.06 { pots.append(0) }
                let r = hit(&f, random() < 0.04 ? [] : [first], pots, nominated:declared)
                strokes += 1
                check(r.points == 0 || r.penalty == 0, "never score and foul together")
                check(r.penalty == 0 || (4...7).contains(r.penalty), "penalty bounds")
                check(f.scores[prior.turn] - prior.scores[prior.turn] == r.points, "striker score delta")
                check(f.scores[1-prior.turn] - prior.scores[1-prior.turn] == r.penalty, "other score delta")
                check(f.balls[0].on && (!f.inHand || Frame.insideD(f.balls[0].p)), "cue valid")
                check(f.high[0] <= f.scores[0] && f.high[1] <= f.scores[1], "break within score")
                for b in f.balls where b.id > 0 && b.on {
                    check(!f.balls.prefix(b.id).contains { $0.on && (b.p-$0.p).len < Table.d-1e-9 },
                          "spotted balls never overlap")
                }
                if r.penalty > 0 && f.blackChoice != nil {
                    check(prior.target == 7 && f.tieBreak && f.scores[0] == f.scores[1],"foul levelled the scores")
                    check(!f.requestReplay(from:prior,restore:false),"a re-spotted black supersedes replay")
                } else if r.penalty > 0 && f.winner == nil && random() < 0.3 {
                    let replace = r.miss && random() < 0.5
                    let scored = f.scores
                    check(f.requestReplay(from:prior, restore:replace), "replay offered")
                    check(f.turn == prior.turn && f.scores == scored, "replay does not erase penalty")
                    if replace { check(f.balls == prior.balls, "replay restores all positions") }
                }
            }
            if f.winner != nil { frames += 1 }
        }
        check(frames == 250, "all synthetic frames finished")

        // Independently probe legal hand locations. A positive obstruction
        // verdict for the D must also hold at each individual legal position.
        var held = 0, samples = 0
        for _ in 0..<400 {
            let target = V((random()-0.5)*1.4, random()*2.1-0.65)
            var f = setup([1:target])
            f.inHand = true
            let axis = target - V(0,Table.baulk)
            for id in 16...21 {
                let p = target - axis * (0.025+random()*0.93) + axis.unit.perp * ((random()-0.5)*0.28)
                if f.balls.allSatisfy({ !$0.on || ($0.p-p).len > Table.d }) {
                    f.balls[id] = Ball(id,p)
                }
            }
            guard f.isSnookered() else { continue }
            held += 1
            for _ in 0..<150 {
                let phi = random()*Double.pi
                let p = V(0,Table.baulk) + V(cos(phi),-sin(phi)) * Table.arc * sqrt(random())
                if f.place(p) {
                    samples += 1
                    check(Frame.isSnookered(balls:f.balls,target:1), "in-hand verdict covers each placement")
                }
            }
        }
        check(held > 0 && samples > 1000, "exercise covered D")
        print("Rules stress: \(frames) synthetic frames, \(strokes) strokes, \(samples) D probes.")
    }
    #endif

    static func main() throws {
        placement()
        try maximum()
        coloursAndFouls()
        spotting()
        decisionBlack()
        visibility()
        try replays()
        #if GAME_PHYSICS
        physicalPot()
        #endif
        #if STRESS_RULES
        stress()
        #endif
        print("Rules: \(checked) checks passed.")
    }
}
