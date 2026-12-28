import Foundation

/// Planar rigid spheres in SI units. One public tick is 1/240 s. Each tick is
/// split at impacts, not restricted to collisions at the sample boundaries.
/// Body velocities are in m/s; the three spin components are scaled by radius.
struct Physics {
    static let step = 1.0 / 240.0
    static let slideDecel = 0.20 * 9.81
    static let rollDecel = 0.13
    static let sideDecel = 22.0 * Table.r
    static let ballRestitution = 0.96
    static let railRestitution = 0.86
    static let ballFriction = 0.035
    static let railFriction = 0.14
    static let tipFactor = 1.20    // 0.48R maximum offset, inertia 2mR²/5

    private(set) var balls: [Ball]
    private(set) var report = StrokeReport()
    private(set) var events: [Impact] = []
    private(set) var settled = false

    // Bit masks let idle balls on a full rack cost no time integrating or
    // checking contact with other idle balls. They are indexed by array slot.
    private var active: UInt32 = 0
    private var live: UInt32 = 0
    private var spinning: UInt32 = 0
    private var flight: [Flight]
    private var ticks = 0

    init(balls: [Ball], shot: Shot) {
        precondition(balls.count <= 32)
        self.balls = balls
        flight = Array(repeating: Flight(), count: balls.count)
        for i in balls.indices where balls[i].on {
            let bit = UInt32(1) << i
            live |= bit
            if balls[i].id == 0 {
                let tip = shot.spin / max(1,shot.spin.len)
                let velocity = shot.direction * shot.speed
                self.balls[i].v = velocity
                self.balls[i].roll = velocity * (Self.tipFactor * tip.y)
                self.balls[i].side = shot.speed * Self.tipFactor * tip.x
            }
            if self.balls[i].v != .zero || self.balls[i].roll != .zero { active |= bit }
            if self.balls[i].side != 0 { spinning |= bit }
        }
        settled = active == 0
    }

    private struct Flight {
        var d = V.zero
        var v = V.zero
        var roll = V.zero
    }

    /// Exact free flight. Sliding friction changes translation and rotation
    /// until the relative velocity v - roll at the cloth vanishes. The rest
    /// of the interval is pure rolling with constant rolling resistance.
    @inline(__always)
    private static func freeFlight(_ b: Ball, _ duration: Double) -> Flight {
        var time = duration, d = V.zero, v = b.v
        let slip = v - b.roll
        if slip != .zero {
            let magnitude = slip.len
            let slideTime = magnitude / (3.5 * slideDecel)
            if slideTime > time {
                let change = slip * (slideDecel * time / magnitude)
                return Flight(d: (v - 0.5 * change) * time,
                              v: v - change, roll: b.roll + 2.5 * change)
            }
            let change = slip / 3.5
            d = (v - 0.5 * change) * slideTime
            v -= change
            time -= slideTime
        }
        let speed = v.len
        if speed <= rollDecel * time {
            return Flight(d: d + v * (speed / (2 * rollDecel)))
        }
        let change = v * (rollDecel * time / speed)
        return Flight(d: d + (v - 0.5 * change) * time, v: v - change, roll: v - change)
    }

    @inline(__always)
    private static func decay(_ side: Double, _ duration: Double) -> Double {
        let loss = sideDecel * duration
        return side > 0 ? max(0,side-loss) : min(0,side+loss)
    }

    /// Analytic propagation helper for the shot planner, before the next impact.
    static func advance(_ ball: inout Ball, duration: Double) {
        guard duration > 0 && ball.on else { return }
        let f = freeFlight(ball,duration)
        ball.p += f.d
        ball.v = f.v
        ball.roll = f.roll
        ball.side = decay(ball.side,duration)
    }

    /// Contact at a raised cushion nose. A finite tangential impulse, limited
    /// by dry friction, couples the ball's sidespin to its departure angle.
    /// The longitudinal spin loss approximates the vertical reaction of the
    /// cloth beneath the ball. The z coordinate itself is constrained.
    static func rebound(_ ball: inout Ball, normal n: V) {
        let closing = -ball.v.dot(n)
        guard closing > 0 else { return }
        let normal = (1 + railRestitution) * closing
        let t = n.perp, h = 0.35, c = sqrt(1-h*h)
        let slip = ball.v.dot(t) - c * ball.side + h * ball.roll.dot(t)
        let limit = railFriction * normal
        let friction = clamp(-slip / 3.5,-limit,limit)
        ball.v += normal * n + friction * t
        ball.side -= 2.5 * c * friction
        ball.roll += (2.5 * h * friction) * t - clamp(ball.roll.dot(n),-2.5*limit,2.5*limit) * n
    }

