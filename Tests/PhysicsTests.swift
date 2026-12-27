import Foundation

/// Standalone executable. Build with Sources/Core/{Table,Physics}.swift.
/// The random stress harness uses a fixed seed and does not read player saves.
@main enum PhysicsTests {
    private static var checked = 0
    static func check(_ value: @autoclosure () -> Bool, _ reason: @autoclosure () -> String,
                      file: StaticString = #fileID, line: UInt = #line) {
        if !value() { fatalError(reason(), file:file,line:line) }
        checked += 1
    }

    static func run(_ balls:[Ball], _ shot:Shot) -> Physics {
        var sim = Physics(balls:balls,shot:shot)
        sim.finish()
        return sim
    }

    static func energy(_ balls: [Ball]) -> Double {
        // K times 2/m for homogeneous solid spheres.
        var sum = 0.0
        for b in balls where b.on {
            sum += b.v.len2 + 0.4*(b.roll.len2 + b.side*b.side)
        }
        return sum
    }

    static func cloth() {
        let shot = Shot(power:0.18)
        let v = shot.speed
        let slider = Physics(balls:[Ball(0,.zero)],shot:shot)
        let t = v/(3.5*Physics.slideDecel)
        var b = slider.balls[0]
        Physics.advance(&b,duration:t)
        check(abs(b.v.y-5.0/7*v)<1e-12,"Incorrect rolling speed after a centre strike")
        check(b.v == b.roll,"Sliding did not end at the analytic slip time")
        let d = 12.0/49*v*v/Physics.slideDecel
        check(abs(b.p.y-d)<1e-12,"Incorrect sliding distance")
        let full = d + b.v.len2/(2*Physics.rollDecel)
        let sim = run(slider.balls,shot)
        check(abs(sim.balls[0].p.y-full)<1e-10,"Free flight drift")
        check(sim.balls[0].v == .zero && sim.balls[0].roll == .zero, "Nonzero terminal motion")
        check(abs(sim.report.time - (t + b.v.len/Physics.rollDecel)) <= Physics.step,"Wrong stop time")
        for x in [-1.0,0,1] {
            let spinning = Shot(yaw:0.012*x,power:0.55,spin:V(x,0))
            var ball = Physics(balls:[Ball(0,.zero)],shot:spinning).balls[0]
            let initial = ball.side
            Physics.advance(&ball,duration:0.2)
            check(abs(ball.p.x)<1e-8,"Unintended swerve on a level cue")
            check(abs(initial-ball.side-x*22*Table.r*0.2)<1e-12, "Spin decay")
        }
    }

    static func impacts() {
        let b = [Ball(0,.zero),Ball(1,V(0,0.2))]
        let positions = [-1.0,0,1].map { h -> Double in
            var sim = Physics(balls:b,shot:Shot(yaw:0,power:0.42,spin:V(0,h)))
            for _ in 0..<72 { sim.tick() }
            check(sim.report.first == [1], "Head-on encounter was missed")
            return sim.balls[0].p.y
        }
        check(positions[0]<0.12 && positions[1]>0.15 && positions[2]>0.19, "Draw or follow is missing")
        var stun = b
        stun[1].p.y = 0.092
        // Check before the object can return from the opposite cushion.
        var near = Physics(balls:stun,shot:Shot(power:0.5,spin:V(0,-0.07)))
        for _ in 0..<72 { near.tick() }
        check(abs(near.balls[0].p.y - (stun[1].p.y-Table.d))<0.012, "Stun displaced cue")
        // A fast, almost tangential shot spans the entire tiny contact zone
        // between two sample positions. The simulation must still detect it.
        for sign in [-1.0,1.0] {
            var sim = Physics(balls:[Ball(0,.zero), Ball(19,V(Table.d+sign*1e-6,0.214))],
                              shot:Shot(power:1))
            for _ in 0..<14 { sim.tick() }
            check((sign<0) == (sim.report.first == [19]),"Grazing contact crossing was wrong")
        }
        // Equal first impact on two separate objects must be reported together.
        let row = [Ball(0,.zero), Ball(2,V(-0.028,0.2)), Ball(3,V(0.028,0.2))]
        var sim = Physics(balls:row,shot:Shot(power:0.53))
        for _ in 0..<35 { sim.tick() }
        check(sim.report.first.sorted() == [2,3],"Split hit was not recognised")
        check(abs(sim.balls[1].v.x + sim.balls[2].v.x)<1e-8, "Split hit symmetry lost")
        check(abs(sim.balls[1].v.y - sim.balls[2].v.y)<1e-8, "Split hit asymmetry")
        let velocities = [-0.5,0.0,0.5].map { side -> V in
            var b = Ball(0,V(0,Table.l-Table.r))
            b.roll = V(0,1)
            b.v = V(0,1)
            b.side = side
            Physics.rebound(&b,normal:V(0,-1))
            check(abs(b.v.y + Physics.railRestitution) < 1e-12, "Normal cushion restitution")
            return b.v
        }
        check(velocities[0].x < -0.1 && velocities[1].x == 0 && velocities[2].x > 0.1, "Side spin response")
        // Allow a shot away from a touching ball without a ghost impact.
        let touching = [Ball(1,V(0,Table.d)),Ball(0,.zero)]
        let away = run(touching, Shot(yaw:.pi,power:0.12))
        check(away.report.first.isEmpty,"Separating touching balls made an impact")
        let into = run(touching, Shot(power:0.12))
        check(into.report.first == [1],"Instant impact missed on reordered array")
    }

