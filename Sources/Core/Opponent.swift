import Foundation

enum Style: String, Codable, CaseIterable {
    case balanced, long, middle, safety, bank, position
}

/// Signed tactical preferences, from -1 to +1. These are game design
/// parameters, not measured player statistics. They change which strokes
/// get planned. The same cue-error model and physics still execute the shot.
struct PlayerProfile: Codable, Hashable {
    var aggression: Double = 0   // marginal attack versus safety
    var long: Double = 0         // take on the far red
    var middle: Double = 0       // play for a middle pocket
    var doubles: Double = 0      // look for a one-cushion pot
    var position: Double = 0     // preserve a wide landing area
    var pace: Double = 0         // gentle roll versus firm stun or draw
    var cover: Double = 0        // simple separation versus hiding the white
    var black: Double = 0        // prioritise a high-value colour after a red

    // Optional because the club/ranking fields and neutral benchmarks are
    // deliberately independent of the tour roster.
    var scoring: Double?
    var maximums: Int?
}

enum Tactic: String, Codable {
    case direct, middle, bank, safety, escape
}

struct Plan: Codable, Equatable {
    var shot: Shot
    var ball: Int      // Ball identifier, not its scoring value.
    var pocket: Int?
    var tactic: Tactic
    var cuePlacement: V? = nil
    var freeBall: Int? = nil
}

/// Aiming, tactical choice and execution are separate. Only the *intended* line
/// can be inspected in the simulator. The final stroke is committed once, with
/// an imperfect delivery, and has no knowledge of how the balls will finish.
struct Opponent {
    /// A gameplay yardstick for a short, open and fairly straight pot.
    static func simplePot(_ frame: Frame, asFreeBall:Bool=false) -> Bool {
        Opponent.pots(balls: frame.balls, target: asFreeBall ? 0:frame.target).contains { p in
            if asFreeBall && Table.value(p.ball)==frame.target {return false}
            return isSimple(p,in:frame)
        }
    }

    /// Requires a physically verified direct pot, as returned by pots().
    static func isSimple(_ p:Plan,in frame:Frame) -> Bool {
        guard let pocket=p.pocket else {return false}
        let obj = frame.balls[p.ball].p, goal = Table.pockets[pocket]
        let first = obj - frame.balls[0].p, second = goal - obj
        let alignment = first.unit.dot(second.unit)
        return first.len < 1.45 && second.len < 1.4 && alignment >= 0.65 &&
            first.len * second.len / alignment < 0.90
    }


    struct DirectPath {
        let contact: V
        let aim: V
        var obstruction: Ball?
        var cueBlocked = false
    }

    /// Replay diagnostic only. Re-create the compensated contact on a
    /// two-ball table, then check the actual table for balls in either lane.
    /// Impossible cuts, rails and pocket jaws are not blamed on another ball.
    static func inspect(_ p:Plan,in frame:Frame) -> DirectPath? {
        guard let pocket=p.pocket,p.tactic != .bank,frame.balls[p.ball].on else {return nil}
        let white=frame.balls[0], object=frame.balls[p.ball]
        let isolated=Field(balls:[white,object],target:frame.target)
        guard let mouth=Field.mouth(from:object.p,pocket:pocket),
              let lane=isolated.line(object,pocket,mouth.aim,mouth.width) else {return nil}
        let contact=white.p+V.dir(lane.bearing)*lane.cueRun
        var path=DirectPath(contact:contact,aim:mouth.aim)
        let others=frame.balls.filter{$0.on && $0.id != 0 && $0.id != object.id}
        func first(_ from:V,_ to:V) -> Ball? {
            let u=(to-from).unit
            var best:Ball?, distance=Double.infinity
            for b in others {
                let gap=pathDistanceSquared(b.p,from,to)
                guard gap < (Table.d-0.00006)*(Table.d-0.00006) else {continue}
                let lateral=(b.p-from).dot(u.perp)
                let along=(b.p-from).dot(u)-sqrt(max(0,Table.d*Table.d-lateral*lateral))
                if along<distance {best=b;distance=along}
            }
            return best
        }
        path.obstruction=first(white.p,contact)
        path.cueBlocked=path.obstruction != nil
        if !path.cueBlocked {path.obstruction=first(object.p,mouth.aim)}
        return path
    }

    /// A player chasing penalty points can ask for play from the new
    /// position even though a miss is no longer called. Take a simple free
    /// ball instead. A cue ball in hand and a merely obstructed edge do not
    /// qualify for an automatic return.
    static func returnSnooker(_ frame:Frame) -> Bool {
        guard frame.freeBallAvailable,!frame.inHand,frame.snookersNeeded(by:frame.turn,usingFreeBall:false)>0,
              !frame.hasDirectContact(fullOnly:false) else {return false}
        return !simplePot(frame,asFreeBall:true) &&
            !CushionSearch(balls:frame.balls,target:frame.target).routes(proofOnly:true).isEmpty
    }

    static func plan(balls: [Ball], target: Int, skill: Double, style: Style, seed: UInt64,
                     profile: PlayerProfile? = nil) -> Plan {
        var player = Player(skill: clamp(skill, 0, 1), style: style, random: Dice(state: seed), profile: profile)
        return player.choose(Field(balls: balls, target: target))
    }

    /// The frame-aware variant also plans legal placement, a possible free
    /// ball, a touching ball and whether the losing player needs snookers.
    static func plan(frame: Frame, skill: Double, style: Style, seed: UInt64,
                     profile: PlayerProfile? = nil) -> Plan {
        decision(frame: frame, skill: skill, style: style, seed: seed, profile: profile).plan
    }

    /// Expose the objective taken *before* delivery for audit, never inferred
    /// retrospectively from a successful snooker.
    static func decision(frame: Frame, skill: Double, style: Style, seed: UInt64,
                     profile: PlayerProfile? = nil, secondsLeft: Double? = nil)
        -> (plan: Plan, seeksCover: Bool, insight: MasterPlan?) {
        var player = Player(skill: clamp(skill, 0, 1), style: style, random: Dice(state: seed), profile: profile)
        let plan = player.choose(frame, secondsLeft:secondsLeft)
        return (plan, player.seeksCover, player.insight)
    }

    /// Calibration seam for a called route. Use the identical delivery
    /// model but keep selection out of the denominator. No reroll on a miss.
    static func attempt(_ intended: Plan, frame: Frame, skill: Double, style: Style, seed: UInt64,
                     profile: PlayerProfile? = nil) -> Plan {
        var player = Player(skill: clamp(skill, 0, 1), style: style, random: Dice(state: seed), profile: profile)
        player.prepare(frame)
        return player.deliver(intended, on: Field(balls: frame.balls, target: frame.target))
    }

    /// Practice suggestions are tested at the actual indicated pace, including
    /// jaw collisions, double kisses and the white going in-off.
    static func pots(balls: [Ball], target: Int) -> [Plan] {
        suggestions(Field(balls: balls, target: target), bank: false)
    }

    static func banks(balls: [Ball], target: Int) -> [Plan] {
        let field = Field(balls: balls, target: target)
        let plans = suggestions(field,bank:true)
        if target == 8 && plans.isEmpty, let bank = Player.goldenDouble(field,proofOnly:true) {
            return [bank]
        }
        return plans
    }

    private static func suggestions(_ field: Field, bank: Bool) -> [Plan] {
        let lines = field.lines(banking: bank).sorted { $0.tolerance > $1.tolerance }
        return lines.compactMap { lane in
            var fallback: Plan?
            for (top,arrival) in [(0.0,0.58), (-0.52,0.77), (0.55,0.42), (-0.70,1.08), (0.48,0.83)] {
                let plan = lane.plan(top:top,terminal:arrival)
                var sim = Physics(balls: field.balls, shot: plan.shot)
                sim.finish()
                guard field.verifiedPot(sim.report,plan) else { continue }
                if !lane.exposed || field.inOffRisk(plan) == 0 { return plan }
                if fallback == nil { fallback = plan }
            }
            return fallback
        }
    }
}

private struct Dice {
    var state: UInt64

    mutating func uniform() -> Double {
        state &+= 0x9e3779b97f4a7c15
        var x = state
        x = (x ^ (x >> 30)) &* 0xbf58476d1ce4e5b9
        x = (x ^ (x >> 27)) &* 0x94d049bb133111eb
        return (Double((x ^ (x >> 31)) >> 11) + 0.5) / 9007199254740992.0
    }

    mutating func normal() -> Double {
        sqrt(-2 * log(uniform())) * cos(2 * .pi * uniform())
    }
}

// Invert the two phases of cloth motion to choose arrival speed, in metres/s.
// The shot may still be sliding at impact. Assumes no initial lateral skid.
private func launchSpeed(distance: Double, arrival: Double, spin: Double = 0) -> Double {
    let rollFraction = 1 - (1 - Physics.tipFactor * spin) / 3.5
    let slideFactor = (1 - rollFraction * rollFraction) / (2 * Physics.slideDecel)
    let rollLaunch2 = (arrival * arrival + 2 * Physics.rollDecel * distance) /
        (rollFraction * rollFraction + 2 * Physics.rollDecel * slideFactor)
    return sqrt(min(rollLaunch2, arrival * arrival + 2 * Physics.slideDecel * distance))
}

private func pathDistanceSquared(_ p: V, _ a: V, _ b: V) -> Double {
    let v = b - a
    return (p - a - v * clamp((p - a).dot(v) / max(v.len2, 1e-14), 0, 1)).len2
}

/// Potting is a tolerance problem. The physical aperture, entry angle and
/// first-contact geometry are distinct from the difficulty of delivering the
/// cue. These dimensionless terms affect estimation and execution, never pots.
/// See Percy, Stochastic Snooker, doi:10.2307/2348142. The coefficients and
/// cutoffs here are simulation tuning parameters, not tour statistics.
private struct Demands {
    let bridge: Double         // impeded by a cushion or another ball
    let objectRail: Double     // object near a cushion, compressed target
    let traffic: Double        // small clearances en route to the ghost or pocket
    let negative: Double       // available angular room on each side, in radians
    let positive: Double
    let spottedBlue: Bool
    let clearing: Bool
    let runningRail: Bool
}

private func nearCushion(_ p: V) -> Double {
    min(Table.w - abs(p.x), Table.l - abs(p.y)) - Table.r
}

private struct Line {
    let id: Int
    let pocket: Int
    let tactic: Tactic
    let bearing: Double
    let cueRun: Double
    let objectRun: Double
    let cosine: Double
    let aperture: Double
    let bankFactor: Double
    let demands: Demands
    var frozenDirection: V?

    var tolerance: Double {
        // Lateral error at first contact is magnified over the object ball's
        // remaining run. Close shots are easier, but never cost-free.
        let lever = max(0.05, objectRun) / (Table.d * cosine)
        // A ball running along a straight cushion can brush the face and
        // still enter. The bare space between the jaws understates its window.
        let opening = demands.runningRail ? max(0.016, aperture) : aperture
        let width = opening / (max(0.145, cueRun) * (lever + 1))
        return width * (tactic == .bank ? 0.72 : 1)
    }

