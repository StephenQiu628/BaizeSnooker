import Foundation

/// A cue-ball route up to first contact. A corridor can end on any of several
/// reds. What matters to the striker is its angular width, not the number of
/// object balls on the table.
struct CushionRoute {
    let shot: Shot
    let target: Int
    let rails: Int
    let length: Double
    let afterFirst: Double
    let margin: Double       // radians to the nearer edge of this corridor
    let farMargin: Double    // longer on the other side when aiming off centre
    let bridge: Double       // obstruction behind the white, 0 (clear) to 1

    // Error in the normal/tangential speed ratio matters most at an
    // oblique angle. A long return leg amplifies an imperfect read.
    var complexity: Double {
        let returnFraction = afterFirst / max(0.05, length)
        let d = shot.direction
        let oblique = 2 * abs(d.x * d.y)
        return 0.55 + (0.55 + 0.40 * oblique) * returnFraction + 0.25 * Double(rails - 1)
    }

    func dispersion(read: Double, cue: Double) -> Double {
        hypot(read, cue) * (1 + 0.30 * bridge)
    }

    // An aiming estimate, never used for deciding what actually happened.
    func contactEstimate(sigma: Double) -> Double {
        let z = max(1e-6, sigma) * sqrt(2)
        return 0.5 * (erf(margin / z) + erf(farMargin / z))
    }

    var cost: Double {
        // An unnecessarily firm short escape brings extra pockets and
        // double kisses into play, even if the exact hit looks safe.
        let excess = max(0,shot.speed-1.15-0.43*length-0.32*Double(rails-1))
        return 0.21 * length + 0.41 * Double(rails - 1) + 0.10 * shot.speed
            + 0.94 * excess - 0.40 * min(1,margin/0.025)
    }
}

/// Search only when straight safety lines are unavailable. A sweep advances
/// the isolated cue ball analytically between contacts. No pocket or jaw
/// bounces are assumed. Candidates are *proposals*: the full 240 Hz solver
/// must then demonstrate them, both for the referee and for the computer.
struct CushionSearch {
    private let balls: [Ball]
    private let objects: [Ball]
    private let on: Int
    private let cue: V

    init(balls: [Ball], target: Int) {
        self.balls = balls
        self.objects = balls.filter { $0.on && $0.id > 0 }
        self.on = target
        self.cue = balls[0].p
    }

    private func legal(_ id: Int) -> Bool {
        on == 0 ? Table.value(id) > 1 : Table.value(id) == on
    }

    private struct Contact {
        let object: Int
        let count: Int
        let sequence: Int
        let run: Double
        let first: Double
    }

    // First intersection of an inflated object with one free-flight segment.
    private func contact(_ start: V, _ displacement: V) -> (id: Int, distance: Double)? {
        let length = displacement.len
        guard length > 1e-11 else { return nil }
        let axis = displacement / length
        var nearest = length
        var id = -1
        for object in objects {
            let v = object.p-start
            let along = v.dot(axis)
            if along <= 0 || along > nearest + Table.d { continue }
            let cross = v.dot(axis.perp)
            if abs(cross) >= Table.d { continue }
            let t = along - sqrt(Table.d*Table.d - cross*cross)
            if t < nearest { nearest = max(0,t); id = object.id }
        }
        return id < 0 ? nil : (id,nearest)
    }