    private struct Contact {
        // a, b are indices. In the absence of an event the full flight is valid.
        enum Kind { case none, balls, rail, pocket }
        var kind = Kind.none
        var a = 0
        var b = 0
        var t = 1.0
        var normal = V.zero
        var jawPocket = -1
    }

    // Return the first root for |p - t * d|² = radius². A rationalized
    // quadratic avoids cancellation in tightly packed groups. A value > 1
    // means the swept spheres do not touch during this free flight.
    @inline(__always)
    private static func entry(_ p: V, _ d: V, _ r2: Double, _ upper: Double) -> Double {
        let approach = p.dot(d)
        if approach <= 1e-18 { return 2 }
        let gap = p.len2 - r2
        if gap <= 0 { return 0 }
        if gap > 2 * approach * upper { return 2 }
        let discriminant = approach * approach - gap * d.len2
        if discriminant <= 0 { return 2 }
        return gap / (approach + discriminant.squareRoot())
    }

    /// The drawn jaw consists of short chords of one circular arc followed
    /// by a straight neck. Use the exact arc here for smooth glancing impacts.
    private struct Jaw {
        let index: Int
        let center: V
        let radius2: Double
        let neck: Rail
    }
    private static let jaws: [[Jaw]] = {
        var groups = [[Jaw]](repeating: [], count: 6)
        for (index, rail) in Table.rails.enumerated() {
            for end in [false,true] {
                let path = Table.jaw(rail,end:end)
                let a = path[path.count-2], b = path[path.count-1]
                let tangent = (b-a).unit
                let inward = end ? tangent.perp : -tangent.perp
                // Intersect normals at both ends of the arc to recover its radius.
                let radius = (a-path[0]).dot(inward) / (1 - rail.inward.dot(inward))
                let center = path[0] - radius * rail.inward
                let pocket = Table.pockets.indices.min {
                    (Table.pockets[$0]-a).len2 < (Table.pockets[$1]-a).len2
                }!
                let inflated = radius + Table.r
                groups[pocket].append(Jaw(index:index, center:center,
                    radius2:inflated*inflated, neck:Rail(a:a,b:b,inward:inward)))
            }
        }
        return groups
    }()

    @inline(__always)
    private static func planeContact(_ p: V, _ d: V, _ rail: Rail,
                                     _ id: Int, _ i: Int, _ hit: inout Contact) {
        let approach = -d.dot(rail.inward)
        if approach <= 1e-14 { return }
        let start = p-rail.a
        let gap = start.dot(rail.inward) - Table.r
        if gap > approach*hit.t || gap < -Table.r { return }
        let t = max(0, gap / approach)
        let axis = rail.b - rail.a
        let along = (start + t*d).dot(axis)
        if along < 0 || along > axis.len2 { return }
        hit = Contact(kind:.rail, a:i, b:id, t:t, normal:rail.inward)
    }

    @inline(__always)
    private static func boundary(_ b: Ball, _ d: V, _ i: Int, _ hit: inout Contact) {
        let p = b.p
        let x = max(abs(p.x),abs(p.x + d.x))
        let y = max(abs(p.y),abs(p.y + d.y))
        if x < Table.w-0.055 && y < Table.l-0.055 { return }
        let right = p.x > 0, top = p.y > 0
        if x >= Table.w-Table.r {
            let index = right ? (top ? 2 : 1) : (top ? 4 : 5)
            planeContact(p,d,Table.rails[index],index,i,&hit)
        }
        if y >= Table.l-Table.r {
            let index = top ? 3 : 0
            planeContact(p,d,Table.rails[index],index,i,&hit)
        }
        let corner = x > Table.w-0.13 && y > Table.l-0.13
        let center = x > Table.w-0.055 && abs(p.y) < 0.15
        if !corner && !center { return }
        let pocket = (center ? 2 : (top ? 4 : 0)) + (right ? 1 : 0)
        let rel = Table.pockets[pocket]-p
        // A fast ball crossing only the outer edge can rattle out of the jaw.
        // The finite lip reduces the capture radius slightly at high speed.
        let r = Table.pocketRadius(pocket) - 0.004 - min(0.005, b.v.len * 0.00125)
        let t = rel.len2 < r*r ? 0 : entry(rel,d,r*r,hit.t)
        if t <= hit.t { hit = Contact(kind:.pocket, a:i, b:pocket, t:t) }
        for jaw in jaws[pocket] {
            let towards = jaw.center - p
            let t = entry(towards,d,jaw.radius2,hit.t)
            if t <= hit.t {
                hit = Contact(kind:.rail, a:i, b:jaw.index, t:t,
                              normal:(d*t - towards).unit, jawPocket:pocket)
            }
            planeContact(p,d,jaw.neck,jaw.index,i,&hit)
        }
    }