    // If an intervening ball crowds one edge, deliberately use a modest
    // fraction of the pocket's width. Don't simply aim through a narrow gap.
    var aimingYaw: Double {
        let window = tolerance
        let offset = min(window,demands.positive) - min(window,demands.negative)
        return bearing + clamp(0.42 * offset,-0.0018,0.0018)
    }

    var simple: Bool {
        cueRun < 1.38 && objectRun < 1.35 && cosine > 0.72 &&
            cueRun * objectRun / cosine < 0.78 && demands.bridge < 0.65 && demands.traffic < 0.44
    }

    var exposed: Bool { cosine < 0.86 || objectRun < 0.18 || cueRun > 1.78 }

    func plan(top: Double = 0, terminal: Double = 0.58) -> Plan {
        // A bank route was solved for a particular object speed. Top/draw
        // may still be varied without changing that speed at collision.
        let objectSpeed = launchSpeed(distance: objectRun, arrival: tactic == .bank ? 0.58 : terminal) * bankFactor
        let cueSpeed = launchSpeed(distance: cueRun, arrival: objectSpeed / ((1 + Physics.ballRestitution) * 0.5 * cosine), spin: top)
        return stroke(speed: cueSpeed, top: top)
    }

    func stroke(speed: Double, top: Double) -> Plan {
        var shot = Shot(yaw: aimingYaw, power: Shot.power(forSpeed: speed), spin: V(0,top))
        if let direction = frozenDirection {
            // A ball frozen to the bottom rail has no free space behind
            // the ideal ghost. Use running side to cancel throw on impact.
            // The cue still has to reach the contact at the requested speed.
            let speed = shot.speed
            let slide = speed*(1-Physics.tipFactor*top)/(3.5*Physics.slideDecel)
            let rolling = speed-Physics.slideDecel*slide
            let remaining = cueRun - slide*(speed+rolling)*0.5
            let arrival:Double, time:Double
            if remaining <= 0 {
                arrival = sqrt(max(0,speed*speed-2*Physics.slideDecel*cueRun))
                time = (speed-arrival)/Physics.slideDecel
            } else {
                arrival = sqrt(max(0,rolling*rolling-2*Physics.rollDecel*remaining))
                time = slide+(rolling-arrival)/Physics.rollDecel
            }
            let targetSide = -shot.direction.dot(direction.perp)*arrival
            let side = (abs(targetSide)+Physics.sideDecel*time)/(Physics.tipFactor*speed)
            shot.spin.x = copysign(min(sqrt(max(0,1-top*top)),side),targetSide)
            shot.yaw += 0.012*shot.spin.x
        }
        return Plan(shot: shot, ball: id, pocket: pocket, tactic: tactic)
    }
}

private struct Field {
    let balls: [Ball]
    let target: Int
    let cue: V
    let live: [Ball]
    let legal: [Ball]
    let shootout: Bool
    let fromHand: Bool

    init(balls: [Ball], target: Int, shootout: Bool = false, fromHand: Bool = false) {
        self.balls = balls
        self.target = target
        self.shootout = shootout
        self.fromHand = fromHand
        self.cue = balls.first(where: { $0.id == 0 })?.p ?? Table.cue
        self.live = balls.filter { $0.on && $0.id != 0 }
        self.legal = live.filter { Table.isOn($0.id, target:target) }
    }

    private static let initial = Table.rack()
    var opening: Bool {
        !fromHand && target == 1 && legal.count == 15 && legal.allSatisfy {
            ($0.p - Field.initial[$0.id].p).len2 < 1e-10
        }
    }

    func legalStroke(_ report: StrokeReport, _ plan: Plan) -> Bool {
        if shootout && report.potted.isEmpty && report.rails.isEmpty { return false }
        let on = target == 0 ? Table.value(plan.ball) : target
        return !report.first.isEmpty && report.first.allSatisfy { Table.value($0) == on }
            && report.potted.allSatisfy { Table.value($0) == on }
    }

    func verifiedPot(_ report: StrokeReport, _ plan: Plan) -> Bool {
        guard legalStroke(report, plan), report.first.contains(plan.ball),
              let slot = report.potted.firstIndex(of: plan.ball),
              report.pockets[slot] == plan.pocket else { return false }
        return plan.tactic != .bank || report.rails.contains(plan.ball)
    }

    /// Check neighbouring cuts and paces for a scratch. A perfectly struck
    /// shot that misses the jaw by millimetres can be a bad practical choice.
    func inOffRisk(_ plan: Plan) -> Double {
        var scratches = 0
        for sign in [-1.0,1.0] {
            var probe = plan.shot
            probe.yaw += 0.00090 * sign
            probe.power = Shot.power(forSpeed:probe.speed * (1 + 0.046 * sign))
            var sim = Physics(balls:balls,shot:probe)
            sim.finish()
            if sim.report.potted.contains(0) { scratches += 1 }
        }
        return Double(scratches) * 0.5
    }

    func clear(_ a: V, _ b: V, skipping id: Int, gap: Double = 0) -> Bool {
        let minGap2 = (Table.d + gap) * (Table.d + gap)
        for ball in live where ball.id != id {
            if pathDistanceSquared(ball.p, a, b) < minGap2 { return false }
        }
        return true
    }

    // Corresponding jaws sampled from the very same outline as the collision
    // geometry. An oblique middle pot should favour the nearer part of the jaw.
    static let throats: [[V]] = Table.pockets.map { centre in
        Table.segments.dropFirst(Table.rails.count).filter {
            ($0.a - centre).len < 0.13
        }.map(\.a)
    }

    static func mouth(from: V, pocket: Int) -> (aim: V, width: Double)? {
        let centre = Table.pockets[pocket]
        let delta = centre - from
        let radius = Table.pocketRadius(pocket) - 0.005
        let across = delta.unit.perp
        var best = 0.0
        var aim = centre
        for offset in [0.0, -0.012, 0.012, -0.024, 0.024, -0.036, 0.036] {
            let test = centre + across * offset
            let dir = (test - from).unit
            let lateral = dir.perp.dot(delta)
            let projection = max(0, delta.dot(dir) - sqrt(max(0, radius * radius - lateral * lateral)))
            let end = from + dir * projection
            var clearance = radius - abs(lateral)
            if clearance < best { continue }
            var clearance2 = (clearance + Table.r) * (clearance + Table.r)
            for point in throats[pocket] {
                clearance2 = min(clearance2, pathDistanceSquared(point, from, end))
            }
            clearance = sqrt(clearance2) - Table.r
            if clearance > best + 0.0005 {
                best = clearance
                aim = test
            }
        }
        return best > 0.001 ? (aim, best) : nil
    }

    /// The ghost centre must compensate for tangential ball–ball friction.
    /// Solve n so that the outgoing velocity Jn*n + Jt*perp(n) points at goal.
    func line(_ object: Ball, _ pocket: Int, _ aim: V, _ width: Double,
              bank: V? = nil, bankSpeed: Double? = nil) -> Line? {
        let point = object.p
        let frozen = object.id == Table.goldID && bank == nil && pocket < 2 &&
            abs(point.y-Table.spot(8).y) < 1e-5
        let waypoint = frozen ? V(aim.x,point.y) : (bank ?? aim)
        let outgoing = (waypoint - point).unit
        let initial = (point - cue).unit.dot(outgoing)
        guard initial > (frozen ? 0.18 : 0.30) else { return nil }
        guard clear(point, waypoint, skipping: object.id, gap: -0.00001) else { return nil }
        var normal = outgoing
        for _ in 0..<(frozen ? 0 : 5) {
            let incident = (point - normal * Table.d - cue).unit
            let jn = (1 + Physics.ballRestitution) * 0.5 * incident.dot(normal)
            if jn < 0.24 { return nil }
            let friction = clamp(incident.dot(normal.perp) / (7 * jn), -Physics.ballFriction, Physics.ballFriction)
            normal = (outgoing - outgoing.perp * friction).unit
        }
        let ghost = point - normal * Table.d
        let travel = ghost - cue
        let cut = travel.unit.dot(normal)
        guard cut > (frozen ? 0.18 : 0.34), travel.len > 0.0001,
              abs(ghost.x) <= Table.w - Table.r + 0.001,
              abs(ghost.y) <= Table.l - Table.r + 0.001,
              clear(cue, ghost, skipping: object.id, gap: 0.00004)
        else { return nil }

        let kind: Tactic = bank != nil ? .bank : ((2...3).contains(pocket) ? .middle : .direct)
        let run = max(0.01, (waypoint - point).len + (aim - waypoint).len - Table.pocketRadius(pocket))
        let factor = bankSpeed.map { $0 / launchSpeed(distance: run, arrival: 0.58) } ?? 1
        let bridgeEnd = cue - travel.unit * 0.22
        var gap2 = 1.0
        var negative = 1.0, positive = 1.0
        var bridge = clamp(1 - nearCushion(cue) / 0.145, 0, 1)
        for b in live where b.id != object.id {
            gap2 = min(gap2, pathDistanceSquared(b.p, cue, ghost),
                       pathDistanceSquared(b.p, point, waypoint))
            if bank != nil { gap2 = min(gap2, pathDistanceSquared(b.p, waypoint, aim)) }
            let along = (b.p - cue).dot(travel.unit)
            if along > 0 && along < travel.len {
                let cross = (b.p - cue).dot(travel.unit.perp)
                let limit = max(0, abs(cross) - Table.d) / along
                if cross > 0 { negative = min(negative,limit) }
                else { positive = min(positive,limit) }
            }
            let room = pathDistanceSquared(b.p, cue, bridgeEnd)
            if room < 0.0016 { bridge = max(bridge, 1 - sqrt(room) / 0.04) }
        }
        let traffic = clamp(1 - (sqrt(gap2) - Table.d) / 0.012, 0, 1)
        let rail = clamp(1 - nearCushion(point) / 0.085, 0, 1)
        let blue = object.value == 5 && kind == .middle && point.len < 0.085
        let parallel = abs(point.y) > Table.l - 0.10 ? abs(outgoing.x) : abs(outgoing.y)
        let demands = Demands(bridge: bridge, objectRail: rail, traffic: traffic,
                              negative: negative, positive: positive, spottedBlue: blue, clearing: target >= 2,
                              runningRail: kind == .direct && parallel > 0.977 && rail > 0.36)
        let result = Line(id: object.id, pocket: pocket, tactic: kind, bearing: travel.yaw, cueRun: travel.len,
                          objectRun: run, cosine: cut, aperture: width, bankFactor: factor, demands: demands,
                          frozenDirection: frozen ? outgoing : nil)
        return result.plan().shot.power < 0.999 ? result : nil
    }

