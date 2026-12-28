import Foundation

/// A stroke is adjudicated once, after all balls have come to rest. Points belong
/// to the striker, penalties to the other player. A miss is a *foul and a miss*,
/// not a missed pot. The physics report uses ball IDs throughout.
struct Ruling: Codable, Equatable {
    var points: Int = 0
    var penalty: Int = 0
    var message: String = ""
    var miss: Bool = false
}

enum SpecialRule: String, Codable {
    case gold, shootout
}

private struct ShootoutState: Codable, Equatable {
    var opener: Int
    var anywhere = false
    var blue = false
    var attempts = [0, 0]
    var pots = [0, 0]
}

/// Two-player, non-aggregate snooker. All values and coordinate tests are in
/// SI units. Both the user and computer feed this same referee.
/// Reference: WPBSA Official Rules (2024), Snooker §§2–3.
struct Frame: Codable, Equatable {
    var balls: [Ball]
    var scores = [0, 0]
    var turn: Int
    /// 1 = Reds; 0 = colour after a red; 2...7 = ordered clearance;
    /// 8 = the single gold attempt after a regulation maximum.
    var target = 1
    // Both fields decode as nil in saves from before the special events.
    private(set) var special: SpecialRule?
    private var shootout: ShootoutState?
    var goldOn: Bool { special == .gold && balls.indices.contains(Table.goldID) && balls[Table.goldID].on }
    var handAnywhere: Bool { inHand && shootout?.anywhere == true }
    var blueDecider: Bool { shootout?.blue == true }
    var blueAttempts: [Int] { shootout?.attempts ?? [0,0] }
    var bluePots: [Int] { shootout?.pots ?? [0,0] }
    var run = 0
    var high = [0, 0]
    var inHand = true
    private(set) var winner: Int?
    private(set) var freeBallAvailable = false
    private(set) var tieBreak = false
    /// Winner of the draw, while the choice of striker remains open.
    private(set) var blackChoice: Int?
    // Count only returns to an unchanged setup. This is distinct from the
    // three-miss warning which requires an available full-ball contact.
    private var restoredAttempts: Int?
    var retries: Int { clamp(restoredAttempts ?? 0,0,99) }
    private var fullMissCount = 0
    private var repeatAllowed = false
    private var replacementAllowed = false
    private var previousFullMiss = false
    private var drawSeed: UInt64
    // Distinct from the stroke RNG. A player's form persists for one
    // scoring visit, including after closing and reopening the match.
    var visitKey: UInt64 {
        drawSeed ^ (UInt64(truncatingIfNeeded:scores[turn]-run) &* 0x9e3779b97f4a7c15)
            ^ (UInt64(truncatingIfNeeded:scores[1-turn]) &* 0x94d049bb133111eb)
            ^ (turn == 1 ? 0xbf58476d1ce4e5b9 : 0)
    }
    private var bonusInBreak: Bool?
    var maximumLive: Bool {
        winner == nil && !tieBreak && !blueDecider && target != 8 && !freeBallAvailable
            && !(run > 0 && bonusInBreak == true) && run == 147 - remaining
    }

    // A free-ball red rules out a natural maximum for this visit, but
    // either player can still start a fresh 147 while all 15 reds remain.
    // Use the same test after a stroke, on replacement and when loading.
    private var keepGold: Bool {
        guard special == .gold, balls.indices.contains(Table.goldID),
              winner == nil, !tieBreak else { return false }
        return maximumLive || balls[1...15].allSatisfy(\.on)
    }

    private mutating func updateGold() {
        guard special == .gold, balls.indices.contains(Table.goldID) else { return }
        if !keepGold {
            balls[Table.goldID].on = false
        } else if !goldOn {
            // A foul can pocket the gold before any red has left the
            // table. A gold merely moved by a collision stays where it is.
            respot(Table.goldID)
        }
    }

    init(first: Int = 0, seed: UInt64 = 0x147, balls: [Ball] = Table.rack(),
         special: SpecialRule? = nil) {
        self.balls = balls
        turn = first == 1 ? 1 : 0
        drawSeed = seed
        self.special = special
        if special == .gold && balls.count == Table.goldID {
            self.balls.append(Ball(Table.goldID, Table.spot(8)))
        }
        if special == .shootout { shootout = ShootoutState(opener: turn) }
    }

    var missWarning: Bool { fullMissCount >= 2 && winner == nil }

    /// Maximum in one visit, including a nominated free ball if available.
    var remaining: Int {availablePoints(for:turn,usingFreeBall:true)}
    private func availablePoints(for player:Int,usingFreeBall:Bool) -> Int {
        if winner != nil || blueDecider { return 0 }
        // The conditional 20 is a bonus, unavailable in a chase. Adding
        // it to every red or to the clear-up would break the 147 test.
        if target == 8 { return goldOn && player == turn ? 20 : 0 }
        var reds = 0, colours = 0, top = 0
        for b in balls where b.on && b.id > 0 && b.id < Table.goldID {
            if b.value == 1 { reds += 1 } else {
                colours += b.value
                top = max(top, b.value)
            }
        }
        let table = (1+top)*reds+colours
        guard player==turn else {return table}
        let bonus = usingFreeBall && freeBallAvailable ? (target == 1 ? 1 + top : target) : 0
        return table + (target == 0 ? top : 0) + bonus
    }