    /// The first slide is straight. After a cushion the cue ball can skid at
    /// an angle to its eventual roll, so use short chords until it rolls.
    private func trace(_ angle: Double, _ speed: Double) -> Contact? {
        var white = Ball(0,cue)
        white.v = V.dir(angle)*speed
        var count = 0, sequence = 0, run = 0.0, first = 0.0
        let x = Table.w-Table.r, y = Table.l-Table.r
        for _ in 0..<28 {
            let slip = white.v-white.roll
            let skid = slip.len/(3.5*Physics.slideDecel)
            let sliding = skid > 1e-8
            let start = white
            let duration = sliding ? (count == 0 ? skid : min(0.05,skid)) : white.v.len/Physics.rollDecel
            guard duration > 1e-8 else { return nil }
            Physics.advance(&white,duration:duration)
            let move = white.p-start.p
            var cut = 1.0, side = 0
            if white.p.x > x && move.x > 0 {cut = (x-start.p.x)/move.x;side=1}
            if white.p.x < -x && move.x < 0 {cut = (-x-start.p.x)/move.x;side=2}
            if white.p.y > y && move.y > 0 {
                let t = (y-start.p.y)/move.y
                if t < cut {cut=t;side=3}
            }
            if white.p.y < -y && move.y < 0 {
                let t = (-y-start.p.y)/move.y
                if t < cut {cut=t;side=4}
            }
            let leg = move*max(0,cut)
            if let hit = contact(start.p,leg) {
                guard count > 0, legal(hit.id) else {return nil}
                return Contact(object:hit.id,count:count,sequence:sequence,run:run+hit.distance,first:first)
            }
            run += leg.len
            if side == 0 {
                if !sliding {return nil}
                continue
            }
            if count == 4 || cut < -1e-7 { return nil }
            let p = start.p+leg
            if side <= 2 {
                if abs(p.y) <= Table.middleCut+0.003 || abs(p.y) >= Table.l-Table.cornerCut-0.003 {return nil}
            } else if abs(p.x) >= Table.w-Table.cornerCut-0.003 {return nil}
            let n = side == 1 ? V(-1,0) : side == 2 ? V(1,0) : side == 3 ? V(0,-1) : V(0,1)
            // Recover the time to the cushion along its normal, not just
            // a fraction of the stopping time (constant acceleration).
            let vn = -start.v.dot(n)
            let a = (start.v-white.v).dot(n)/duration
            let distance = max(0,-leg.dot(n))
            let endSpeed = sqrt(max(0,vn*vn+2*a*distance))
            let elapsed = 2*distance/max(1e-8,vn+endSpeed)
            white = start
            Physics.advance(&white,duration:min(elapsed,duration))
            white.p = p+n*1e-10
            if white.v.dot(n) >= 0 {return nil}
            Physics.rebound(&white,normal:n)
            count += 1;sequence = sequence*5+side
            if count == 1 {first=run}
        }
        return nil
    }

    // A bridge hand close to the rail, or another ball along the back
    // stroke, makes pace and direction harder to reproduce.
    private func bridge(_ direction: V) -> Double {
        let hand = cue - 0.13 * direction
        let rail = min(Table.w - abs(hand.x), Table.l - abs(hand.y)) - Table.r
        var impeded = clamp(1 - rail / 0.08, 0, 1)
        for ball in objects {
            let v = ball.p - cue
            let room = (v + direction * clamp(-v.dot(direction), 0, 0.22)).len
            impeded = max(impeded, 1 - room / 0.04)
        }
        return impeded
    }

    /// A geometric suggestion is never enough to order a retake. Verify
    /// actual first contact and the absence of an in-off or a wrong pot.
    private func verified(_ route:CushionRoute) -> Bool {
        var sim = Physics(balls:balls,shot:route.shot)
        sim.finish()
        let r = sim.report
        guard let first=r.first.first,legal(first),(r.railsBeforeContact ?? 0)>0 else {return false}
        let value = Table.value(first)
        return r.first.allSatisfy {Table.value($0)==value} && r.potted.allSatisfy {Table.value($0)==value}
    }

    func routes(proofOnly:Bool=false) -> [CushionRoute] {
        var results:[CushionRoute]=[]
        let steps = 720
        let step = 2*Double.pi/Double(steps)
        for (phase,speed) in [1.65,2.15,2.75,3.45].enumerated() {
            // Start in the direction of an obstruction to avoid cutting a
            // contiguous window in two at the sweep boundary.
            let start = (objects.first(where:{legal($0.id)})?.p ?? .zero)-cue
            let base = start.yaw+Double(phase)*step*0.235
            var hits:[Contact]=[]
            func emit(_ end:Int) -> Bool {
                guard !hits.isEmpty else {return false}
                defer {hits.removeAll(keepingCapacity:true)}
                let middle = Double(end)-0.5*Double(hits.count+1)
                let half = Double(hits.count)*0.5
                let offsets:[Double] = !proofOnly && hits.count >= 3 ? [0,-0.57,0.57] : [0]
                for offset in offsets {
                    let angle = base+(middle+offset*half)*step
                    guard let hit=trace(angle,speed) else {continue}
                    let s=Shot(yaw:angle,power:Shot.power(forSpeed:speed))
                    let route=CushionRoute(shot:s,target:hit.object,rails:hit.count,length:hit.run,
                                           afterFirst:hit.run-hit.first,margin:step*half*(1-abs(offset)),
                                           farMargin:step*half*(1+abs(offset)),
                                           bridge:proofOnly ? 0 : bridge(s.direction))
                    if proofOnly {
                        if verified(route) {results.append(route);return true}
                    } else { results.append(route) }
                }
                return false
            }
            for i in 0...steps {
                let hit = i==steps ? nil:trace(base+Double(i)*step,speed)
                if !hits.isEmpty && hit?.sequence != hits.last?.sequence && emit(i) {return results}
                if let hit {hits.append(hit)}
            }
        }
        return results.sorted { $0.cost < $1.cost }
    }
}