    /// One-cushion aiming with a finite-speed rebound. A mirror construction
    /// misses by centimetres because of the skid after the cushion. We solve
    /// for a zero tangential miss at the requested goal using the SAME free
    /// flight and cushion impulses as gameplay. No other balls are moved.
    static func bounce(from: V, to: V, rail: Rail, striker: V? = nil) -> (point: V, speed: Double)? {
        let n = rail.inward
        let t = rail.tangent
        let origin = rail.a + n * Table.r
        let da = (from - origin).dot(n), db = (to - origin).dot(n)
        guard da > 0.042, db > 0.042 else { return nil }
        let xa = (from - origin).dot(t), xb = (to - origin).dot(t)
        var x = (xb * da + xa * db) / (da + db)
        if x < -0.30 || x > rail.length + 0.30 { return nil }
        var previous: (x: Double, miss: Double)?
        for _ in 0..<7 {
            let q = origin + t * x
            let hit = q - from
            let d = hit.len, u = hit / d
            guard -u.dot(n) > 0.25 else { return nil }
            let preSpeed = sqrt(0.58 * 0.58 + 2 * Physics.rollDecel * (to - q).len) * 1.65
            let start = launchSpeed(distance: d, arrival: preSpeed)
            let rolling = start * (5.0 / 7.0)
            let slide = (start - rolling) / Physics.slideDecel
            let slideRun = 0.5 * (start + rolling) * slide
            let travel = slideRun > d ? 2*d/(start + preSpeed)
                : slide + 2*(d - slideRun)/(rolling + preSpeed)

            var ball = Ball(0, .zero)
            ball.v = u * start
            if let cue = striker {
                let cut = (from - u * Table.d - cue).unit
                let jn = (1 + Physics.ballRestitution) * 0.5 * cut.dot(u)
                guard jn > 0.15 else { return nil }
                let friction = clamp(cut.dot(u.perp)/(7*jn), -Physics.ballFriction, Physics.ballFriction)
                ball.side = -2.5 * start * friction
            }
            Physics.advance(&ball, duration: travel)
            ball.p = .zero
            Physics.rebound(&ball, normal: n)
            let v = ball.v
            let skidTime = (v - ball.roll).len / (3.5 * Physics.slideDecel)
            Physics.advance(&ball, duration: skidTime)
            let skid = ball.p.dot(n)
            let along: Double
            if skid >= db {
                let an = (ball.v - v).dot(n) / skidTime
                let vn = v.dot(n)
                let dt = 2 * db / (vn + sqrt(max(0, vn*vn + 2 * an * db)))
                along = (v + 0.5 * dt / skidTime * (ball.v - v)).dot(t) * dt
            } else {
                guard ball.v.dot(n) > 0.03 else { return nil }
                along = ball.p.dot(t) + (db - skid) * ball.v.dot(t) / ball.v.dot(n)
            }
            let miss = x + along - xb
            if abs(miss) < 0.0008 {
                guard x > 0.014, x < rail.length - 0.014 else { return nil }
                return (q, start)
            }
            var slope = 1 + db / da
            if let last = previous, abs(last.x - x) > 1e-7 {
                slope = max(0.45, (miss - last.miss)/(x - last.x))
            }
            previous = (x, miss)
            x -= miss / slope
        }
        return nil
    }

    func lines(banking: Bool) -> [Line] {
        var result: [Line] = []
        for object in legal {
            let start = object.p
            if (cue - start).len > 2 * Table.d &&
                !clear(cue, start, skipping: object.id, gap: -0.042) { continue }
            for i in Table.pockets.indices {
                let centre = Table.pockets[i]
                if !banking {
                    if object.id == Table.goldID && i < 2 && abs(start.y-Table.spot(8).y) < 1e-5 {
                        if let lane = line(object,i,V(centre.x,start.y),0.014) { result.append(lane) }
                        continue
                    }
                    guard (start - cue).dot(centre - start) > 0 || (centre - start).len < 0.13,
                          let mouth = Field.mouth(from: start, pocket: i),
                          let lane = line(object, i, mouth.aim, mouth.width) else { continue }
                    result.append(lane)
                    continue
                }
                for face in Table.rails {
                    guard let first = Field.bounce(from: start, to: centre, rail: face, striker: cue),
                          (start - cue).dot(first.point - start) > 0,
                          (first.point - centre).len + (first.point - start).len < 3.8,
                          clear(start, first.point, skipping: object.id),
                          let mouth = Field.mouth(from: first.point, pocket: i),
                          let adjusted = Field.bounce(from: start, to: mouth.aim, rail: face, striker: cue),
                          clear(adjusted.point, mouth.aim, skipping: object.id),
                          let lane = line(object, i, mouth.aim, mouth.width, bank: adjusted.point,
                                          bankSpeed: adjusted.speed)
                    else { continue }
                    result.append(lane)
                }
            }
        }
        return result
    }
}

private struct Player {
    let skill: Double
    let style: Style
    let profile: PlayerProfile?
    var random: Dice
    private var needsSnookers = false
    private var protectingLead = false
    private var lateDeficit = 0
    private var timePressure = 0.0
    var continuing = false
    private(set) var seeksCover = false
    private var selected: Line?
    private var cushion: CushionRoute?
    private var retries = 0
    private var visit: BreakStrategy?
    private(set) var insight: MasterPlan?

    mutating func prepare(_ frame: Frame) {
        continuing = frame.run > 0
        retries = frame.retries
        if let profile, let scoring = profile.scoring {
            visit = BreakStrategy(frame, skill: skill, profile: profile, scoring: scoring)
        }
    }

    init(skill: Double, style: Style, random: Dice, profile: PlayerProfile?) {
        self.skill = skill
        self.profile = profile
        self.style = style
        self.random = random
    }

    private var aimSigma: Double { 0.00074 + 0.00236 * (1 - skill) }
    private var potSigma: Double {
        guard visit != nil, continuing else { return aimSigma }
        return max(aimSigma, 0.00142 - 0.00039 * skill)
    }
    private var safetyBias: Double { style == .safety ? 0.14 : 0 }
    private var planningDepth: Int { 1 + Int((skill * 4).rounded()) }

    private func precision(_ tactic: Tactic, long: Bool) -> Double {
        switch (style, tactic) {
        case (.middle, .middle): return 0.73
        case (.bank, .bank): return 0.70
        case (_, .bank): return 1.17
        case (.long, _) where long: return 0.67
        case (.safety, .safety), (.safety, .escape): return 0.75
        default: return 1
        }
    }

    /// Angle, pace and contact-point errors vary independently. Familiar
    /// spotted colours benefit only when the actual cut and path are open.
    /// A tight blue to the middle or a difficult final black get no rescue.
    private func difficulty(_ line: Line, _ shot: Shot) -> (aim: Double, pace: Double, risk: Double) {
        let d = line.demands
        let thin = clamp((0.87 - line.cosine) / 0.48, 0, 1)
        let clear = (1 - 0.80 * d.traffic) * (1 - 0.75 * d.bridge) * (1 - 0.55 * d.objectRail)
        let open = clear * clamp((line.cosine - 0.48) / 0.40, 0, 1)
        let routine = open * clamp((1.55 - line.cueRun) / 0.76, 0, 1)
            * clamp((1.75 - line.objectRun) / 0.70, 0, 1)
        let blue = d.spottedBlue ? routine : 0
        let lip = clamp((0.19 - line.objectRun) / 0.15, 0, 1)
        let familiar = d.clearing && line.tactic != .bank ? routine * (continuing ? 1 : 0.68) : 0
        let force = clamp((shot.speed - 2.25) / 2.2, 0, 1)
        let tip = clamp((shot.spin.len - 0.55) / 0.45, 0, 1)
        let narrow = clamp((0.022 - line.aperture) / 0.019, 0, 1)
        let stretch = max(0, line.cueRun - 1.15)
        let hazard = 0.23 * d.bridge + 0.12 * d.objectRail + 0.13 * d.traffic
            + 0.08 * narrow + 0.11 * thin + 0.055 * force + 0.05 * tip
        let setup = 1 + hazard + 0.59 * stretch + 0.045 * max(0, line.objectRun - 1.45)
        let aim = setup * (1 - 0.075 * routine - 0.12 * blue - 0.18 * familiar - 0.08 * lip)
        let pattern = d.clearing ? 0.12 + 0.20 * familiar : 0
        let pace = (1 + 0.7 * hazard) * (1 - pattern - 0.06 * blue - 0.12 * lip)
        return (aim, pace, hazard + 0.08 * stretch)
    }

    private func chance(_ line: Line) -> Double {
        let challenge = difficulty(line, line.plan().shot)
        let sigma = potSigma * precision(line.tactic, long: line.cueRun >= Table.l) * challenge.aim
        let tolerance = line.tolerance
        let offset = line.aimingYaw - line.bearing
        let left = min(tolerance,line.demands.negative) + offset
        let right = min(tolerance,line.demands.positive) - offset
        let geometric = 0.5 * (erf(left / (sigma * 1.4142)) + erf(right / (sigma * 1.4142)))
        return geometric * (1 - 0.24 * line.demands.traffic)
    }

    private func preference(_ lane: Line) -> Double {
        var bias = 0.0
        if let profile {
            bias += 0.08 * profile.long * clamp((lane.cueRun - 1.05) / 0.80, 0, 1)
            if lane.tactic == .middle { bias += 0.085 * profile.middle }
            if lane.tactic == .bank { bias += 0.08 * profile.doubles }
        }
        switch style {
        case .middle where lane.tactic == .middle: return bias + 0.19
        case .bank where lane.tactic == .bank: return bias + 0.15
        case .long where lane.cueRun >= Table.l: return bias + 0.095
        case .safety: return bias - 0.06 * max(0, lane.cueRun - 1)
        default: return bias
        }
    }

    /// Projection for the next scoring stroke. Colours taken after a red
    /// return to play before looking for a route to the following ball.
    private func afterPot(_ sim: Physics, _ field: Field) -> Field? {
        let reds = sim.balls.contains { $0.on && $0.value == 1 }
        var balls = sim.balls
        var next = 0
        if balls.indices.contains(Table.goldID) &&
           ((field.target == 0 && sim.report.potted.first != 21) ||
            (field.target == 1 && sim.report.potted.count > 1)) {
            balls[Table.goldID].on = false
        }
        if field.target == 0 {
            next = reds ? 1 : 2
            if let first = sim.report.potted.first, balls.indices.contains(first) {
                var state = Frame(balls: balls)
                state.respot(first)
                balls = state.balls
            }
        } else if field.target > 1 {
            if field.target == 8 || (field.target == 7 &&
                !(balls.indices.contains(Table.goldID) && balls[Table.goldID].on)) { return nil }
            next = field.target + 1
        }
        return Field(balls: balls, target: next)
    }