    /// Estimate in standard foul values. Black, an in-off or a free ball
    /// may be worth more. Clearing for a tie keeps a re-spotted black alive.
    /// Only the incoming player can use their own free ball or colour bonus.
    func snookersNeeded(by player:Int,usingFreeBall:Bool=true) -> Int {
        guard winner == nil, target < 7, !blueDecider, (0...1).contains(player) else {return 0}
        let available=availablePoints(for:player,usingFreeBall:usingFreeBall)
        let deficit=max(0,scores[1-player]-scores[player]-available)
        let penalty=max(4,target)
        return (deficit+penalty-1)/penalty
    }

    /// An ordinary pot on the last pink can leave only black with a
    /// deficit over seven. A nominated free ball would be re-spotted.
    var mustKeepPink:Bool {
        target==6 && balls.indices.contains(21) && balls[21].on &&
            snookersNeeded(by:turn,usingFreeBall:false)>0
    }

    /// This is the computer player's sporting decision, never a referee
    /// ruling. A human may always continue while the frame is still live.
    var computerWouldConcede:Bool {
        guard winner == nil, special != .shootout, target != 0, run == 0, !freeBallAvailable else {return false}
        return snookersNeeded(by:turn)>3
    }

    private func on(_ b: Ball) -> Bool {
        b.id != 0 && b.on && Table.isOn(b.id, target:target)
    }

    var touching: [Int] {
        guard let cue = balls.first, cue.id == 0, cue.on else { return [] }
        return balls.compactMap { on($0) && Self.touches(cue.p, $0.p) ? $0.id : nil }
    }

    private static func touches(_ a: V, _ b: V) -> Bool {
        // Keep the numerical tolerance below the intentional gap in the pack.
        let d = Table.d + 1e-6
        return (a - b).len2 <= d*d
    }

    static func insideD(_ p: V) -> Bool {
        let rel = p - V(0, Table.baulk)
        return rel.y <= 1e-12 && rel.len2 <= Table.arc * Table.arc + 1e-12
    }

    private func vacant(_ point: V, ignoring id: Int? = nil) -> Bool {
        !balls.contains { $0.on && $0.id != id && Self.touches(point, $0.p) }
    }

    @discardableResult mutating func place(_ p: V) -> Bool {
        guard winner == nil, inHand, balls.first?.id == 0,
              (handAnywhere ? Self.onBed(p) : Self.insideD(p)),
              vacant(p, ignoring: 0) else { return false }
        balls[0] = Ball(0, p)
        return true
    }

    @discardableResult mutating func chooseBlack(_ player: Int) -> Bool {
        guard blackChoice != nil, winner == nil, player == 0 || player == 1 else { return false }
        turn = player
        blackChoice = nil
        return true
    }

    mutating func concede(_ player: Int) {
        guard winner == nil, player == 0 || player == 1 else { return }
        end(1 - player)
    }

    /// Call on the *post-stroke* frame. Passing the unmodified pre-stroke
    /// state makes it possible to undo positions without undoing penalty points.
    @discardableResult mutating func requestReplay(from prior: Frame, restore: Bool) -> Bool {
        guard winner == nil, repeatAllowed, turn == 1-prior.turn,
              scores[prior.turn] == prior.scores[prior.turn],
              (4...7).contains(scores[turn] - prior.scores[turn]),
              !restore || replacementAllowed else { return false }
        turn = prior.turn
        if restore {
            balls = prior.balls
            target = prior.target
            inHand = prior.inHand
            fullMissCount = previousFullMiss ? prior.fullMissCount + 1 : 0
            restoredAttempts = min(99,prior.retries+1)
        }
        run = 0
        freeBallAvailable = false
        // A foul ends the visit even when the opponent restores the layout.
        updateGold()
        repeatAllowed = false
        replacementAllowed = false
        previousFullMiss = false
        return true
    }

    private mutating func end(_ player: Int) {
        winner = player
        blackChoice = nil
        inHand = false
        freeBallAvailable = false
        repeatAllowed = false
        replacementAllowed = false
        fullMissCount = 0
        restoredAttempts = nil
        shootout?.anywhere = false
        if goldOn { balls[Table.goldID].on = false }
    }

