import Foundation

// swiftc -O -whole-module-optimization Sources/Core/*.swift Sources/Game/*.swift Tests/ProTests.swift -o /private/tmp/baize-pro-tests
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
        precondition(pros.filter{TourStats.lookup($0.id).hasMaximum}.count==26)
        var changes = 0
        for (i,pro) in pros.enumerated() {
            precondition(pro.id == i + 1 && Pro.byID(pro.id) == pro)
            precondition(pro.seed == (i < 16 ? i+1 : nil))
            precondition(!pro.name.isEmpty && !pro.region.isEmpty && (1...6).contains(pro.short.count))
            precondition((1...8).contains(pro.signature.count) && (40...58).contains(pro.summary.count),pro.name)
            precondition((0.64...0.94).contains(pro.skill) && (0.035...0.085).contains(pro.volatility))
            let z = pro.profile
            let sample=TourStats.lookup(pro.id)
            precondition(z.scoring==sample.scoring && z.maximums==sample.maximums)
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
        let pro=Pro.byID(12)!
        let starts=(0..<1000).map { Frame(first:1,seed:UInt64($0)) }
        func aimingForMaximum(_ f:Frame,_ p:Pro)->Bool {
            BreakStrategy(f,skill:p.skill,profile:p.profile,scoring:p.profile.scoring!).goal == .maximum
        }
        let attempts=starts.filter{aimingForMaximum($0,pro)}.count
        precondition((10...100).contains(attempts))
        precondition(!starts.contains{aimingForMaximum($0,Pro.byID(17)!)})
        print("Maximum considered at visit start",attempts,"of",starts.count)
        var inspected=0
        for board in TacticsLesson.examples {
            precondition(board.frame.remaining==147 && board.frame.scores==[0,0])
            for player in Pro.all {
                let view=TacticsLesson.consider(board.frame,as:player)!
                precondition(view.planned.before==board.frame && view.played==nil)
                precondition(view.planned.ruling.penalty==0)
                guard let next=view.note.next else {continue}
                let settled=view.planned.after
                guard let lane=Opponent.inspect(next,in:settled),lane.obstruction==nil,
                      (lane.contact-settled.balls[0].p).len>0.26,
                      (lane.aim-settled.balls[next.ball].p).len>0.26 else {continue}
                var isolated=settled
                for i in 1...21 where i != next.ball {isolated.balls[i].on=false}
                let extra=next.ball==1 ? 2:1
                isolated.balls[extra]=Ball(extra,(isolated.balls[0].p+lane.contact)/2)
                let first=Opponent.inspect(next,in:isolated)!
                precondition(first.obstruction?.id==extra && first.cueBlocked)
                isolated.balls[extra].p=(lane.aim+isolated.balls[next.ball].p)/2
                let second=Opponent.inspect(next,in:isolated)!
                precondition(second.obstruction?.id==extra && !second.cueBlocked)
                inspected+=1
            }
        }
        precondition(inspected>15)
        print("✓ Checked both obstruction types for",inspected,"lines")
        print("✓ 32 players planned five identical scoreless opening positions at equal skill")
        let lesson = MaximumLesson.simulate()
        precondition(MaximumLesson.isMaximum(lesson))
        precondition(!MaximumLesson.isMaximum(Array(lesson.dropLast())))
        for (i,h) in lesson.enumerated() {
            guard let note=h.stroke.insight else {preconditionFailure("Missing intent")}
            let study=MasterStudy(h.frame,note,actual:h.stroke.shot)
            let actual=study.played!
            precondition(actual.ruling==h.ruling && actual.report==h.report)
            precondition(h.frame.visitKey==lesson[0].frame.visitKey)
            if let ordinary=study.ordinary {
                precondition(ordinary.ruling.points>0 && ordinary.plan.ball==note.intended.ball &&
                             ordinary.plan.pocket==note.intended.pocket &&
                             abs(ordinary.plan.shot.yaw-note.intended.shot.yaw)<1e-10)
                if ordinary.after.winner==nil {precondition(ordinary.leavesSimple==Opponent.simplePot(ordinary.after))}
            }
            if i==0 {
                let alt=study.alternative!
                precondition(study.comparison(alt,reference:study.planned).contains("无法直切"))
            }
            var low=pro.profile, high=pro.profile
            low.scoring=0.16; high.scoring=0.99
            let a=Opponent.attempt(note.intended,frame:h.frame,skill:pro.skill,style:pro.style,seed:147,profile:low)
            let b=Opponent.attempt(note.intended,frame:h.frame,skill:pro.skill,style:pro.style,seed:147,profile:high)
            precondition(a==b)
            if i<35 { precondition(actual.after==lesson[i+1].frame) }
            else { precondition(actual.after.winner==1 && actual.after.scores==[0,147]) }
            if let follow=study.next { precondition(follow.ruling.points>0 && follow.ruling.penalty==0) }
            if i>=10 {
                let approach=BreakStrategy(h.frame,skill:0.8,profile:Pro.byID(MaximumLesson.playerID)!.profile,scoring:0.8)
                precondition(approach.goal == .maximum)
            }
        }
        print("✓ 36 separate referee rulings and all 35 transitions reproduced a 147 break")
    }
}