    private func positionalValue(_ lane: Line, target: Int) -> Double {
        var merit = chance(lane) + 0.06 * lane.cosine + 0.07 / (lane.cueRun + 0.45)
        if target == 0 {
            let value = Double(Table.value(lane.id)) / 7
            merit *= 0.62 + 0.38 * value
            if let profile { merit += 0.15 * profile.black * (value - 0.70) }
            if visit?.wantsBlack == true && lane.id != 21 { merit *= 0.62 }
        }
        if target >= 2 {
            // Avoid perfect but fragile lines (bridging over another colour,
            // frozen to the rail, very thin, or right beside a pocket jaw).
            let clean = 1 - 0.5 * lane.demands.traffic - 0.5 * lane.demands.bridge
            merit = 0.73 * merit + 0.15 * lane.cosine + 0.08 * clean
                + 0.09 * min(1, lane.tolerance / 0.004)
        }
        if visit != nil {
            // Prefer room on both sides of the potting line, rather than
            // parking on a cushion or behind another colour.
            merit -= 0.11 * lane.demands.bridge + 0.09 * lane.demands.traffic
            merit += 0.075 * min(1,lane.tolerance/0.004)
        }
        return merit
    }

    private func continuation(_ after: Field?) -> Double {
        guard let after else { return 1 }
        var best = 0.0
        for lane in after.lines(banking: false) {
            best = max(best, positionalValue(lane, target: after.target))
        }
        return best
    }

    private func paces(_ lane: Line, clearance: Bool, forecast: Bool = false) -> [Plan] {
        let count = min(5, 1 + Int(3.8 * skill) + (style == .position ? 1 : 0))
        let base = [(0.0, 0.58), (-0.50, 0.77), (0.52, 0.42), (-0.70, 1.08), (0.64, 0.83)]
        var result = base.prefix(count).map { lane.plan(top:$0.0,terminal:$0.1) }
        if lane.tactic == .bank { return result }
        if lane.objectRun < 0.19 {
            // Stun or drag on a hanger to avoid following it down the pocket.
            let stun = sqrt(2 * Physics.slideDecel * lane.cueRun / (1 - 0.71*0.71))
            result += [lane.plan(top:-0.25,terminal:0.31),lane.stroke(speed:max(0.6,stun),top:-0.64)]
        }
        if !clearance {
            if lane.exposed && count == 1 { result.append(lane.plan(top:-0.50,terminal:0.77)) }
            if let profile {
                if let visit {
                    // Deliberate stun and draw speeds for a cluster split,
                    // plus drag/roll options for a short black-to-red route.
                    let options = [(2.36,-0.74),(1.62,-0.22),(2.82,0.62),(3.12,-0.68),
                                   (1.28,-0.48),(2.10,0.32),(3.64,-0.82),(1.90,-0.75)]
                    let extra = visit.goal == .maximum ? 3 : 0
                    for (speed,spin) in options.prefix(1 + Int(5.5 * visit.quality) + extra) {
                        if lane.cosine * speed > 0.62 {
                            result.append(lane.stroke(speed:speed,top:spin))
                        }
                    }
                }
                if profile.position >= 0.70 {
                    result.append(lane.plan(top:-0.30, terminal:0.38))
                    result.append(lane.plan(top:0.24, terminal:0.72))
                }
                if profile.pace >= 0.65 { result.append(lane.plan(top:-0.46, terminal:1.22)) }
                if profile.pace <= -0.65 { result.append(lane.plan(top:0.16, terminal:0.32)) }
            }
            return result
        }
        // Distinct target speeds are essential to draw from yellow to green
        // and send the white from brown back past the blue. A single pace
        // table for red play and colour clearances often leaves a thin cut.
        let options: [(Double, Double)] = [
            (2.18,-0.80), (1.85,-0.64), (2.56,-0.64), (3.15,0.78),
            (1.38,-0.36), (1.42,0.40), (2.04,-0.54), (2.90,0.0),
            (3.57,0.64), (2.62,0.65), (1.90,-0.85), (2.33,-0.44),
            (3.24,-0.47), (3.84,-0.88), (2.63,0.23), (1.70,0.75),
            (3.92,0.57), (2.06,0.45), (3.14,-0.26), (2.55,-0.29)
        ]
        let depth = forecast ? 8 : 5 + Int(16 * skill)
        for (speed, top) in options.prefix(depth) {
            result.append(lane.stroke(speed: speed, top: top))
        }
        return result
    }

    /// A second ply during clearances. The best looking pot can leave the
    /// white on the wrong side of the NEXT colour, making the one after it
    /// almost impossible. Explore a small set of genuinely reachable leaves.
    private func lookAhead(_ after: Field) -> Double {
        guard after.target >= 2 && after.target < 7 else { return continuation(after) }
        let lanes = after.lines(banking: false).sorted { chance($0) > chance($1) }
        var best = 0.0
        for lane in lanes.prefix(2) {
            let base = positionalValue(lane,target:after.target)
            for response in paces(lane,clearance:true,forecast:true) {
                var second = Physics(balls:after.balls,shot:response.shot)
                second.finish()
                guard after.verifiedPot(second.report,response) else { continue }
                let future = continuation(afterPot(second,after))
                let quality = base * (0.40 + 0.60 * future)
                best = max(quality, best)
            }
        }
        return best
    }

    private struct Route {
        let plan: Plan
        let lane: Line
        let merit: Double
        let position: Double
        let after: Field?
        var developed = false
    }

    /// Estimate the width of the landing area by bracketing the intended
    /// stroke at two neighbouring paces. These probes are fixed; neither is
    /// the eventual random delivery.
    private func shapeMargin(_ route: Route, _ field: Field) -> Double {
        var qualities = 0.0
        for sign in [-1.0,1.0] {
            var probe = route.plan
            let factor = sign * (0.054 - 0.037*skill)
            probe.shot.power = Shot.power(forSpeed: probe.shot.speed * (1 + factor))
            probe.shot.spin.y += factor
            probe.shot.yaw += sign * aimSigma * 0.45
            var sim = Physics(balls:field.balls, shot:probe.shot)
            sim.finish()
            if field.verifiedPot(sim.report,probe) { qualities += continuation(afterPot(sim,field)) }
            else if sim.report.potted.contains(0) { qualities -= 0.5 }
        }
        return qualities / 2
    }

    private mutating func attack(_ field: Field) -> Plan? {
        var lines = field.lines(banking: false)
        // A bank is a genuine alternative, especially for a doubles specialist.
        // Most players only consider it when there is no inviting direct line.
        var doubleChance = style == .bank ? 0.32 : 0.17
        var lookForDouble = style == .bank || (skill > 0.36 && !lines.contains { chance($0) > 0.27 })
        if let profile {
            doubleChance += 0.12 * profile.doubles
            if profile.doubles > 0.50 && !lines.contains(where: { chance($0) > 0.60 }) { lookForDouble = true }
        }
        let ontoGold = field.target == 7 && field.live.contains { $0.id == Table.goldID }
        let mustScore = (lateDeficit > 0 && timePressure >= 0.70) || ontoGold
        if mustScore && !lines.contains(where: { chance($0) > 0.45 }) {
            lookForDouble = true
            doubleChance = 1
        }
        if lookForDouble && random.uniform() < doubleChance {
            lines += field.lines(banking: true)
        }
        var threshold = 0.11 + skill * 0.17 + safetyBias + 0.095 * random.normal()
        if let profile { threshold -= (field.target >= 2 ? 0.04 : 0.10) * profile.aggression }
        // Tour players compare an actual safety with the best playable
        // attack below. Don't throw away every difficult pot up front.
        if visit != nil { threshold = 0.055 }
        var candidates: [(Line, Double)] = []
        for lane in lines {
            let odds = chance(lane)
            let bias = preference(lane)
            if !mustScore && odds + 0.5 * bias < max(0.01, threshold) { continue }
            let reward = field.target == 0 ? Double(Table.value(lane.id)) / 7 : 0
            var urgency = (0.12 + skill * 0.10) * reward + 0.075 * lane.cosine
            if field.target == 0 && lateDeficit > 0 && timePressure > 0 {
                // A cheap colour that leaves the striker behind may cost
                // the match. A tie at least earns a sudden-death attempt.
                let points = Table.value(lane.id)
                let bonus = points > lateDeficit ? 1.65 : (points == lateDeficit ? 1.18 : 0)
                urgency += timePressure * (bonus + 0.20 * reward)
            }
            if let profile { urgency += 0.16 * profile.black * reward }
            let judgment = random.normal() * (0.075 - 0.056 * skill)
            let cost = 0.035 * lane.cueRun + 0.014 * lane.objectRun
            if let visit {
                if field.target == 0 {
                    let points = Table.value(lane.id)
                    if points < visit.minimumColour { urgency -= 0.84 }
                    if points == 7 && visit.goal == .maximum { urgency += 0.42 }
                    if visit.goal == .century {
                        if visit.run + visit.left - 7 + points < 100 { urgency -= 0.28 }
                        else if visit.run + points >= 100 { urgency += 0.11 }
                        else { urgency += 0.08 * reward }
                    }
                }
                let clean = min(1,lane.tolerance/0.0036)
                let weight = lane.tactic == .bank ? 1.0 : 0.62
                let score = odds + weight * bias + urgency + 0.09 * clean - cost + judgment
                candidates.append((lane,score))
            } else {
                candidates.append((lane, odds + bias + urgency - cost + judgment))
            }
        }
        if candidates.isEmpty { return nil }
        candidates.sort { $0.1 > $1.1 }

        let ordered = field.target >= 2 && (field.target < 7 || ontoGold)
        let toColours = field.target == 0 && !field.live.contains { $0.value == 1 }
        let clearance = ordered || toColours
        var weight = clearance ? 0.42 + 0.19 * skill : 0.045 + skill * 0.25 + (style == .position ? 0.11 : 0)
        if let profile { weight += (clearance ? 0.05 : 0.16) * profile.position }
        if let visit {
            weight = clearance ? 0.60 : 0.32 + 0.22 * visit.quality + 0.10 * (profile?.position ?? 0)
        }
        if timePressure > 0 { weight *= 1 - 0.91*timePressure }
        let clusters = visit == nil || clearance ? [] : field.clusteredReds
        let count = min(candidates.count, planningDepth + 1)
        var future = self
        future.continuing = true
        var routes: [Route] = []
        var current = -Double.infinity
        for (lane, priority) in candidates.prefix(count) {
            if priority + weight * (visit == nil ? 1.25 : 1.65) < current { break }
            var options = paces(lane,clearance:clearance)
            if ontoGold {
                // Leave the cue along the bottom rail for a straight gold
                // rather than parking beside the black as in a normal frame.
                for pace in [3.85,4.30,4.80,5.25,5.75] {
                    options += [lane.stroke(speed:pace,top:-0.80),lane.stroke(speed:pace,top:0.50)]
                }
            }
            for plan in options {
                var sim = Physics(balls: field.balls, shot: plan.shot)
                sim.finish()
                guard field.verifiedPot(sim.report, plan) else { continue }
                let after = afterPot(sim,field)
                let position = future.continuation(after)
                let tip = abs(plan.shot.spin.y)
                let difficulty = (0.025 + 0.04 * lane.demands.bridge) * tip + 0.015 * plan.shot.power
                let exposure = lane.exposed && !clearance ? field.inOffRisk(plan) : 0
                var merit = priority + weight * position - difficulty - (0.30 + 0.12 * skill) * exposure
                if let profile, !clearance {
                    merit += 0.045 * profile.pace * clamp((plan.shot.speed - 1.95) / 1.25, -1, 1)
                }
                if visit != nil,let after {
                    // A cue ball crossing several cushions or moving a colour
                    // has a narrower practical route than a short natural roll.
                    let impact = field.cue + plan.shot.direction * lane.cueRun
                    let rails = sim.report.rails.filter { $0==0 }.count
                    let travel = min(2,(after.cue-impact).len) + 0.55 * Double(rails)
                    let movedColour = field.live.contains { b in
                        b.value > 1 && b.id != lane.id && (sim.balls[b.id].p-b.p).len2 > 0.0064
                    }
                    let economy = 0.022 + 0.014 * (profile?.position ?? 0)
                    merit -= economy * travel + (movedColour ? 0.042 : 0)
                }
                var developed = false
                if !clusters.isEmpty && position > 0.52 {
                    let released = clusters.filter { ball in
                        let b = sim.balls[ball.id]
                        return b.on && (b.p - ball.p).len2 > 0.075 * 0.075
                    }.count
                    if released >= 2 {
                        developed = true
                        // Open the knot while there is a loose red to fall
                        // back on. Do not reward scattering balls at random.
                        merit += min(0.14,0.025 * Double(released)) * min(1,position)
                    }
                }
                routes.append(Route(plan:plan,lane:lane,merit:merit,position:position,after:after,developed:developed))
                current = max(current, merit)
            }
        }
        guard var choice = routes.max(by: { $0.merit < $1.merit }) else { return nil }
        if let visit {
            return masterAttack(field,visit,routes,weight:weight)
        }
        // Position specialists also compare nearby pace errors during the
        // red phase to avoid losing the next pot for a few centimetres.
        if clearance || (field.target < 2 && (profile?.position ?? 0) >= 0.80) {
            var best = -Double.infinity
            var seen: [V] = []
            for route in routes.sorted(by: { $0.merit > $1.merit }) {
                guard let after = route.after else { continue }
                if seen.contains(where: { ($0 - after.cue).len < 0.07 }) { continue }
                seen.append(after.cue)
                let stable = future.shapeMargin(route,field)
                let forecast = clearance && (skill >= 0.46 || style == .position) ? future.lookAhead(after) : route.position
                let merit = route.merit + weight * (0.40 * (stable - route.position)
                    + 0.45 * (forecast - route.position))
                if merit > best { best = merit; choice = route }
                if seen.count >= 2 + Int(skill * 3.5) { break }
            }
        }
        selected = choice.lane
        return choice.plan
    }