    /// Every distinct potted ball counts once. The report records event order;
    /// the final on-table flags also cover a ball removed at the table boundary.
    @discardableResult mutating func apply(_ report: StrokeReport, balls final: [Ball],
                                          nominated: Int? = nil, freeBall: Int? = nil,
                                          direction: V? = nil) -> Ruling {
        guard winner == nil else { return Ruling(message: "本局已结束") }
        guard balls.first?.on == true, balls.count <= (special == .gold ? 23 : 22), balls.count == final.count,
              final.indices.allSatisfy({ balls[$0].id == $0 && final[$0].id == $0 }) else {
            return Ruling(message: "球位数据不完整")
        }
        if blueDecider { return attemptBlue(report, final:final) }
        if target == 8 { return attemptGold(report, final:final) }
        let was = self
        let striker = turn, other = 1 - turn
        let oldTarget = target
        let lastBlack = target == 7
        let contacts = report.first.filter { $0 > 0 && balls.indices.contains($0) && balls[$0].on }
        var pots = Set(report.potted.filter { balls.indices.contains($0) && balls[$0].on })
        for b in balls where b.on && !final[b.id].on { pots.insert(b.id) }

        func activeColour(_ id: Int?) -> Int? {
            guard let id, was.balls.indices.contains(id), (16...21).contains(id), was.balls[id].on else { return nil }
            return id
        }
        let free = activeColour(freeBall).flatMap {
            was.freeBallAvailable && !was.on(was.balls[$0]) ? $0 : nil
        }
        // A direct colour after a red is self-evident if left uncalled.
        let colour = oldTarget == 0 ? (activeColour(nominated) ?? activeColour(contacts.first) ?? touching.first) : nil
        let value = oldTarget == 0 ? colour.map(Table.value) ?? 7 : oldTarget
        func legal(_ id: Int) -> Bool {
            if id == 0 { return false }
            if let free, free == id { return true }
            if oldTarget == 0 { return id == colour }
            return Table.value(id) == oldTarget
        }
        let touchingBalls = balls.filter { b in
            b.on && b.id > 0 && Self.touches(b.p, was.balls[0].p)
        }
        // Playing away counts as touching the ball on. A later rebound onto
        // that same ball is legal. Initial direction disambiguates those cases.
        let push = touchingBalls.contains { b in
            guard contacts.contains(b.id) else { return false }
            if let direction { return (b.p - was.balls[0].p).dot(direction) > 1e-10 }
            return report.rails.first != 0
        }
        let away = !push && touchingBalls.contains { b in free.map { $0 == b.id } ?? legal(b.id) }
        // A split first hit on a red and a colour is a foul. Even under a
        // three-miss warning it does not qualify as a legal first contact.
        let firstOK = away || (!contacts.isEmpty && contacts.allSatisfy(legal) &&
                              (free.map(contacts.contains) ?? true))
        var foul: String?
        var involved = value
        func liability(_ id: Int) -> Int {
            if id == Table.goldID { return 4 }
            return id == free ? value : Table.value(id)
        }
        if !firstOK {
            involved = max(involved, contacts.map(liability).max() ?? 0)
            if contacts.isEmpty { foul = "未碰到目标球" }
            else if contacts.count > 1 { foul = "同时碰到不同目标" }
            else { foul = "先碰" + Table.names[Table.value(contacts[0])] }
        }
        if push { foul = "贴球推杆" }
        if oldTarget == 0 && colour == nil { involved = 7 }
        if pots.contains(0) { foul = "白球落袋" }
        let wrong = pots.filter { $0 != 0 && !legal($0) }
        if let penalty = wrong.map(liability).max(), let name = wrong.map(Table.value).max() {
            involved = max(involved, penalty)
            if foul == nil { foul = "误进" + Table.names[name] }
        }
        // WPBSA Shootout §17 applies to the whole stroke. A cushion en
        // route to a legal escape counts even before object contact.
        if special == .shootout && pots.isEmpty && report.rails.isEmpty {
            if foul == nil { foul = "未碰库或落袋" }
            involved = max(involved, 5)
        }

        balls = final
        for id in pots { balls[id].on = false }
        inHand = false
        shootout?.anywhere = false
        blackChoice = nil
        freeBallAvailable = false
        repeatAllowed = false
        replacementAllowed = false
        previousFullMiss = false
        fullMissCount = 0
        restoredAttempts = nil
        var outcome = Ruling()
        if let free, foul == nil, pots.isEmpty, countObjects > 2,
           snookeredByFreeBall(free) {
            foul = "自由球形成障碍"
        }

        // Only the ball on in an ordered clearance can stay down legally.
        // During the red phase even the colour after the final red returns.
        let returning = pots.filter { (16...21).contains($0) && (foul != nil || oldTarget <= 1 || $0 == free) }
        // Reserve all available home spots first. Higher-value precedence
        // applies only among colours that have lost their own spots (§3.7).
        for id in returning {
            let home = Table.spot(Table.value(id))
            if vacant(home) { balls[id] = Ball(id, home) }
        }
        for id in returning.sorted(by: >) where !balls[id].on { respot(id) }
        if pots.contains(0) && special != .shootout { returnWhite() }

        if let foul {
            outcome.penalty = max(4, involved)
            scores[other] += outcome.penalty
            outcome.message = "\(foul) · 罚 \(outcome.penalty) 分"
            run = 0
            turn = other
            target = nextTarget()
            // WPBSA §3.14. A direct path is the mandatory case. For a full
            // block we approximate best endeavour conservatively: first
            // demonstrate a legal cushion route on the original layout. A
            // failed search does not establish that a player could do better.
            if !firstOK && !lastBlack && special != .shootout {
                let before = abs(was.scores[0] - was.scores[1]) <= was.remaining
                let after = abs(scores[0] - scores[1]) <= remaining
                if was.fullMissCount > 0 || (before && after && was.canRequireContact) {
                    outcome.miss = true
                    previousFullMiss = was.fullMissCount > 0 || was.hasDirectContact(fullOnly: true)
                    if was.missWarning && previousFullMiss {
                        outcome.message = "连续三次未中，判负本局"
                        end(other)
                        return outcome
                    }
                }
            }
            repeatAllowed = special != .shootout
            replacementAllowed = outcome.miss
        } else if !pots.isEmpty {
            outcome.points = oldTarget == 1 ? pots.count : value
            scores[striker] += outcome.points
            // After replacement a new visit may start on the colour that
            // followed a free-ball red in the previous visit. This extra
            // colour cannot count towards a natural fifteen-red maximum.
            if run == 0 { bonusInBreak = oldTarget == 0 ? true : nil }
            if free != nil { bonusInBreak = true }
            run += outcome.points
            high[striker] = max(high[striker], run)
            outcome.message = (free.map { pots.contains($0) } == true ? "自由球" : Table.names[value])
                + "  +\(outcome.points)"
            target = oldTarget == 1 && hasColour ? 0 : nextTarget()
        } else {
            turn = other
            run = 0
            target = nextTarget()
            outcome.message = "换手"
        }

        if lastBlack && was.goldOn && was.maximumLive && outcome.points == 7 && run == 147 && goldOn {
            target = 8
            outcome.message += " · 满分 147，挑战金球"
            return outcome
        }
        updateGold()
        if lastBlack && (outcome.points > 0 || outcome.penalty > 0) {
            if scores[0] == scores[1] {
                if special == .shootout {
                    outcome.message += " · " + finishClock().message
                } else {
                    restartBlack()
                    outcome.message += " · 平分重摆黑球"
                }
            } else {
                end(scores[0] > scores[1] ? 0 : 1)
            }
        } else if countObjects == 0 {
            // Single-object practice positions need no artificial extra ball.
            end(scores[0] >= scores[1] ? 0 : 1)
        } else if target == 7 && scores[1-turn] > scores[turn] + 7 && special != .shootout {
            // The leading striker may play the last black to finish a break.
            end(1-turn)
        } else if outcome.penalty > 0 && special == .shootout {
            offerBallInHand(&outcome)
        } else if outcome.penalty > 0 {
            freeBallAvailable = isSnookered()
            if freeBallAvailable { outcome.message += " · 自由球" }
        }
        if special == .shootout && !balls[0].on { balls[0] = Ball(0,Table.cue) }
        return outcome
    }