    static func pockets() {
        for (index,target) in Table.pockets.enumerated() {
            for power in [0.42,1.0] {
                let sim = run([Ball(0,.zero)], Shot(yaw:target.yaw,power:power))
                check(sim.report.potted == [0] && sim.report.pockets == [index], "Missed pocket \(index)")
                check(!sim.balls[0].on && sim.balls[0].v == .zero, "Potted cue still in play")
            }
        }
        let scratch = run([Ball(0,.zero),Ball(9,V(0.6,0))], Shot(yaw:.pi/2,power:0.4))
        check(scratch.report.first == [9] && scratch.report.potted.first == 9, "Object did not enter middle")
        let outside = run([Ball(0,V(0,0.052))],Shot(yaw:.pi/2,power:0.42))
        check(outside.report.potted.isEmpty && outside.report.rails.first == 0, "Jaw near miss was swallowed")
        let down = run([Ball(0,V(Table.w-Table.r-0.001,0.82))],Shot(yaw:0,power:0.4))
        check(down.report.pockets == [5],"Along-rail corner pot is blocked")
    }

    static func consistency() {
        let rack = Table.rack()
        let shot = Shot(yaw:(rack[10].p-rack[0].p).yaw,power:0.86,spin:V(0.31,-0.42))
        var preview = Physics(balls:rack,shot:shot)
        var contacts = 0
        while !preview.settled {
            preview.tick()
            contacts += preview.events.count
        }
        let full = run(rack,shot)
        check(preview.report == full.report && preview.balls == full.balls, "Prediction and replay diverged")
        check(contacts>0 && !full.report.first.isEmpty, "No impacts emitted")
        preview.tick()
        check(preview.events.isEmpty && preview.report == full.report, "A completed shot advanced")
    }

    /// A deterministic mixture of hard breaks, pocket grazes, open-table
    /// cut shots, and a tightly touching pair against a cushion.
    static func stress(_ count:Int) {
        var state:UInt64 = 347135
        func rand() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / 9007199254740992
        }
        var longest = 0.0, impacts = 0, potted = 0
        let start = ProcessInfo.processInfo.systemUptime
        for index in 0..<count {
            let spin = V(rand()*2-1,rand()*2-1)
            var shot = Shot(yaw:(rand()-0.5)*2*Double.pi,power:pow(rand(),0.45),spin:spin)
            var balls = [Ball(0,V((rand()-0.5)*1.7,(rand()-0.5)*3.4))]
            switch index%4 {
            case 0:
                balls = Table.rack()
                if rand()<0.35 { balls.removeLast(3) }
                shot.yaw = (V(0.28*(rand()-0.5),1.03)-balls[0].p).yaw
            case 1:
                let pc = Table.pockets[Int(rand()*6)]
                let target = pc+V(rand()-0.5,rand()-0.5)*0.12
                shot.yaw = (target-balls[0].p).yaw
            case 2:
                while balls.count<22 {
                    let pos = V((rand()-0.5)*1.72,(rand()-0.5)*3.515)
                    if balls.allSatisfy({(pos-$0.p).len>Table.d+0.00001}) {
                        balls.append(Ball(balls.count,pos))
                    }
                }
                let k = Int(rand()*21)+1
                let offset = balls[k].p-balls[0].p
                shot.yaw = offset.yaw+clamp((rand()-0.5)*0.09/offset.len,-0.1,0.1)
            default:
                let pos = V(-Table.w+Table.r,0.35)
                balls = [Ball(0,V(pos.x+0.04+rand()*0.09,-0.6+0.7*rand())),Ball(1,pos),
                         Ball(2,pos+V(0,Table.d+0.000000001))]
                shot.yaw = (pos-balls[0].p).yaw+(rand()-0.5)*0.02
            }
            var p = Physics(balls:balls,shot:shot)
            var previous = energy(p.balls)
            while !p.settled {
                p.tick()
                let current = energy(p.balls)
                check(current <= previous+1e-8, "Energy gain at \(index), \(p.report.time)")
                previous = current
                impacts += p.events.count
            }
            longest = max(longest,p.report.time)
            potted += p.report.potted.count
            check(p.report.time<25, "Pathological settlement at \(index)")
            let ids = p.report.potted
            check(Set(ids).count == ids.count && ids.count == p.report.pockets.count, "Duplicate pot report")
            for i in p.balls.indices where p.balls[i].on {
                let q = p.balls[i].p
                check(abs(q.x)<Table.w+0.01 && abs(q.y)<Table.l+0.01, "Escaped table at \(index)")
                for j in 0..<i where p.balls[j].on {
                    check((q-p.balls[j].p).len > Table.d-5e-6, "Overlap at \(index), \(i), \(j)")
                }
            }
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        print(String(format:"%d stress shots · %d events · %d pots · longest %.3f s · tested in %.2f s",
                     count,impacts,potted,longest,elapsed))
    }

    static func main() {
        cloth()
        impacts()
        pockets()
        consistency()
        stress(max(0,Int(CommandLine.arguments.dropFirst().first ?? "2000") ?? 2000))
        print("Physics passed \(checked) checks")
    }
}