    /// After a warning, do not persist with a wafer-thin gap between two
    /// colours. Use the safest broad contact that the player can actually see.
    private mutating func clearContact(_ field: Field) -> Plan? {
        var best: (Plan,Double)?
        for ball in field.legal {
            let line = ball.p - field.cue
            let distance = line.len - Table.d
            guard distance > 0,field.clear(field.cue,field.cue+line.unit*distance,skipping:ball.id) else {continue}
            for offset in [0.0,0.32,-0.32] {
                let yaw = line.yaw + asin(offset*Table.d/line.len)
                let end = field.cue + V.dir(yaw)*distance
                guard field.clear(field.cue,end,skipping:ball.id) else {continue}
                let space = field.live.filter { $0.value != ball.value }.map {
                    pathDistanceSquared($0.p,field.cue,end)
                }.min() ?? 1
                let width = clamp((sqrt(space) - Table.d)/0.013,0,1)
                let speed = launchSpeed(distance:distance,arrival:0.83)
                let shot = Shot(yaw:yaw,power:Shot.power(forSpeed:speed))
                var sim=Physics(balls:field.balls,shot:shot)
                sim.finish()
                let p=Plan(shot:shot,ball:ball.id,pocket:nil,tactic:.safety)
                guard field.legalStroke(sim.report,p),sim.report.potted.isEmpty else {continue}
                let score = width - 0.10 * abs(offset) + 0.25 * leave(sim,field).control
                if score > (best?.1 ?? -.infinity) {best=(p,score)}
            }
        }
        // A technically visible centre can fit between two colours with
        // less than a millimetre to spare. The pack is often much wider off
        // a cushion. The usual read and execution errors still apply.
        if (best?.1 ?? -1) < 0.30 {
            var highest = 0.52
            for route in CushionSearch(balls:field.balls,target:field.target).routes().prefix(32) {
                let sigma = route.dispersion(read:readError(route),cue:aimSigma)
                let chance = route.contactEstimate(sigma:sigma)
                guard chance > highest else {continue}
                let p = Plan(shot:route.shot,ball:route.target,pocket:nil,tactic:.escape)
                var sim = Physics(balls:field.balls,shot:p.shot)
                sim.finish()
                if field.legalStroke(sim.report,p) && sim.report.potted.isEmpty {
                    cushion=route
                    highest=chance
                    best=(p,chance)
                }
            }
        }
        return best?.0
    }

    // Rehearsed break-off: clip an outside red, turn the white off the
    // top and side cushions, and try to finish behind the baulk colours.
    private mutating func breakOff(_ field: Field) -> [Plan] {
        let wing = field.cue.x >= 0 ? 1.0 : -1.0
        guard let outside = field.legal.max(by: { $0.p.x * wing < $1.p.x * wing }) else { return [] }
        let d = outside.p - field.cue
        var choices: [(Double, Plan)] = []
        for edge in [0.63, 0.68, 0.75, 0.80] {
            let angle = asin(clamp(edge * Table.d / max(d.len, Table.d), -1, 1))
            let yaw = d.yaw + wing * angle
            for (speed, english) in [(3.55,0.58), (3.82,0.64), (4.08,0.05), (3.90,0.30)] {
                let side = wing * english
                let shot = Shot(yaw: yaw + 0.012 * side, power: Shot.power(forSpeed: speed), spin: V(side,0))
                let plan = Plan(shot: shot, ball: outside.id, pocket: nil, tactic: .safety)
                choices.append((random.uniform() - abs(edge - 0.69), plan))
            }
        }
        choices.sort { $0.0 > $1.0 }
        return choices.map(\.1)
    }

    // These choices are directions at the striker's end, not hand-picked
    // outcomes. A skim opens less of the pack than a full-ball contact.
    private mutating func containingLines(_ field: Field) -> [Plan] {
        var options: [(Double, Plan)] = []
        if field.opening { return breakOff(field) }
        for object in field.legal {
            let d = object.p - field.cue
            let centre = d.yaw
            guard d.len >= Table.d - 1e-6 else { continue }
            let offsets = [-0.88,-0.74,-0.52,-0.28,0,0.28,0.52,0.74,0.88]
            var pace = style == .safety ? [0.48,0.76,1.06,1.42] : [0.66,1.18]
            // Needing a penalty, a firmer stroke can move the pink across
            // the black or send the white back into the baulk colours.
            if needsSnookers && style != .safety { pace.append(1.42) }
            for edge in offsets {
                let angle = asin(clamp(edge * Table.d / d.len, -1, 1))
                let yaw = centre + angle
                let run = max(0, d.len * cos(angle) - Table.d * sqrt(1 - edge * edge))
                let ghost = field.cue + V.dir(yaw) * run
                guard abs(ghost.x) <= Table.w - Table.r + 1e-6, abs(ghost.y) <= Table.l - Table.r + 1e-6,
                      field.clear(field.cue, ghost, skipping: object.id, gap: 0.00004) else { continue }
                let glancing = abs(edge)
                for length in pace {
                    let arrival = length + 0.18 * glancing
                    let speed = launchSpeed(distance: run, arrival: arrival)
                    let shot = Shot(yaw: yaw, power: Shot.power(forSpeed: speed))
                    let plan = Plan(shot: shot, ball: object.id, pocket: nil, tactic: .safety)
                    let score = random.uniform() + 0.38 * glancing - 0.06 * run
                    options.append((score, plan))
                }
            }
        }
        options.sort { $0.0 > $1.0 }
        return options.map(\.1)
    }

    /// Compare the chance of making the first contact with the cost of
    /// leaving a starter. With multiple reds a broad route into the pack
    /// can be easier to hit but worse for safety than a soft single red.
    private mutating func escape(_ field: Field, budget: Int) -> Plan? {
        let candidates = CushionSearch(balls: field.balls, target: field.target).routes()
        // Early on, opening up a pack can cost the frame. As reds disappear,
        // the cost of a penalty rises. Weight contact more after a retake,
        // especially when the opponent already needs snookers.
        // Collingwood (2022) §4.5.3, doi:10.17635/lancaster/thesis/1679.
        let reds = field.live.filter { $0.value == 1 }.count
        let late = clamp((7 - Double(reds)) / 6, 0, 1)
        let cover = (profile?.cover ?? 0) + (style == .safety ? 0.45 : 0)
        let contain = (protectingLead ? 0.27 : 0.94 - 0.37 * late) * (1 + 0.10 * cover)
        let contact = (protectingLead ? 1.10 : 0.39 + 0.32 * late) + 0.16 * Double(min(3, retries))
        typealias Candidate = (route: CushionRoute, plan: Plan, merit: Double, sigma: Double)
        var assessed: [Candidate] = []
        for route in candidates.prefix(budget) {
            let plan = Plan(shot: route.shot, ball: route.target, pocket: nil, tactic: .escape)
            guard let trial = inspect(plan, field) else { continue }
            let sigma = route.dispersion(read: readError(route), cue: aimSigma)
            let reliability = route.contactEstimate(sigma: sigma)
            let merit = trial.score * contain + contact * reliability - 0.26 * route.cost
            assessed.append((route, plan, merit, sigma))
        }
        // Check four nearby lines and paces for fouls and easy starters.
        // The actual stroke error is drawn only afterwards.
        var top: Candidate?
        for var item in assessed.sorted(by: { $0.merit > $1.merit }).prefix(2 + Int(skill * 3)) {
            if let top, top.merit >= item.merit { break }
            for side in [-1.0, 1.0] {
                for pace in [-1.0, 1.0] {
                    var probe = item.plan.shot
                    probe.yaw += side * item.sigma * (side == pace ? 0.88 : 0.43)
                    probe.power = Shot.power(forSpeed: probe.speed * (1 + pace * (0.06 - 0.04 * skill)))
                    var sim = Physics(balls: field.balls, shot: probe)
                    sim.finish()
                    if !field.legalStroke(sim.report, item.plan) {
                        item.merit -= (sim.report.potted.contains(0) ? 0.20 : 0.05) + 0.08 * skill
                    } else if sim.report.potted.isEmpty {
                        let danger = max(0, -leave(sim, field).control)
                        item.merit -= contain * (0.09 + 0.095 * skill) * danger
                    }
                }
            }
            if item.merit > (top?.merit ?? -Double.infinity) { top = item }
        }
        if let top { cushion = top.route; return top.plan }
        if let first = candidates.first {
            cushion = first
            return Plan(shot: first.shot, ball: first.target, pocket: nil, tactic: .escape)
        }
        return nil
    }