    private var hasColour: Bool { balls.contains { $0.on && (16...21).contains($0.id) } }
    private var countObjects: Int { balls.reduce(0) { $0 + ($1.on && $1.id > 0 ? 1 : 0) } }

    private func nextTarget() -> Int {
        balls.first(where: { $0.on && $0.id > 0 && $0.id < Table.goldID })?.value ?? 7
    }

    private mutating func restartBlack() {
        balls[0].on = false
        respot(21)
        returnWhite()
        run = 0
        target = 7
        tieBreak = true
        repeatAllowed = false
        replacementAllowed = false
        // Mix frame seed and score for a draw unaffected by save/reload.
        var x = drawSeed &+ UInt64(truncatingIfNeeded: scores[0]) &* 0x9e3779b97f4a7c15
        x = (x ^ (x >> 30)) &* 0xbf58476d1ce4e5b9
        x = (x ^ (x >> 27)) &* 0x94d049bb133111eb
        turn = Int((x ^ (x >> 31)) & 1)
        blackChoice = turn
    }

    private mutating func returnWhite() {
        inHand = true
        if place(Table.cue) || place(V(-Table.cue.x, Table.cue.y)) { return }
        // A legal location is selected even if the default is occupied.
        if let p = visitD(where: { _ in true }) { place(p) }
    }

    // The planner must respect blocked spots, including the all-spots-
    // occupied case, before checking the next red.
    mutating func respot(_ id: Int) {
        let own = Table.spot(Table.value(id))
        balls[id].on = false
        if vacant(own) { balls[id] = Ball(id, own); return }
        for value in (2...7).reversed() where vacant(Table.spot(value)) {
            balls[id] = Ball(id, Table.spot(value)); return
        }
        // Skip the union of forbidden intervals exactly (plus a 10 µm
        // clearance), rather than searching in visible millimetre steps.
        let gap = Table.d + 1e-5
        for direction in [1.0, -1.0] {
            var y = own.y
            for _ in 0...balls.count {
                let p = V(own.x, y)
                guard abs(y) <= Table.l - Table.r else { break }
                guard let b = balls.first(where: { $0.on && Self.touches($0.p, p) }) else {
                    balls[id] = Ball(id, p)
                    return
                }
                let dx = abs(b.p.x - own.x)
                y = b.p.y + direction * sqrt(max(0, gap*gap - dx*dx))
            }
        }
    }