    private mutating func findContact(_ time: Double) -> Contact {
        var movers = active
        while movers != 0 {
            let i = movers.trailingZeroBitCount
            movers &= movers &- 1
            flight[i] = Self.freeFlight(balls[i],time)
        }
        var hit = Contact()
        movers = active
        var candidates = live
        while movers != 0 {
            let i = movers.trailingZeroBitCount
            movers &= movers &- 1
            candidates &= ~(UInt32(1)<<i)
            let p = balls[i].p, d = flight[i].d
            Self.boundary(balls[i],d,i,&hit)
            var mask = candidates
            while mask != 0 {
                let j = mask.trailingZeroBitCount
                mask &= mask &- 1
                let gap = balls[j].p - p
                let delta = d - flight[j].d
                if abs(gap.x) > Table.d + abs(delta.x) || abs(gap.y) > Table.d + abs(delta.y) { continue }
                let t = Self.entry(gap,delta,Table.d*Table.d,hit.t)
                if t <= hit.t { hit = Contact(kind:.balls,a:i,b:j,t:t) }
            }
        }
        return hit
    }

    private mutating func drift(_ time: Double, _ fraction: Double) {
        var movers = active
        let elapsed = time * fraction
        if elapsed <= 0 { return }
        while movers != 0 {
            let i = movers.trailingZeroBitCount
            movers &= movers &- 1
            let f = flight[i]
            balls[i].p += f.d * fraction
            if fraction == 1 {
                balls[i].v = f.v
                balls[i].roll = f.roll
            } else {
                // On the sub-millisecond remainder, use the secant of the
                // path to locate contact and the analytic velocity for impulse.
                let part = Self.freeFlight(balls[i],elapsed)
                balls[i].v = part.v
                balls[i].roll = part.roll
            }
            if balls[i].v == .zero && balls[i].roll == .zero {
                active &= ~(UInt32(1)<<i)
                flight[i] = Flight()
            }
        }
        var rotors = spinning
        while rotors != 0 {
            let i = rotors.trailingZeroBitCount
            rotors &= rotors &- 1
            balls[i].side = Self.decay(balls[i].side,elapsed)
            if balls[i].side == 0 { spinning &= ~(UInt32(1)<<i) }
        }
    }

    @inline(__always)
    private mutating func update(_ i: Int) {
        let bit = UInt32(1) << i
        if balls[i].v != .zero || balls[i].roll != .zero { active |= bit }
        if balls[i].side != 0 { spinning |= bit }
    }

    // A and B have equal mass. Effective inverse mass in the contact
    // tangent is 2 + 2(5/2) = 7 in units of 1/m. Friction also changes spin.
    @inline(__always)
    private static func impulse(_ a: Ball, _ b: Ball, _ n: V, _ j: Double) -> (V, Double) {
        let relative = (a.v-b.v).dot(n.perp) + a.side + b.side
        let limit = ballFriction*j
        let tangent = clamp(relative/7, -limit, limit)
        return (j*n + tangent*n.perp, 2.5*tangent)
    }