    /// A rebound is less predictable than a straight pot even at elite
    /// level. Retakes help calibrate the read, but cannot reveal a perfect
    /// line. These coefficients model uncertainty, not observed tour rates.
    private func readError(_ route: CushionRoute) -> Double {
        let skillError = 0.011 + 0.017 * (1 - skill)
        let feedback = 0.66 + 0.34 / sqrt(1 + 1.50 * Double(min(4, retries)))
        let trained = style == .safety || style == .bank ? 0.91 : 1.0
        let reach = clamp(0.88 + (route.length - 1.65) * 0.21, 0.88, 1.30)
        return skillError * route.complexity * feedback * trained * reach
    }

    private struct Leave {
        let control: Double
        let cover: Double
    }

    /// Minimise the largest gap to a screening colour across *all* balls on.
    /// The continuous gap attracts a line near cover. The official two-edge
    /// test decides whether it actually hides a ball. Neither guarantees that
    /// the delivered stroke will leave the white in this small landing area.
    private func leave(_ sim: Physics, _ field: Field) -> Leave {
        let next = field.target == 0 ? (field.live.contains(where: { $0.value == 1 }) ? 1 : 2) : field.target
        let after = Field(balls: sim.balls, target: next)
        let closest = after.legal.map { ($0.p - after.cue).len }.min() ?? 0
        let distance = min(1, closest / 2.6)
        let cushion = min(Table.w - abs(after.cue.x), Table.l - abs(after.cue.y))
        let awkward = clamp((0.16 - cushion) / 0.14, 0, 1)
        let chanceLeft = after.lines(banking: false).map { chance($0) }.max() ?? 0
        let baulk = field.opening ? clamp((-after.cue.y - 0.6) * 0.65, -0.5, 0.65) : 0
        var control = 0.30 * distance + 0.13 * awkward - 0.74 * chanceLeft + baulk
        if let profile { control += 0.10 * profile.cover * (awkward - distance) }
        guard !after.legal.isEmpty, after.legal.count < after.live.count,
              sim.report.potted.isEmpty else { return Leave(control:control,cover:0) }
        let blockers = after.live.filter { $0.value != next }
        var widest = 0.0
        for object in after.legal {
            var nearest = Double.infinity
            let delta = object.p - after.cue
            for shield in blockers {
                let along = (shield.p - after.cue).dot(delta)
                guard along > 0 && along < delta.len2 else { continue }
                nearest = min(nearest,pathDistanceSquared(shield.p,after.cue,object.p))
            }
            widest = max(widest,nearest)
        }
        let screened = Frame.isSnookered(balls: sim.balls, target: next)
        // A centre hidden by a full diameter is less fragile than a single
        // blocked outside edge. Near misses provide a gradient to refine.
        let radius = Table.d * (screened ? 1.10 : 2.50)
        let merit = (screened ? 0.62 : 0) + 0.38 * exp(-widest / (radius * radius))
        return Leave(control:control,cover:merit)
    }

    private struct Safety {
        let plan: Plan
        let layout: Leave
        let read: Double
        var score: Double { layout.control + read }
    }

    private mutating func inspect(_ plan: Plan, _ field: Field) -> Safety? {
        var sim = Physics(balls: field.balls, shot: plan.shot)
        sim.finish()
        guard field.legalStroke(sim.report, plan) else { return nil }
        // Especially on pink, potting it while more than 13 behind gives
        // the other player the frame. Avoid such "safeties" entirely.
        guard !needsSnookers || sim.report.potted.isEmpty else { return nil }
        let imperfectRead = (0.19 - 0.15 * skill) * random.normal()
        return Safety(plan:plan, layout:leave(sim,field), read:imperfectRead)
    }

    private func hidingValue(_ option: Safety) -> Double {
        if needsSnookers { return 0.25 * option.score + 1.55 * option.layout.cover }
        var weight = 0.20 + 0.18 * skill + 2.4 * safetyBias
        if let profile { weight += 0.22 * profile.cover }
        return option.score + weight * option.layout.cover
    }

    /// Once a promising screen has been identified, vary the pace and
    /// contact thickness around that intention, without sampling the actual
    /// stroke error. A normal containing return still has value if cover is
    /// impractical. When penalties are needed it becomes the last resort.
    private mutating func hide(_ lines: [Safety], _ field: Field) -> Plan? {
        let sorted = lines.sorted { hidingValue($0) > hidingValue($1) }
        guard var best = sorted.first, !field.opening,
              needsSnookers || best.layout.cover > (style == .safety ? 0.06 : 0.18)
        else { return nil }
        let depth = needsSnookers ? 2 + Int(skill * 3) : (style == .safety ? 2 : 1)
        let iterations = needsSnookers ? 2 : (skill > 0.50 || style == .safety ? 1 : 0)
        for line in sorted.prefix(depth) {
            var trial = line
            for step in 0..<iterations {
                let plan = trial.plan
                let distance = field.live.first(where: { $0.id == plan.ball }).map { ($0.p - field.cue).len } ?? 1
                let delta = step == 0 ? 1.0 : 0.45
                for sign in [-1.0,1.0] {
                    for adjustAim in [false,true] {
                        var probe = plan
                        if adjustAim {
                            probe.shot.yaw += sign * delta * 0.005 / max(0.16,distance)
                        } else {
                            probe.shot.power = Shot.power(forSpeed:plan.shot.speed * (1 + sign * delta * 0.095))
                        }
                        if let option = inspect(probe,field), hidingValue(option) > hidingValue(trial) {
                            trial = option
                        }
                    }
                }
                if hidingValue(trial) > hidingValue(best) { best = trial }
            }
        }
        guard needsSnookers || best.layout.cover >= 0.24 else { return nil }
        seeksCover = true
        return best.plan
    }

    private mutating func defend(_ field: Field) -> Plan {
        let visible = containingLines(field)
        var budget = 3 + Int(11 * skill) + (style == .safety ? 13 : 0) + (needsSnookers ? 8 + Int(7 * skill) : 0)
        if let profile, !field.opening { budget += Int(5 * max(0, profile.cover)) }
        var lines: [Safety] = []
        for plan in visible.prefix(budget) {
            if let option = inspect(plan,field) { lines.append(option) }
        }
        if let covered = hide(lines,field) { return covered }
        if let pick = lines.max(by: { $0.score < $1.score }) { return pick.plan }
        if let kick = escape(field,budget:budget+8) {return kick}
        if let touch = visible.first { return touch }
        let nearest = field.legal.min { ($0.p - field.cue).len2 < ($1.p - field.cue).len2 }
        let aim = (nearest?.p ?? .zero) - field.cue
        return Plan(shot: Shot(yaw: aim.yaw), ball: nearest?.id ?? 1, pocket: nil, tactic: .escape)
    }

    /// The white is only repositioned through the referee's placement API.
    /// No table change is made to the caller until it commits the plan.
    private mutating func positionWhite(_ frame: inout Frame) {
        let current = Field(balls: frame.balls, target: frame.target)
        if current.opening && !frame.handAnywhere {
            let sign = random.uniform() < 0.5 ? 1.0 : -1.0
            frame.place(V(sign * Table.cue.x, Table.cue.y))
            return
        }
        var options = [current.cue, Table.cue, V(-Table.cue.x, Table.cue.y)]
        let steps = 5 + Int(8 * skill)
        for i in 0...steps {
            let a = Double(i) * .pi / Double(steps)
            for radius in [0.137, 0.284] {
                options.append(V(radius * cos(a), Table.baulk - radius * sin(a)))
            }
        }
        if frame.handAnywhere {
            // Start behind a clear pot. A small angle gives the player a
            // choice of stun or follow for the next ball after this one.
            var approaches: [(distance:Double, centre:V, axis:V)] = []
            for ball in current.legal {
                for pocket in Table.pockets {
                    let axis = ball.p - pocket
                    guard current.clear(ball.p,pocket,skipping:ball.id) else { continue }
                    approaches.append((axis.len,ball.p,axis.unit))
                }
            }
            for (_, centre, axis) in approaches.sorted(by: { $0.distance < $1.distance }).prefix(10) {
                let line: V = centre + axis*0.32
                let offset: V = axis.perp*0.10
                options.append(centre + axis*0.36)
                options.append(centre + axis*0.16)
                options.append(line + offset)
                options.append(line - offset)
            }
        }
        var bestPoint = current.cue, bestScore = -Double.infinity
        var trial = frame
        for p in options where trial.place(p) {
            let table = Field(balls: trial.balls, target: trial.target)
            var score = table.legal.contains {
                table.clear(p, $0.p, skipping: $0.id)
            } ? 0.06 : 0
            for line in table.lines(banking: false) {
                score = max(score, chance(line) + preference(line) + 0.12 * line.cosine)
            }
            score += (0.08 - 0.055*skill) * random.normal()
            if score > bestScore { bestPoint = p; bestScore = score }
        }
        frame.place(bestPoint)
    }

    private mutating func freeBallAttack(_ frame: Frame, _ field: Field) -> Plan? {
        let colours = Field(balls: field.balls, target: 0)
        let regular = field.lines(banking: false).map { chance($0) }.max() ?? 0
        // With penalties needed, declining a free ball to pot the real
        // pink can give the frame away immediately.
        let required = needsSnookers ? 0.15:max(0.15, regular + 0.035)
        let options = colours.lines(banking: false).filter {
            Table.value($0.id) != field.target && chance($0) > required
        }.sorted { chance($0) > chance($1) }
        for lane in options.prefix(planningDepth + 1) {
            var plan = lane.plan()
            var sim = Physics(balls: field.balls, shot: plan.shot)
            sim.finish()
            var after = frame
            let r = after.apply(sim.report, balls: sim.balls, freeBall: plan.ball)
            if r.points > 0 && sim.report.first.contains(plan.ball) && sim.report.potted.contains(plan.ball) {
                plan.freeBall = plan.ball
                return plan
            }
        }
        return nil
    }

    /// A player touching the ball on must play away without moving it. This
    /// safety can be legal without a subsequent object contact.
    private mutating func playAway(_ frame: Frame, _ field: Field) -> Plan? {
        let touching = frame.touching
        guard let ball = touching.first else { return nil }
        let away = (field.cue - frame.balls[ball].p).yaw
        var best: (Double, Plan)?
        for i in -5...5 {
            let angle = away + Double(i)*0.27
            guard touching.allSatisfy({ (field.cue - frame.balls[$0].p).dot(V.dir(angle)) > 0 }) else { continue }
            let shot = Shot(yaw: angle, power: Shot.power(forSpeed: 0.84))
            var sim = Physics(balls: field.balls, shot: shot)
            sim.finish()
            var after = frame
            let r = after.apply(sim.report, balls: sim.balls, nominated: field.target == 0 ? ball : nil)
            guard r.penalty == 0 else { continue }
            let plan = Plan(shot: shot, ball: ball, pocket: nil, tactic: .safety)
            let layout = leave(sim, field)
            let merit = layout.control + (needsSnookers ? 1.55 : 0.32) * layout.cover
            if best == nil || merit > best!.0 { best = (merit, plan) }
        }
        if best != nil && needsSnookers { seeksCover = true }
        return best?.1
    }