    // MARK: Visibility

    /// Lightweight entry point for evaluating safety candidates. No fresh
    /// rack or copy of the simulated ball buffer is needed.
    static func isSnookered(balls: [Ball], target: Int, inHand: Bool = false) -> Bool {
        guard let cue = balls.first, cue.id == 0, cue.on else { return false }
        var frame = Frame(balls: balls)
        frame.target = target
        frame.inHand = inHand
        return frame.isSnookered()
    }

    /// Both extreme edges must be clear for at least one ball on. Ignore
    /// cushions and other balls on. In hand, search the entire D.
    func isSnookered() -> Bool {
        guard winner == nil, countObjects > 1 else { return false }
        if handAnywhere { return !hasOpenContact }
        for b in balls where on(b) {
            if !blocked(b, from: balls[0].p) { return false }
            if inHand && visitD(seeing: b, where: { !blocked(b, from: $0) }) != nil { return false }
        }
        return true
    }

    private func snookeredByFreeBall(_ id: Int) -> Bool {
        // Where several balls obstruct a red the nearest is effective. Different
        // effective blockers on different reds cannot be charged to one ball.
        balls.allSatisfy { !on($0) || blocked($0, from: balls[0].p, by: id) }
    }

    private func blocked(_ obj: Ball, from start: V, by nominated: Int? = nil) -> Bool {
        let delta = obj.p - start, length = delta.len
        if length <= Table.d + 1e-8 { return false }
        let tangent = sqrt(max(0, length*length - Table.d*Table.d))
        let along = delta * (tangent / (length*length))
        let cross = delta.perp * (Table.d / (length*length))
        let limit = nominated.map { (balls[$0].p - start).len2 } ?? 0
        var effective = false
        for b in balls where b.on && b.id > 0 && !on(b) {
            let p = b.p - start
            if !Self.intersects(p, along - cross, tangent) &&
               !Self.intersects(p, along + cross, tangent) { continue }
            guard let nominated else { return true }
            if b.id == nominated { effective = true }
            if p.len2 < limit - 1e-12 { return false }
        }
        return effective
    }

    /// Inflate every obstacle to the diameter of a ball. This reduces a moving
    /// sphere against a resting one to a segment against a disc.
    private static func intersects(_ p: V, _ dir: V, _ length: Double,
                                   _ radius: Double = Table.d) -> Bool {
        let closest = clamp(p.dot(dir), 0, length)
        return (p - dir * closest).len2 < radius * radius - 1e-12
    }

    private func clear(_ start: V, _ dir: V, _ length: Double) -> Bool {
        if balls.contains(where: { b in
            b.on && b.id != 0 && !on(b) && Self.intersects(b.p - start, dir, length)
        }) { return false }
        // Cushions cannot create a free ball (§2.17e), but a jaw can prevent
        // direct contact, so an obstructed miss is not automatically called.
        let end = start + dir * length
        if max(abs(start.x), abs(end.x)) <= Table.w-Table.r &&
           max(abs(start.y), abs(end.y)) <= Table.l-Table.r { return true }
        for s in Table.segments {
            let approach = -dir.dot(s.inward)
            if approach > 1e-12 {
                let v = start - s.a
                let t = (v.dot(s.inward) - Table.r) / approach
                if t >= -1e-10 && t < length {
                    let u = s.b - s.a
                    if (0...u.len2).contains((v + t*dir).dot(u)) { return false }
                }
            }
            if Self.intersects(s.a-start, dir, length, Table.r) ||
               Self.intersects(s.b-start, dir, length, Table.r) { return false }
        }
        for (i,p) in Table.pockets.enumerated() {
            // Use the smallest (fast-ball) capture radius to allow rattles.
            if Self.intersects(p-start, dir, length, Table.pocketRadius(i)-0.009) { return false }
        }
        return true
    }

    var fullyBlocked: Bool {
        !inHand && !freeBallAvailable && winner == nil && isSnookered() && !hasDirectContact(fullOnly:false)
    }

    private var canRequireContact: Bool {
        if hasDirectContact(fullOnly:false) { return true }
        guard !inHand, isSnookered() else { return false }
        return !CushionSearch(balls:balls,target:target).routes(proofOnly:true).isEmpty
    }

    func hasDirectContact(fullOnly: Bool) -> Bool {
        if handAnywhere { return hasOpenContact }
        for b in balls where on(b) {
            let sees: (V) -> Bool = { start in
                let v = b.p - start
                if v.len <= Table.d || clear(start, v.unit, v.len - Table.d) { return true }
                return !fullOnly && visibleCut(v, from: start)
            }
            if sees(balls[0].p) || (inHand && visitD(seeing:b, central:true, where:sees) != nil) {
                return true
            }
        }
        return false
    }

