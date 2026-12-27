import Foundation

// swiftc -O -whole-module-optimization Sources/Core/*.swift Sources/Game/Pros.swift Tests/ProTests.swift -o /private/tmp/baize-pro-tests
// These are paired simulations of tactical decisions, not player statistics.
// Every row sees exactly the same layouts, skill and seed for each stroke.
private struct Layouts {
    var state: UInt64 = 20260418

    mutating func unit() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / 9007199254740992
    }

    mutating func board(_ reds: Int) -> Frame {
        var f = Frame()
        f.inHand = false
        for i in 0...15 { f.balls[i].on = false }
        for id in 0...reds {
            while true {
                let point = V((unit() - 0.5) * 1.64, (unit() - 0.5) * 3.36)
                if f.balls.allSatisfy({ !$0.on || ($0.p - point).len > 0.076 }) {
                    f.balls[id] = Ball(id, point)
                    break
                }
            }
        }
        return f
    }
}

private struct Sample {
    var attempts = 0, middle = 0, doubles = 0, safeties = 0, cover = 0, long = 0
    var made = 0, follow = 0, high = 0, hooked = 0, calledDouble = 0
    var speed = 0.0
    var actions = [Plan]()

    mutating func record(_ frame: Frame, style: Style, profile: PlayerProfile?, key: UInt64) {
        let choice = Opponent.decision(frame: frame, skill: 0.84, style: style, seed: key, profile: profile)
        let plan = choice.plan
        actions.append(plan)
        var f = frame
        var sim = Physics(balls: f.balls, shot: plan.shot)
        sim.finish()
        precondition(sim.settled && plan.shot.power.isFinite && plan.shot.spin.len <= 1.000001)
        let result = f.apply(sim.report, balls: sim.balls)
        if plan.pocket != nil {
            attempts += 1
            speed += plan.shot.speed
            if (frame.balls[plan.ball].p - frame.balls[0].p).len >= Table.l { long += 1 }
            if plan.tactic == .middle { middle += 1 }
            if plan.tactic == .bank {
                doubles += 1
                let pocket = sim.report.potted.firstIndex(of: plan.ball).map { sim.report.pockets[$0] }
                if result.points > 0 && sim.report.rails.contains(plan.ball) && pocket == plan.pocket {
                    calledDouble += 1
                }
            }
            if result.points > 0 {
                made += 1
                if Opponent.simplePot(f) { follow += 1 }
                if Opponent.pots(balls: f.balls, target: f.target).contains(where: { $0.ball == 21 }) {
                    high += 1
                }
            }
        } else if plan.tactic == .safety {
            safeties += 1
            if choice.seeksCover { cover += 1 }
            if result.penalty == 0 && result.points == 0 && f.isSnookered() { hooked += 1 }
        }
    }

    var meanSpeed: Double { speed / Double(max(1,attempts)) }
    var nextRate: Double { Double(follow) / Double(max(1,made)) }

    func report(_ label: String) {
        let attack = "attack \(attempts) middle \(middle) long \(long) double \(calledDouble)/\(doubles)"
        let safe = "safety \(safeties) seek-cover \(cover) hook \(hooked)"
        let position = "next-open \(follow)/\(made) black \(high)"
        print(label, attack, safe, position, String(format: "mean attack %.2f m/s",meanSpeed))
    }
}