    /// With just one attempt, a speculative pot beats a safety. Evaluate
    /// nominal shots at the real table, then deliver once with normal error.
    private mutating func finishAttempt(_ field: Field) -> Plan {
        let gold = field.target == 8
        var lines = field.lines(banking:false)
        if gold { lines += field.lines(banking:true) }
        lines.sort { chance($0)+preference($0) > chance($1)+preference($1) }
        var choice: Plan?
        for lane in lines {
            let options = [lane.plan(), lane.plan(top:0.25,terminal:0.85),
                           lane.plan(top:-0.35,terminal:0.52), lane.plan(top:0,terminal:1.22)]
            for plan in options {
                var sim = Physics(balls:field.balls,shot:plan.shot)
                sim.finish()
                guard field.verifiedPot(sim.report,plan), gold || sim.report.directBlue else { continue }
                selected = lane
                choice = plan
                break
            }
            if choice != nil { break }
        }
        if choice == nil && gold { choice = Self.goldenDouble(field,proofOnly:false) }
        if choice == nil, let lane = lines.first {
            selected = lane
            choice = lane.plan()
        }
        let id = gold ? Table.goldID : 19
        let pocket = field.cue.x > 0 ? 4 : 5
        let point = field.balls[id].p
        let ghost = point-(Table.pockets[pocket]-point).unit*Table.d
        let plan = choice ?? Plan(shot:Shot(yaw:(ghost-field.cue).yaw,power:0.56),
                                  ball:id,pocket:pocket,tactic:.direct)
        // Even a neutral player can demonstrate the intended single-ball
        // route in practice, independently of their actual cue error.
        insight = MasterPlan(intended:plan,reason:.straight,goal:gold ? .maximum : .frame,
                             difficulty:(selected.map(chance) ?? 0) > 0.56 ? 1 : 2)
        return deliver(plan,on:field)
    }

    /// When the gold is frozen to the short rail and the cue is near
    /// the centre line, the direct cut is impossible. Test crossing doubles
    /// into the far corner. Keep the called pocket even on the actual miss.
    static func goldenDouble(_ field: Field, proofOnly: Bool) -> Plan? {
        guard field.balls.indices.contains(Table.goldID), field.balls[Table.goldID].on else { return nil }
        let point = field.balls[Table.goldID].p
        guard abs(point.y-Table.spot(8).y) < 0.01 else { return nil }
        let sign = field.cue.x > point.x ? -1.0 : 1.0
        let pocket = sign < 0 ? 5 : 4
        var fallback: Plan?
        for offset in 0...18 {
            let angle = 0.81 + (offset % 2 == 0 ? 1 : -1) * 0.009 * Double((offset+1)/2)
            let normal = V(sign*cos(angle), -sin(angle))
            let approach = point-normal*Table.d-field.cue
            let cut = approach.unit.dot(normal)
            guard cut > 0.5 else { continue }
            let speed = min(6.0,3.8/cut)
            let shot = Shot(yaw:approach.yaw,power:Shot.power(forSpeed:speed))
            let plan = Plan(shot:shot,ball:Table.goldID,pocket:pocket,tactic:.bank)
            var sim = Physics(balls:field.balls,shot:shot)
            sim.finish()
            if field.verifiedPot(sim.report,plan) { return plan }
            if fallback == nil && field.legalStroke(sim.report,plan) { fallback = plan }
        }
        return proofOnly ? nil : fallback
    }

    mutating func choose(_ original: Frame, secondsLeft: Double? = nil) -> Plan {
        prepare(original)
        if original.special == .shootout, !original.blueDecider, let secondsLeft {
            lateDeficit = original.scores[1-original.turn]-original.scores[original.turn]
            timePressure = clamp((26-secondsLeft)/20,0,1)
        }
        var frame = original
        if frame.inHand { positionWhite(&frame) }
        let field = Field(balls: frame.balls, target: frame.target,
                          shootout:frame.special == .shootout, fromHand:frame.handAnywhere)
        // Keep the last red or a colour as a snookering ball. Finish the
        // colour after a red first so the remaining points are not wasted.
        needsSnookers = frame.target != 0 && field.live.count > 1 && frame.snookersNeeded(by:frame.turn,usingFreeBall:false)>0
        protectingLead = frame.snookersNeeded(by:1-frame.turn)>0
        var pick: Plan
        if frame.blueDecider || frame.target == 8 {
            pick = finishAttempt(field)
        } else if frame.freeBallAvailable, let free = freeBallAttack(frame, field) {
            pick = deliver(free, on: field)
        } else if let away = playAway(frame, field) {
            if visit != nil { insight = MasterPlan(intended:away, reason:.touching) }
            pick = deliver(away, on: field)
        } else if visit != nil,frame.missWarning,let contact = clearContact(field) {
            insight = MasterPlan(intended:contact,reason:.warning)
            pick = deliver(contact,on:field)
        } else {
            pick = choose(field)
        }
        if frame.inHand && field.cue != original.balls[0].p {
            pick.cuePlacement = field.cue
            insight?.intended.cuePlacement = field.cue
        }
        return pick
    }

    mutating func choose(_ field: Field) -> Plan {
        var pick: Plan
        if !field.opening, !needsSnookers, let offensive = attack(field) { pick = offensive }
        else { pick = defend(field) }
        if let visit, pick.pocket != nil,
           !(field.target == 7 && field.live.contains { $0.id == Table.goldID }) {
            pick = compareSafety(pick,field,visit)
        }
        return deliver(pick, on: field)
    }

    mutating func deliver(_ intention: Plan, on field: Field) -> Plan {
        if visit != nil && insight == nil {
            let why: ShotReason
            if intention.freeBall != nil { why = .freeBall }
            else if intention.tactic == .escape { why = .escape }
            else if field.opening { why = .opening }
            else if needsSnookers { why = .penalties }
            else if seeksCover { why = .cover }
            else { why = .noRoute }
            insight = MasterPlan(intended:intention,reason:why)
        }
        var pick = intention
        let point = field.live.first(where: { $0.id == pick.ball })?.p ?? .zero
        let distance = (point - field.cue).len
        let styleFactor = precision(pick.tactic, long: distance >= Table.l)
        let control = (1.0 - 0.82 * skill) * styleFactor
        var demand = field.opening ? 0.58 : 1 + 0.63 * max(0, distance - 1.20)
        var cueControl = control
        var tail = 0.044
        if pick.pocket != nil {
            let route = selected ?? field.lines(banking: pick.tactic == .bank).first {
                $0.id == pick.ball && $0.pocket == pick.pocket && abs($0.aimingYaw - pick.shot.yaw) < 0.00001
            }
            if let line = route {
                let shape = difficulty(line, pick.shot)
                demand = shape.aim
                if visit != nil,continuing {
                    let load = clamp((pick.shot.speed - 1.42)/1.85,0,1)
                    let minimum = 0.435 - 0.165 * skill + 0.082 * load
                    cueControl = max(cueControl,minimum)
                }
                cueControl *= shape.pace
                tail = 0.024 + 0.024 * (1 - skill) + 0.11 * shape.risk
            }
        }
        var angle = (pick.pocket == nil ? aimSigma : potSigma) * styleFactor * demand
        if pick.tactic == .escape, let cushion {
            angle = cushion.dispersion(read: readError(cushion), cue: angle)
            cueControl = hypot(cueControl, 0.16) * (1 + 0.14 * Double(cushion.rails) + 0.32 * cushion.bridge)
            tail += 0.018 * Double(cushion.rails)
        }
        let speed = pick.shot.speed * clamp(1 + 0.087 * cueControl * random.normal(), 0.68, 1.35)
        pick.shot.power = Shot.power(forSpeed: speed)
        // The occasional heavy error is an angular deviation, never a forced
        // miss. Even a poorly struck hanger may still fall.
        let deviation = random.uniform() < tail ? 2.7 : 1
        pick.shot.yaw += angle * deviation * random.normal()
        pick.shot.spin += V(0.051 * random.normal(), 0.12 * random.normal()) * cueControl
        pick.shot.spin /= max(1, pick.shot.spin.len)
        return pick
    }
}


private extension Field {
    var clusteredReds: [Ball] {
        let reds = live.filter { $0.value == 1 }
        guard reds.count >= 3 else { return [] }
        return reds.filter { b in
            reds.contains { $0.id != b.id && ($0.p - b.p).len2 < 0.0081 }
        }
    }
}

private extension Player {
    struct Reply {
        var value: Double = 0
        var next: Plan?
        var following: Int?
        var spare: Plan?
        var wide: Bool?
    }

    /// After a red, verify a real pot on a colour AND look for a red with
    /// that colour re-spotted. Reverse the sequence after a colour. Only
    /// shortlist distinct landing areas before doing this more expensive ply.
    func reply(_ after: Field, _ visit: BreakStrategy) -> Reply {
        let ordered = after.target >= 2
        let lanes = after.lines(banking:false).map {
            ($0, positionalValue($0,target:after.target))
        }.sorted { $0.1 > $1.1 }
        var best = Reply()
        let depth = ordered ? 2 : (visit.quality > 0.69 ? 3 : 2)
        for (lane,base) in lanes.prefix(depth) {
            if base * 1.16 < best.value { break }
            let options: [Plan]
            if ordered && after.target < 7 {
                options = paces(lane,clearance:true,forecast:true)
            } else {
                options = [lane.plan(),lane.plan(top:-0.55,terminal:0.77),
                           lane.plan(top:0.48,terminal:0.40),lane.stroke(speed:2.47,top:-0.68),
                           lane.plan(top:-0.32,terminal:0.35),lane.stroke(speed:2.93,top:0.61)]
            }
            for p in options {
                var second = Physics(balls:after.balls,shot:p.shot)
                second.finish()
                guard after.verifiedPot(second.report,p) else { continue }
                let board = afterPot(second,after)
                var third: Int?
                var value: Double = board == nil ? 1 : 0
                if let board {
                    for route in board.lines(banking:false) {
                        let score = positionalValue(route,target:board.target)
                        if score > value { value = score; third = route.id }
                    }
                }
                let simple = lane.simple ? 0.063 : 0
                let grade = base * (0.44 + 0.56 * min(1.23,value)) + simple
                if grade > best.value { best = Reply(value:grade,next:p,following:third) }
                if value > 1.16 || board == nil { break }
            }
        }
        return best
    }