    /// A very thin cut still counts for a miss, but not a three-miss warning.
    /// Split the target into angular intervals at tangencies, blocker
    /// intersections and the limits of the cue ball's path by each rail.
    private func visibleCut(_ v: V, from start: V) -> Bool {
        let d = Table.d, a = asin(d / v.len), u = v.unit
        var angles = [-a, 0, a]
        func angle(_ p: V) -> Double { atan2(u.perp.dot(p), u.dot(p)) }
        func cut(_ x: Double) { if abs(x) < a { angles.append(x) } }
        // The middle of a gap beside a blocker can hit the rail first,
        // even when a narrow slice of that gap still reaches the object.
        // Intersect its contact circle with the white's centre limit.
        // clear() still tests the actual cushion faces, jaws and pockets.
        func railCuts(_ axis: V, _ limit: Double) {
            let centre = (start + v).dot(axis)
            let offset = (centre < 0 ? -limit : limit) - centre
            guard abs(offset) < d else { return }
            let middle = v + axis * offset
            let side = axis.perp * sqrt(max(0, d*d - offset*offset))
            cut(angle(middle - side))
            cut(angle(middle + side))
        }
        railCuts(V(1,0), Table.w - Table.r)
        railCuts(V(0,1), Table.l - Table.r)
        for b in balls where b.on && b.id > 0 && !on(b) {
            let p = b.p - start, phi = angle(p)
            let half = asin(min(1, d / max(p.len, 1e-15)))
            if phi + half < -a || phi - half > a { continue }
            cut(phi + half)
            cut(phi - half)
            let diff = p-v
            if diff.len2 < 4*d*d {
                let mid = (v+p) * 0.5
                let side = diff.unit.perp * sqrt(max(0, d*d - diff.len2*0.25))
                cut(angle(mid - side))
                cut(angle(mid + side))
            }
        }
        angles.sort()
        for i in 1..<angles.count where angles[i] - angles[i-1] > 1e-12 {
            let theta = (angles[i] + angles[i-1]) * 0.5
            let dir = u*cos(theta) + u.perp*sin(theta)
            let offset = v.len*sin(theta)
            let dist = v.len*cos(theta) - sqrt(max(0, d*d - offset*offset))
            if clear(start, dir, dist) { return true }
        }
        return false
    }

    /// In-hand visibility changes at the common tangents of the expanded
    /// circles, or a tangent through a point where the two circles meet.
    /// Test intersections with each other, the D and occupied spots. This
    /// also preserves narrow windows between two obstructions.
    private func visitD(seeing obj: Ball? = nil, central: Bool = false,
                        where accepts: (V) -> Bool) -> V? {
        let center = V(0, Table.baulk), radius = Table.arc
        func valid(_ p: V) -> Bool { Self.insideD(p) && vacant(p, ignoring: 0) && accepts(p) }
        for p in [center, center+V(0,-radius), center+V(radius,0), center-V(radius,0),
                  Table.cue, V(-Table.cue.x, Table.cue.y)] where valid(p) { return p }

        typealias Line = (n: V, k: Double) // n · p = k, n normalised
        var lines: [Line] = [(V(0,1), Table.baulk)]
        var circles: [(p: V, r: Double)] = [(center, radius)]
        let gap = Table.d + 1.01e-6
        for b in balls where b.on && b.id > 0 {
            if (b.p-center).len <= radius + gap { circles.append((b.p, gap)) }
            guard let obj, !on(b) else { continue }
            let v = b.p - obj.p, axis = v.unit
            let ratio = max(v.len / (2*Table.d), 1e-12)
            func line(_ n: V, _ dist: Double) {
                let k = n.dot(obj.p) + dist
                if abs(k - n.dot(center)) <= radius + 1e-11 { lines.append((n,k)) }
            }
            for sign in [-1.0,1.0] {
                let normal = axis.perp*sign
                if central {
                    let h = min(1, 0.5/ratio)
                    line(axis*h + normal*sqrt(1-h*h), 0)
                    if ratio < 1 { line((axis*ratio + normal*sqrt(1-ratio*ratio)).perp, 0) }
                } else {
                    line(normal, Table.d)
                    let h = min(ratio, 1/ratio)
                    line(axis*h + normal*sqrt(max(0,1-h*h)), Table.d)
                }
            }
        }

        for (i, a) in lines.enumerated() {
            for b in lines.prefix(i) {
                let den = b.n.dot(a.n.perp)
                if abs(den) < 1e-11 { continue }
                let q = a.n * a.k
                let p = q + a.n.perp * ((b.k - b.n.dot(q)) / den)
                if valid(p) { return p }
            }
            for c in circles {
                let depth = a.k - a.n.dot(c.p)
                if abs(depth) > c.r { continue }
                let base = c.p + a.n*depth
                let side = a.n.perp * sqrt(max(0,c.r*c.r - depth*depth))
                if valid(base + side) { return base + side }
                if valid(base - side) { return base - side }
            }
        }
        for (i,a) in circles.enumerated() where i > 0 {
            for offset in [V(a.r,0), V(-a.r,0), V(0,a.r), V(0,-a.r)] {
                if valid(a.p + offset) { return a.p + offset }
            }
            for b in circles.prefix(i) {
                let delta = b.p-a.p, distance = delta.len
                if distance > a.r+b.r || distance < max(abs(a.r-b.r), 1e-12) { continue }
                let depth = (a.r*a.r - b.r*b.r + delta.len2) / (2*distance)
                let base = a.p + delta.unit * depth
                let side = delta.unit.perp * sqrt(max(0,a.r*a.r - depth*depth))
                if valid(base + side) { return base + side }
                if valid(base - side) { return base - side }
            }
        }
        return nil
    }
}