@main private struct ProTests {
    static func roster(_ frames: [Frame]) {
        let pros = Pro.all
        precondition(pros.count == 32)
        precondition(Pro.byID(Int.min) == nil && Pro.byID(0) == nil && Pro.byID(33) == nil)
        precondition(Set(pros.map(\.english)).count == 32 && Set(pros.map(\.short)).count == 32)
        precondition(Set(pros.map(\.profile)).count == 32 && Set(pros.map(\.summary)).count == 32)
        var changes = 0
        for (i,pro) in pros.enumerated() {
            precondition(pro.id == i + 1 && Pro.byID(pro.id) == pro)
            precondition(pro.seed == (i < 16 ? i+1 : nil))
            precondition(!pro.name.isEmpty && !pro.region.isEmpty && (1...6).contains(pro.short.count))
            precondition((1...8).contains(pro.signature.count) && (40...58).contains(pro.summary.count),pro.name)
            precondition((0.64...0.94).contains(pro.skill) && (0.035...0.085).contains(pro.volatility))
            let z = pro.profile
            let weights = [z.aggression,z.long,z.middle,z.doubles,z.position,z.pace,z.cover,z.black]
            precondition(weights.allSatisfy { (-1.0...1.0).contains($0) })
            var changed = false
            for (j,frame) in frames.prefix(24).enumerated() {
                let key = UInt64(147 + 17 * j)
                let pick = Opponent.plan(frame:frame,skill:pro.skill,style:pro.style,seed:key,profile:z)
                let base = Opponent.plan(frame:frame,skill:pro.skill,style:pro.style,seed:key)
                if j == 0 {
                    let again = Opponent.plan(frame:frame,skill:pro.skill,style:pro.style,seed:key,profile:z)
                    precondition(pick == again)
                    let neutral = Opponent.plan(frame:frame,skill:pro.skill,style:pro.style,seed:key,profile:PlayerProfile())
                    precondition(base == neutral)
                }
                if pick != base { changed = true; break }
            }
            if changed { changes += 1 }
        }
        precondition(changes == pros.count)
        print("32 profiles validated.",changes,"changed a stroke versus their base style in the first 24 boards.")
    }

    static func main() {
        let n = 192
        var layouts = Layouts()
        let frames = (0..<n).map { layouts.board(1 + $0 % 7) }
        roster(frames)
        func sample(_ id: Int?, styled: Bool = true) -> Sample {
            let pro = id.flatMap { Pro.byID($0) }
            let style = pro?.style ?? .balanced
            var result = Sample()
            for (i,f) in frames.enumerated() {
                result.record(f,style:style,profile:styled ? pro?.profile : nil,key:UInt64(3104+i*31))
            }
            result.report((pro?.short ?? "neutral") + (styled ? "" : " style only"))
            return result
        }
        let neutral = sample(nil)
        let ronnie = sample(12)
        let higgins = sample(5)
        let selby = sample(7)
        let ding = sample(16)
        let trump = sample(2)
        let williams = sample(6)
        precondition(ronnie.middle > neutral.middle)
        precondition(higgins.doubles > neutral.doubles && higgins.calledDouble > 0)
        precondition(selby.safeties > neutral.safeties && selby.cover > neutral.cover)
        precondition(trump.meanSpeed > williams.meanSpeed)
        precondition(ding.nextRate > neutral.nextRate && ding.high > neutral.high)
        precondition(selby.hooked > neutral.hooked)
        precondition(trump.long > neutral.long)
        for (id,profile) in [(12,ronnie),(5,higgins),(7,selby),(16,ding)] {
            let styleOnly = sample(id,styled:false)
            let different = zip(profile.actions,styleOnly.actions).filter { $0 != $1 }.count
            precondition(different > n/12)
            print(Pro.byID(id)!.short,"changed",different,"of",n,"plans versus the same style alone")
        }
        // A tactical preference must never alter the physical result of a
        // fixed route or produce a different error draw for an identical key.
        let frame = frames.first { !Opponent.pots(balls:$0.balls,target:1).isEmpty }!
        let route = Opponent.pots(balls:frame.balls,target:1)[0]
        for pro in Pro.all {
            let a = Opponent.attempt(route,frame:frame,skill:pro.skill,style:pro.style,seed:47)
            let b = Opponent.attempt(route,frame:frame,skill:pro.skill,style:pro.style,seed:47,profile:pro.profile)
            precondition(a == b)
        }
        print("✓ Same delivery for a fixed stroke across profile and style-only paths")
    }
}