    private mutating func collide(_ i: Int, _ j: Int) {
        let a = balls[i], b = balls[j]
        let n = (b.p-a.p).unit
        let speed = (a.v-b.v).dot(n)
        // A slow, still-spinning ball can stay pressed against its neighbour.
        // Keep a microscopic gap during sustained contact so the next impulse
        // has a nonzero time interval in which friction can change its speed.
        let shift = max(0,Table.d - (b.p-a.p).len) * 0.5 + (speed < 0.015 ? 2.0e-6 : 1e-11)
        balls[i].p -= n * shift
        balls[j].p += n * shift
        guard speed > 0 else { return }

        let e = Self.ballRestitution
        var normal = (1+e) * speed/2
        if a.id == 0 && report.first.isEmpty {
            report.railsBeforeContact = report.rails.count
            report.first.append(b.id)
            // Handle a split hit symmetrically. Solve the coupled 2×2 normal
            // impulse system when the cue strikes two objects at the same time.
            var others = live & ~(UInt32(1)<<i) & ~(UInt32(1)<<j)
            while others != 0 {
                let k = others.trailingZeroBitCount
                others &= others &- 1
                let c = balls[k], delta = c.p-a.p
                guard delta.len2 < (Table.d+1e-7)*(Table.d+1e-7) else { continue }
                let m = delta.unit
                let second = (a.v-c.v).dot(m)
                guard second > 0 else { continue }
                report.first.append(c.id)
                let coupling = n.dot(m)
                let factor = (1+e)/(4-coupling*coupling)
                let j1 = (2*speed-coupling*second)*factor
                let j2 = (2*second-coupling*speed)*factor
                if j1 > 0 && j2 > 0 {
                    normal = j1
                    let (push, spin) = Self.impulse(a,c,m,j2)
                    balls[i].v -= push
                    balls[k].v += push
                    balls[i].side -= spin
                    balls[k].side -= spin
                    update(k)
                    events.append(Impact(kind:.ball,id:a.id,other:c.id,speed:second,position:(a.p+c.p)/2))
                }
                break
            }
        }
        let (push,spin) = Self.impulse(a,b,n,normal)
        balls[i].v -= push
        balls[j].v += push
        balls[i].side -= spin
        balls[j].side -= spin
        update(i)
        update(j)
        events.append(Impact(kind:.ball,id:a.id,other:b.id,speed:speed,position:(a.p+b.p)/2))
    }

    private mutating func resolve(_ hit: Contact) {
        let i = hit.a, j = hit.b, b = balls[i]
        switch hit.kind {
        case .none: break
        case .balls:
            if balls[j].id == 0 { collide(j,i) } else { collide(i,j) }
        case .rail:
            let incoming = -b.v.dot(hit.normal)
            balls[i].p += hit.normal * (incoming < 0.015 ? 4.0e-6 : 1e-10)
            Self.rebound(&balls[i], normal:hit.normal)
            update(i)
            if incoming > 1e-7 {
                report.rails.append(b.id)
                #if !EIGHT
                if b.id == 19 {
                    let previous = report.blueJawPocket ?? hit.jawPocket
                    report.blueJawPocket = previous == hit.jawPocket ? previous : -1
                }
                #endif
                events.append(Impact(kind:.rail,id:b.id,other:j,speed:incoming,position:b.p))
            }
        case .pocket:
            let remove = ~(UInt32(1)<<i)
            live &= remove
            active &= remove
            spinning &= remove
            balls[i].on = false
            balls[i].v = .zero
            balls[i].roll = .zero
            balls[i].side = 0
            report.potted.append(b.id)
            report.pockets.append(j)
            events.append(Impact(kind:.pocket,id:b.id,other:j,speed:b.v.len,position:b.p))
        }
    }

    mutating func tick() {
        events.removeAll(keepingCapacity:true)
        guard !settled else { return }
        var remaining = Self.step
        var count = 0
        while remaining > 1e-12 && active != 0 {
            let contact = findContact(remaining)
            drift(remaining,contact.t)
            if contact.kind == .none { break }
            resolve(contact)
            remaining *= (1 - contact.t)
            count += 1
            // Bound pathological contact loops in edited or damaged layouts.
            if count >= 96 { break }
        }
        ticks += 1
        report.time = Double(ticks) * Self.step
        if active == 0 || ticks >= 240 * 60 {
            settled = true
            // Side rotation alone cannot displace a stationary ball. End the
            // shot when the last centre stops rather than delaying the turn.
            for i in balls.indices where balls[i].on {
                balls[i].v = .zero
                balls[i].roll = .zero
                balls[i].side = 0
            }
        }
    }

    mutating func finish() {
        while !settled { tick() }
    }
}