// MARK: - Special events

extension Frame {
    /// The regular save validator checks coordinates, scores and identifiers.
    /// This part rejects impossible combinations before a replay can index
    /// the extra ball or the sudden-death counters.
    var specialStateValid: Bool {
        guard balls.count == (special == .gold ? 23 : 22), balls[0].on,
              (0...1).contains(turn), (0...7).contains(target) || target == 8 && special == .gold,
              scores.count == 2, high.count == 2 else { return false }
        if special == .gold {
            guard balls[Table.goldID].id == Table.goldID, shootout == nil else { return false }
            if target == 8 {
                guard !tieBreak, !freeBallAvailable, !inHand,
                      !balls[1...21].contains(where: { $0.on }) else { return false }
                if winner != nil { return !goldOn && (high[turn] == 147 || high[turn] == 167) }
                return goldOn && run == 147 && high[turn] == 147 && scores[turn] >= 147 && bonusInBreak != true
            }
            return keepGold == goldOn
        }
        guard special == .shootout else { return shootout == nil }
        guard let state = shootout, (0...1).contains(state.opener),
              state.attempts.count == 2, state.pots.count == 2,
              !repeatAllowed, !replacementAllowed, !tieBreak, blackChoice == nil,
              (!state.anywhere || inHand), (!freeBallAvailable || handAnywhere),
              (!inHand || (handAnywhere ? Self.onBed(balls[0].p) : Self.insideD(balls[0].p)))
        else { return false }
        if !state.blue { return state.attempts == [0,0] && state.pots == [0,0] }
        guard scores[0] == scores[1], target == 5, !state.anywhere, run == 0,
              inHand == (winner == nil), balls[19].p == Table.spot(5),
              balls.indices.allSatisfy({ balls[$0].on == ($0 == 0 || $0 == 19) }),
              state.attempts.allSatisfy({ (0...1_000_000_000).contains($0) }),
              (0...1).allSatisfy({ (0...state.attempts[$0]).contains(state.pots[$0]) })
        else { return false }
        let a = state.opener, b = 1 - a
        if state.attempts[a] == state.attempts[b] {
            guard turn == a else { return false }
            if state.pots[a] == state.pots[b] { return true } // may have conceded
            return abs(state.pots[a] - state.pots[b]) == 1 && winner == (state.pots[a] > state.pots[b] ? a : b)
        }
        return turn == b && state.attempts[a] == state.attempts[b] + 1
            && (0...1).contains(state.pots[a] - state.pots[b])
    }

    /// WST, Riyadh Season. The shot immediately following the last black
    /// is the entire gold attempt. A miss cannot hand a second try to anyone.
    private mutating func attemptGold(_ report: StrokeReport, final: [Ball]) -> Ruling {
        guard goldOn, run == 147, bonusInBreak != true else { return Ruling(message:"无金球机会") }
        let scratch = !final[0].on || report.potted.contains(0)
        let foul = scratch || report.first != [Table.goldID]
        let potted = !final[Table.goldID].on || report.potted.contains(Table.goldID)
        balls = final
        if scratch { balls[0] = Ball(0,Table.cue) }
        var result = Ruling()
        if !foul && potted {
            result.points = 20
            run += result.points
            high[turn] = max(high[turn],run)
            scores[turn] += result.points
            result.message = "金球 +20 · 单杆 167"
        } else {
            run = 0
            if foul {
                result.penalty = 4
                scores[1-turn] += result.penalty
                result.message = (scratch ? "白球落袋" : "未碰到金球") + " · 罚 4 分"
            } else {
                result.message = "金球未进 · 单杆 147"
            }
        }
        end(scores[turn] >= scores[1-turn] ? turn : 1-turn)
        return result
    }

    /// A time foul is a change of turn, not a simulated stroke. In
    /// particular it cannot earn a free replay or move any object balls.
    @discardableResult mutating func shotTimeout(nominated: Int? = nil) -> Ruling {
        guard special == .shootout, !blueDecider, winner == nil else { return Ruling() }
        let colour = nominated.flatMap { (16...21).contains($0) ? Table.value($0) : nil }
        let penalty = max(5, target == 0 ? (colour ?? 5) : target)
        var result = Ruling(penalty:penalty, message:"出杆超时 · 罚 \(penalty) 分")
        let lastBlack = target == 7
        turn = 1-turn
        scores[turn] += penalty
        run = 0
        target = nextTarget()
        freeBallAvailable = false
        if lastBlack {
            result.message += " · " + finishClock().message
        } else {
            offerBallInHand(&result)
        }
        return result
    }

