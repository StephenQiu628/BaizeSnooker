import Foundation

/// Standalone with Sources/Core/*.swift and Sources/Game/OpeningLag.swift.
@main struct OpeningLagTests {
    private static var checks = 0
    private static func check(_ ok: @autoclosure () -> Bool, _ label: String,
                              line: Int = #line) {
        if !ok() { print("Opening lag regression at \(line): \(label)"); exit(1) }
        checks += 1
    }

    private static func physics() {
        for power in [0,0.25,0.45,OpeningLag.suggestedPower,0.65,1] {
            let lag = OpeningLag(seed:17,skill:0.91,power:power)
            check(lag.valid && !lag.automatic && lag.powers[0] == power,"manual power delivered unchanged")
            check(lag.positions(at:0) == OpeningLag.starts,"start on baulk")
            check(lag.positions(at:-1) == OpeningLag.starts,"clamp before the animation")
            let paths = lag.paths
            var seconds = 0.0
            for lane in 0...1 {
                let start = OpeningLag.starts[lane]
                var sim = Physics(balls:[Ball(0,start)],shot:Shot(power:lag.powers[lane]))
                var ticks = 0
                var rails: [Int] = []
                var sampled = [start]
                while !sim.settled {
                    sim.tick()
                    ticks += 1
                    for event in sim.events where event.kind == .rail { rails.append(event.other) }
                    if ticks%4 == 0 || sim.settled { sampled.append(sim.balls[0].p) }
                }
                seconds = max(seconds,sim.report.time)
                check(paths[lane] == sampled,"full solver path")
                check(sampled.allSatisfy { $0.x == start.x },"vertical cue action")
                check(lag.legal[lane] == (rails.first == 3) && Set(rails).isSubset(of:[0,3]),
                      "top cushion required, only end cushions struck")
                let stop = sim.balls[0].p
                check(lag.positions(at:sim.report.time)[lane] == stop,"individual stopping time")
                check(lag.positions(at:100)[lane] == stop,"hold after stop")
                check(lag.distances[lane] == stop.y+Table.l && lag.distances[lane] >= Table.r-1e-6,
                      "distance measured at ball centre")
                let mid = OpeningLag.sampleStep/2
                let halfway = (sampled[0]+sampled[1])*0.5
                check((lag.positions(at:mid)[lane]-halfway).len < 1e-9,"interpolated display frame")
            }
            check(seconds == lag.duration,"both whites stop before result")
            if power == 0 { check(lag.winner == 1 && !lag.legal[0],"failure to reach top loses") }
        }
    }

    private static func reproducible() throws {
        let lag = OpeningLag(seed:7,skill:0.84)
        check(lag.automatic && lag == OpeningLag(seed:7,skill:0.84),"automatic lag repeats exactly")
        let draw = OpeningLag(seed:7,skill:0.84,power:lag.powers[1])
        check(draw.legal == [true,true] && draw.winner == nil && draw.distances[0] == draw.distances[1],
              "identical legal strikes require another lag")
        let again = OpeningLag(seed:7,skill:0.84,power:lag.powers[1],attempt:draw.attempt+1)
        check(again.powers[0] == draw.powers[0] && again.powers[1] != draw.powers[1] &&
              again.attempt == 2 && again.winner != nil,"new attempt changes computer delivery")
        for result in [lag,draw,again] {
            let data = try JSONEncoder().encode(result)
            check(data.count < 180,"save only the small input record")
            let copy = try JSONDecoder().decode(OpeningLag.self,from:data)
            check(copy == result && copy.paths == result.paths && copy.winner == result.winner,
                  "resumption neither rerolls the opponent nor changes the winner")
        }
        for invalid in ["[]","[0.3]","[0.3,1.2]","[-0.01,0.53]","[0.21,0.24,0.2]"] {
            let data = Data("{\"powers\":\(invalid),\"attempt\":1,\"automatic\":false}".utf8)
            check((try? JSONDecoder().decode(OpeningLag.self,from:data)) == nil,"bad lane data rejected")
        }
    }

    private static func calibration() {
        var beginner = 0.0, professional = 0.0
        var newPaces = Set<Double>()
        let count = 64
        for seed in 1...count {
            let a = OpeningLag(seed:UInt64(seed),skill:0.2)
            let b = OpeningLag(seed:UInt64(seed),skill:0.96)
            check(a.powers[0] == b.powers[0],"opponent level does not affect player delivery")
            newPaces.insert(b.powers[1])
            beginner += a.distances[1]-Table.r
            professional += b.distances[1]-Table.r
            for lag in [a,b] where lag.legal == [true,true] {
                let delta = lag.distances[0]-lag.distances[1]
                check(lag.winner == (abs(delta) <= 0.0005 ? nil : (delta < 0 ? 0 : 1)),
                      "judge uses distances only")
            }
        }
        check(newPaces.count == count,"different deliveries even at high skill")
        check(professional > 0 && professional < beginner*0.7,"skill affects the spread without perfecting it")
        let centre = OpeningLag.suggestedPower
        let samples = (0...14).map { OpeningLag(seed:19,skill:0.8,power:centre+Double($0)*0.001) }
        let best = samples.min { $0.distances[0] < $1.distances[0] }!
        check(best.distances[0] < Table.r+0.015,"a reachable 0.1 percent setting within 15 mm")
        check(best.winner == 0,"a well-judged hit can win")
        let scale = 100/Double(count)
        print(String(format:"Lag trials · mean gaps %.2f / %.2f cm · %.1f%% starting power · %.1f%% best sampled power",
                     beginner*scale,professional*scale,centre*100,best.powers[0]*100))
    }

    private static func blueOrder() throws {
        var normal = Frame()
        check(!normal.chooseBlue(1),"no decider choice in a standard frame")
        var f = Frame(first:0,special:.shootout)
        check(!f.chooseBlue(1),"not before a tie")
        f.finishClock()
        check(f.blueDecider && !f.chooseBlue(2) && !f.chooseBlue(-1),"only players 0 and 1 allowed")
        check(f.chooseBlue(1) && f.turn == 1 && f.specialStateValid,"lag winner can reverse break-off order")
        let data = try JSONEncoder().encode(f)
        f = try JSONDecoder().decode(Frame.self,from:data)
        let miss = StrokeReport(first:[19])
        let pot = StrokeReport(first:[19],potted:[19],pockets:[4])
        f.apply(miss,balls:f.balls)
        check(f.turn == 0 && !f.chooseBlue(1) && f.specialStateValid,"order frozen after first blue")
        f.apply(miss,balls:f.balls)
        check(f.turn == 1 && !f.chooseBlue(0) && f.specialStateValid,"same order on later pairs")
        f.apply(pot,balls:f.balls)
        check(f.winner == nil && f.specialStateValid,"opponent may still respond")
        f.apply(miss,balls:f.balls)
        check(f.winner == 1 && f.bluePots == [0,1] && !f.chooseBlue(0) && f.specialStateValid,
              "equal attempts still required after reversing order")
    }

    static func main() throws {
        physics()
        try reproducible()
        calibration()
        try blueOrder()
        print("Opening lag · \(checks) checks passed")
    }
}