    /// Try a slightly shorter and longer cue-ball finish. A leave is
    /// forgiving only if the SAME next ball and pocket remain inviting on
    /// both sides. Having an unrelated bailout is useful but not equivalent.
    private func landing(_ route: Route, _ field: Field, _ next: Plan?) -> (value: Double, wide: Bool) {
        var total = 0.0, retained = 0
        for sign in [-1.0,1.0] {
            var probe = route.plan
            let factor = sign * (0.052 - 0.026 * skill)
            probe.shot.power = Shot.power(forSpeed:probe.shot.speed * (1+factor))
            probe.shot.spin.y += factor
            probe.shot.yaw += sign * potSigma * 0.38
            var sim = Physics(balls:field.balls,shot:probe.shot)
            sim.finish()
            guard field.verifiedPot(sim.report,probe),let after = afterPot(sim,field) else {
                if sim.report.potted.contains(0) { total -= 0.50 }
                continue
            }
            var best = 0.0, same = 0.0
            for line in after.lines(banking:false) {
                let value = positionalValue(line,target:after.target)
                best = max(best,value)
                if line.id == next?.ball && line.pocket == next?.pocket {
                    same = value
                    if line.simple && chance(line) > 0.78 { retained += 1 }
                }
            }
            total += 0.62 * best + 0.38 * same
        }
        return (total/2,retained==2)
    }

    /// A spare red must have been loose before the shot and be a distinct,
    /// reachable, physically playable ball after the split and colour re-spot.
    func spareRed(_ before:Field, _ after:Field, primary:Plan) -> Plan? {
        guard after.target == 1 else {return nil}
        let choices = after.lines(banking:false).filter { lane in
            guard lane.id != primary.ball,lane.simple else {return false}
            let old = before.balls[lane.id].p
            return (old-after.balls[lane.id].p).len2 < 0.0025 && !before.live.contains {
                $0.id != lane.id && $0.value == 1 && ($0.p-old).len2 < 0.010
            }
        }.sorted { $0.tolerance > $1.tolerance }
        for candidate in choices.prefix(2) {
            let p = candidate.plan()
            var check = Physics(balls:after.balls,shot:p.shot)
            check.finish()
            if after.verifiedPot(check.report,p) {return p}
        }
        return nil
    }

    private mutating func masterAttack(_ field: Field, _ visit: BreakStrategy, _ routes: [Route], weight: Double) -> Plan? {
        var future = self
        future.continuing = true
        let ranked = routes.sorted { $0.merit > $1.merit }
        var seen = [(Int,V)]()
        var best = -Double.infinity
        var winner: Route?
        var outlook = Reply()
        for route in ranked {
            if route.merit + 0.25 * weight < best { break }
            var score = route.merit
            var reply = Reply()
            if let after = route.after {
                if seen.contains(where: { $0.0 == route.lane.id && ($0.1-after.cue).len2 < 0.004 }) { continue }
                seen.append((route.lane.id,after.cue))
                reply = future.reply(after,visit)
                let zone = future.landing(route,field,reply.next)
                score += weight * (0.41 * (zone.value - route.position) + 0.51 * (reply.value - route.position))
                if let p = reply.next {
                    reply.wide = zone.wide
                    reply.spare = future.spareRed(field,after,primary:p)
                    if zone.wide { score += 0.038 + 0.036 * (profile?.position ?? 0) }
                    if reply.spare != nil { score += route.developed ? 0.105 : 0.041 }
                } else { score -= 0.10 }
            }
            if score > best { winner = route; best = score; outlook = reply }
            if seen.count >= 2 + Int(2.4 * visit.quality) + (visit.goal == .maximum ? 2 : 0) { break }
        }
        guard let choice = winner else { return nil }
        selected = choice.lane
        let plan = choice.plan
        let odds = chance(choice.lane)
        let points = Table.value(plan.ball)
        let left = field.target == 1 ? visit.left - 8 : visit.left - (field.target == 0 ? 7 : points)
        let clinch = !visit.settled && visit.margin + points > left
        let primary: ShotReason
        if clinch { primary = .win }
        else if visit.minimumColour > 2 && points >= visit.minimumColour { primary = .points }
        else if choice.developed { primary = .develop }
        else if outlook.next != nil { primary = .shape }
        else { primary = .straight }
        let alternate = ranked.first { $0.plan.ball != plan.ball || $0.plan.pocket != plan.pocket } ??
            ranked.first { candidate in
                guard let a=choice.after,let b=candidate.after else {return false}
                return (a.cue-b.cue).len > 0.24
            }
        var goal = visit.goal
        if goal == .maximum && ((field.target == 0 && plan.ball != 21) ||
                               (field.target == 1 && outlook.next?.ball != 21)) { goal = .frame }
        if goal == .century && field.target == 0 && visit.run + left + points < 100 { goal = .frame }
        insight = MasterPlan(intended:plan,reason:primary,goal:goal,alternative:alternate?.plan,
                             next:outlook.next,following:outlook.following,
                             difficulty:odds < 0.45 ? 2 : (odds < 0.8 ? 1 : 0), opensReds:choice.developed,
                             insurance:outlook.spare,wideLanding:outlook.wide)
        return plan
    }

    /// Bracket a marginal pot at either jaw. These are deterministic probes
    /// outside the pocket, never the future error of the actual stroke.
    func costOfMiss(_ lane: Line, _ p: Plan, _ field: Field) -> (risk: Double, covers: Bool) {
        var danger = 0.0, examples = 0, tight = 0
        for sign in [-1.0,1.0] {
            var shot = p.shot
            shot.yaw = lane.bearing + sign * max(0.0006,lane.tolerance * 1.48)
            var sim = Physics(balls:field.balls,shot:shot)
            sim.finish()
            if field.verifiedPot(sim.report,p) { continue }
            examples += 1
            if !field.legalStroke(sim.report,p) { danger += 1; continue }
            let result = leave(sim,field)
            let risk = clamp(0.34 - result.control - 0.35 * result.cover,0,1)
            if risk < 0.31 { tight += 1 }
            danger += risk
        }
        return (examples == 0 ? 0.45 : danger/Double(examples),tight == 2)
    }

    /// An attacking specialist can decline an exposed long red and a safety
    /// specialist can take one on if their defensive alternative is worse.
    mutating func compareSafety(_ p: Plan, _ field: Field, _ visit: BreakStrategy) -> Plan {
        guard let lane = selected, let profile, let attack = insight else { return p }
        if lateDeficit > 0 && timePressure >= 0.70 { return p }
        let odds = chance(lane)
        guard odds < 0.81 || attack.next == nil && field.target < 2 && odds < 0.91 else { return p }
        var other = self
        other.selected = nil
        other.insight = nil
        let safe = other.defend(field)
        guard safe.tactic == .safety else { return p }
        var sim = Physics(balls:field.balls,shot:safe.shot)
        sim.finish()
        guard field.legalStroke(sim.report,safe), sim.report.potted.isEmpty else { return p }
        let layout = leave(sim,field)
        let miss = costOfMiss(lane,p,field)
        let long = clamp((lane.cueRun - 1.16)/1.06,0,1)
        let defence = clamp(0.40 + layout.control + (0.36 + 0.16*profile.cover)*layout.cover,0,1)
        let comfort = lane.tactic == .bank ? profile.doubles : (lane.tactic == .middle ? profile.middle : profile.long * long)
        // Compare a re-usable leave with the risk of putting the other player
        // straight in. A difficult black is not equivalent to an opening red.
        var threshold = 0.144 + 0.215 * defence + 0.16 * (miss.risk - 0.38)
        threshold -= 0.072 * profile.aggression + 0.027 * comfort
        // If the only safety actually sells out, even a cautious player
        // may as well take the pot on.
        if layout.control < -0.25 && layout.cover < 0.20 { threshold -= 0.10 }
        if attack.next == nil && field.target != 7 { threshold += 0.048 }
        if attack.next != nil && visit.building { threshold -= 0.055 }
        if field.target >= 2 || field.target == 0 { threshold -= 0.064 }
        if attack.reason == .win || attack.reason == .points { threshold -= 0.07 }
        if protectingLead && !continuing { threshold += 0.10 }
        if visit.settled && continuing { threshold -= 0.14 }
        if visit.margin < -visit.left/2 { threshold -= 0.045 }
        if timePressure > 0 { threshold += (lateDeficit < 0 ? 0.27 : -0.22)*timePressure }
        threshold += random.normal() * (0.072 - 0.028 * skill)
        if odds >= clamp(threshold,0.08,0.76) {
            insight?.alternative = safe
            insight?.twoWay = miss.covers
            if odds < 0.52 && attack.reason != .win && attack.reason != .points { insight?.reason = .counter }
            return p
        }
        selected = nil
        seeksCover = other.seeksCover
        let why: ShotReason = protectingLead ? .protect : (seeksCover ? .cover : .risk)
        insight = MasterPlan(intended:safe,reason:why,alternative:p,difficulty:attack.difficulty)
        return safe
    }
}

extension Opponent {
    /// A neutral assessment for the human player's initial view. Reuse the
    /// same physical jaws, first-contact clearances and tolerance calculation
    /// as the opponent, without that opponent's style, tactics or random error.
    /// A lane must work in the actual solver. Return no aiming angle or pace.
    static func openPots(_ frame: Frame) -> [(id: Int, pocket: Int, ease: Double)] {
        let field = Field(balls: frame.balls, target: frame.target)
        let judge = Player(skill: 0.25, style: .balanced, random: Dice(state: 0), profile: nil)
        return field.lines(banking: false).compactMap { line in
            guard let ease = judge.potEase(line, field) else { return nil }
            return (line.id, line.pocket, ease)
        }
    }
}

private extension Player {
    func potEase(_ line: Line, _ field: Field) -> Double? {
        // The nominal chance can saturate for two easy pots. Compare usable
        // aim margin, cut, bridge and both runs to separate them.
        let room = line.tolerance / (line.tolerance + 0.004)
        let demands = line.demands
        let open = 1 - 0.40 * demands.bridge - 0.35 * demands.traffic - 0.25 * demands.objectRail
        let length = 1 / (1 + 0.58 * line.cueRun + 0.35 * line.objectRun)
        let ease = 0.62 * chance(line) + 0.15 * room + 0.10 * line.cosine
            + 0.06 * open + 0.07 * length

        // Keep pots that require a stun or drag to hold the white, but
        // favour simple centre strikes. A hanger can be an in-off at
        // ordinary pace even when the object ball is almost certain to drop.
        var cost = 0.0
        var options = paces(line, clearance: false)
        if !line.exposed { options.append(line.plan(top: -0.50, terminal: 0.77)) }
        options.append(line.plan(top: 0.55, terminal: 0.42))
        for plan in options {
            var sim = Physics(balls: field.balls, shot: plan.shot)
            sim.finish()
            if field.verifiedPot(sim.report, plan) {
                let risk = line.exposed ? field.inOffRisk(plan) : 0
                return ease - cost - 0.19 * risk
            }
            if cost == 0 { cost = sim.report.potted.contains(0) ? 0.12 : 0.065 }
        }
        return nil
    }
}