    /// Play calls this only after resolving an in-flight buzzer beater.
    /// Start with the original order until the lag winner chooses who
    /// takes the first blue. Older games can keep their existing order.
    @discardableResult mutating func finishClock() -> Ruling {
        guard special == .shootout, let state = shootout, !state.blue, winner == nil else { return Ruling() }
        if scores[0] != scores[1] {
            end(scores[0] > scores[1] ? 0 : 1)
            return Ruling(message:"限时赛结束")
        }
        turn = state.opener
        target = 5
        run = 0
        freeBallAvailable = false
        shootout?.anywhere = false
        shootout?.blue = true
        resetBlue()
        return Ruling(message:"平分 · 蓝球点球决胜")
    }

    /// The lag winner's second choice is independent of the break-off.
    /// Once a blue has been attempted, even a scoreless pair fixes the order.
    @discardableResult mutating func chooseBlue(_ player: Int) -> Bool {
        guard winner == nil, blueDecider, blueAttempts == [0,0], (0...1).contains(player) else { return false }
        shootout?.opener = player
        turn = player
        resetBlue()
        return true
    }

    private mutating func resetBlue() {
        for id in balls.indices { balls[id].on = false }
        balls[0] = Ball(0,Table.cue)
        balls[19] = Ball(19,Table.spot(5))
        inHand = true
    }

    private mutating func attemptBlue(_ report: StrokeReport, final: [Ball]) -> Ruling {
        guard var state = shootout else { return Ruling() }
        let legal = report.directBlue && final[0].on && Self.insideD(balls[0].p)
        state.attempts[turn] += 1
        if legal { state.pots[turn] += 1 }
        shootout = state
        turn = 1-turn
        resetBlue()
        let pots = state.pots
        if state.attempts[0] == state.attempts[1] && pots[0] != pots[1] {
            end(pots[0] > pots[1] ? 0 : 1)
        }
        // Record only the shootout goals. No break points, foul points or
        // high breaks can be added once the match clock has ended.
        let message = legal ? "蓝球命中" : (report.potted.contains(19) ? "蓝球无效" : "蓝球未进")
        return Ruling(message:"\(message) · 点球 \(pots[0]) – \(pots[1])")
    }

    private static func onBed(_ p: V) -> Bool {
        guard abs(p.x) <= Table.w-Table.r, abs(p.y) <= Table.l-Table.r else { return false }
        return Table.pockets.indices.allSatisfy { (p-Table.pockets[$0]).len >= Table.pocketRadius($0) }
    }

    private mutating func offerBallInHand(_ result: inout Ruling) {
        shootout?.anywhere = true
        returnWhite()
        freeBallAvailable = !hasOpenContact
        result.message += freeBallAvailable ? " · 全台手中球 · 自由球" : " · 全台手中球"
    }

    // Shootout §19(ii) reserves a free ball for a ball on sealed off even
    // from hand. Sweep the possible contact circle, splitting at each
    // obstacle and rail. This catches a narrow opening between two blockers.
    private var hasOpenContact: Bool {
        let gap = Table.d + 0.000002
        for object in balls where on(object) {
            let centre = object.p
            var angles = [-Double.pi, 0.0, Double.pi]
            func cut(_ delta: V, _ radius: Double) {
                let distance = delta.len
                guard distance > 0, distance <= gap+radius, distance >= abs(gap-radius) else { return }
                let arc = acos(clamp((gap*gap+distance*distance-radius*radius)/(2*gap*distance), -1, 1))
                for a in [delta.yaw-arc, delta.yaw+arc] { angles.append(atan2(sin(a),cos(a))) }
            }
            for b in balls where b.on && b.id != 0 && b.id != object.id { cut(b.p-centre,Table.d+1e-6) }
            for i in Table.pockets.indices { cut(Table.pockets[i]-centre,Table.pocketRadius(i)) }
            for sign in [-1.0,1.0] {
                let x = (sign*(Table.w-Table.r) - centre.x) / gap
                let y = (sign*(Table.l-Table.r) - centre.y) / gap
                if abs(x) < 1 { angles += [asin(x), sign * Double.pi - asin(x)] }
                if abs(y) < 1 { angles += [acos(y), -acos(y)] }
            }
            angles.sort()
            for i in 1..<angles.count {
                let p = centre + V.dir(0.5*(angles[i]+angles[i-1]))*gap
                if Self.onBed(p) && vacant(p,ignoring:0) { return true }
            }
        }
        return false
    }
}

extension StrokeReport {
    var directBlue: Bool {
        guard first == [19], potted == [19], (railsBeforeContact ?? 0) == 0 else { return false }
        guard rails.contains(19) else { return true }
        guard let jaw = blueJawPocket, (0...5).contains(jaw) else { return false }
        return pockets.first == jaw
    }
}
