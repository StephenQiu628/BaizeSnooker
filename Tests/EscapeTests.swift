import Foundation

// Reproducible artificial table positions. These results describe the model,
// never a measured tour average. Use the actual delivery and referee throughout.
@main struct EscapeTests {
    static func setup(_ items:[Int:V],on target:Int=1)->Frame {
        var f=Frame()
        f.inHand=false;f.target=target
        for i in f.balls.indices {f.balls[i]=Ball(i,items[i] ?? .zero,on:items[i] != nil)}
        return f
    }
    static func examples()->[(String,Frame)] {
        var pack=Frame()
        pack.inHand=false
        pack.balls[0]=Ball(0,V(0,-1.31));pack.balls[18]=Ball(18,V(0,-1.17))
        return [
            ("edge",setup([0:V(0,-0.7),1:V(0,0.7),19:V(0.07,0)])),
            ("short",setup([0:V(0.35,-0.91),1:V(0.39,-0.41),19:V(0.37,-0.66)])),
            ("mid",setup([0:V(0,-0.45),1:V(0,1.05),19:V(0,0.3)])),
            ("long",setup([0:V(0,-1.41),1:V(0.145,1.56),19:V(0.07,0)])),
            ("pack",pack),
            ("tight",setup([0:V(0.25,-1.36),1:V(0.21,1.34),19:V(0.25,-1.303)]))
        ]
    }
    static func check(_ valid:Bool,_ message:String,_ line:Int = #line) {
        if !valid {fatalError("Escape regression at \(line): \(message)")}
    }
    static func shoot(_ f:inout Frame,_ s:Shot)->Ruling {
        var sim=Physics(balls:f.balls,shot:s)
        sim.finish()
        check(sim.settled,"unsettled stroke")
        return f.apply(sim.report,balls:sim.balls,direction:s.direction)
    }
    static func chase() {
        let template=setup([0:V(0,-0.6),20:V(0.35,-0.3),21:V(0,0.6)],on:6)
        // A tie allows a re-spotted black. At each threshold the next
        // standard foul is sufficient even if it only brings scores level.
        for (on,left,penalty) in [(1,35,4),(2,27,4),(3,25,4),(4,22,4),(5,18,5),(6,13,6)] {
            var f=Frame(first:1)
            f.target=on;f.inHand=false
            for i in 1...21 where Table.value(i)<on || (i>1 && i<=15) {f.balls[i].on=false}
            check(f.remaining==left,"table value \(on)")
            for extra in -1...(3*penalty+1) {
                f.scores=[left+extra,0]
                let count=extra<=0 ? 0:1+(extra-1)/penalty
                check(f.snookersNeeded(by:1)==count && f.snookersNeeded(by:0)==0,"needed \(on),\(extra)")
                check(f.computerWouldConcede == (count>3),"concession threshold \(on),\(extra)")
            }
            f.run=1
            check(!f.computerWouldConcede,"complete an ongoing visit")
        }
        var optional=template
        optional.target=0;optional.scores=[0,25]
        check(optional.remaining==20 && !optional.computerWouldConcede,"optional colour stays playable")
        optional.scores=[25,0]
        check(optional.snookersNeeded(by:1)==3,"no bonus colour for the waiting player")
        var chasing=template
        chasing.turn=1;chasing.scores=[30,0]
        check(chasing.mustKeepPink,"do not recommend a losing pink")
        let safe=Opponent.decision(frame:chasing,skill:0.84,style:.safety,seed:21)
        check(safe.plan.tactic == .safety && safe.seeksCover,"seek a snooker with three needed")
        check(shoot(&chasing,safe.plan.shot).points==0 && chasing.winner==nil,"keep pink in play")

        // A failed escape can leave a second snooker. In this case the
        // computer should ask for play as it lies even with no miss call.
        let returning=Match(.ranking,Rival("对手",0.84,.safety),0,seed:21)
        returning.frame=setup([0:V(0,-1.48),20:V(0,0.82),21:V(0,0.10)],on:6)
        returning.frame.scores=[30,0]
        let deadWeight=Shot(yaw:.pi/2,power:0.01)
        var weak=Physics(balls:returning.frame.balls,shot:deadWeight)
        weak.finish()
        returning.resolve(weak,Stroke(shot:deadWeight))
        check(returning.frame.scores==[30,6] && returning.memo?.ruling.miss==false,"points needed, no miss")
        check(returning.requestedByCPU==true && returning.frame.turn==0 && returning.draft==nil &&
              returning.frame.retries==0 && returning.frame.balls==weak.balls,"given back from current position")
        // A free ball is conditional. When it is easy, take that extra
        // six points. Never credit them if the ordinary pink is chosen.
        var free=setup([0:V(-0.40,-0.23),20:V(0.66,-0.23),21:V(0.44,-0.23)],on:6)
        free.scores=[22,0]
        free.apply(StrokeReport(),balls:free.balls)
        check(free.freeBallAvailable && free.remaining==19 && free.snookersNeeded(by:1)==0 &&
              free.snookersNeeded(by:1,usingFreeBall:false)==1 && free.mustKeepPink,"conditional free ball")
        check(!Opponent.returnSnooker(free) && !free.computerWouldConcede,"take simple free ball")
        let extra=Opponent.plan(frame:free,skill:0.91,style:.safety,seed:22)
        check(extra.freeBall==21 && extra.ball==21,"nominate black rather than lose on pink")

        var extraRun=Physics(balls:free.balls,shot:extra.shot)
        extraRun.finish()
        let reward=free.apply(extraRun.report,balls:extraRun.balls,freeBall:extra.freeBall,direction:extra.shot.direction)
        check(reward.points==6 && free.target==6 && !free.mustKeepPink && free.balls[21].on,"black respotted, pink still on")

        // Three different snookered positions after successive cushion escapes.
        // Request play from where the cue stopped, never reset any ball or score.
        for lead in [30,31] {
            var f=setup([0:V(-0.39,0.12),20:V(0.50,0.045),21:V(-0.23,0.105)],on:6)
            f.scores=[lead,0]
            let attempts=[Shot(yaw:2.4850000000000003,power:0.55),
                          Shot(yaw:4.7250000000000005,power:0.48),
                          Shot(yaw:0.31500000000000006,power:0.45)]
            for (i,s) in attempts.enumerated() {
                let before=f
                check(f.fullyBlocked && f.snookersNeeded(by:1)==3-i,"snooker \(i+1)")
                var sim=Physics(balls:f.balls,shot:s)
                sim.finish()
                let r=f.apply(sim.report,balls:sim.balls,direction:s.direction)
                check(sim.report.rails.first==0 && r.penalty==6 && !r.miss,"six points without replacement")
                check(f.scores==[lead,6*(i+1)] && f.winner==nil && !f.computerWouldConcede,"stay at table")
                check(!f.requestReplay(from:before,restore:true),"no replacement when penalties required")
                if i<2 {
                    check(f.freeBallAvailable && f.requestReplay(from:before,restore:false),"play again as it lies")
                    check(f.balls==sim.balls && f.retries==0 && !f.freeBallAvailable,"new position")
                }
            }
            check(!f.freeBallAvailable && f.turn==1 && f.snookersNeeded(by:1)==0,"pink on")
            check(shoot(&f,Shot(yaw:0.26427879312256364,power:0.36139951568955153)).points==6,"pot pink")
            check(shoot(&f,Shot(yaw:-1.6377097713861948,power:0.35626201543603114)).points==7,"pot black")
            check(f.scores==[lead,31],"three penalty awards plus clearance")
            if lead==30 {check(f.winner==1,"comeback win")}
            else {check(f.winner==nil && f.tieBreak && f.blackChoice != nil,"comeback tie")}
        }
        print("Three-snooker chase · 30–0 → 30–18 → 30–31 and 31–0 → re-spotted black")
    }

    static func returns() throws {
        var base=Frame(first:1)
        for id in 2...15 {base.balls[id].on=false}
        base.inHand=false;base.balls[0]=Ball(0,V(0,-0.45));base.balls[1]=Ball(1,V(0,0.67))
        check(base.fullyBlocked,"blue blocks both edges")
        let routes=CushionSearch(balls:base.balls,target:1).routes(proofOnly:true)
        check(!routes.isEmpty,"provable escape")
        // The normal display shows a single rebound. A proof may use
        // more cushions, so choose an actual single-rail shot for this UI check.
        let rebound=CushionSearch(balls:base.balls,target:1).routes().first {
            guard $0.rails==1 else {return false}
            var trial=base
            return shoot(&trial,$0.shot).penalty==0
        }
        guard let shot=rebound?.shot else {fatalError("Expected a legal one-cushion route for the guide")}
        let limited=Prediction(balls:base.balls,shot:shot,stopAtFirstRail:true)
        check(limited.hitsRail && limited.first==nil && limited.incoming.count==2 &&
              limited.outgoing.isEmpty && limited.object.isEmpty && limited.pot==nil &&
              limited.ghost==nil && limited.stop==nil,"first cushion only")
        let normal=Prediction(balls:base.balls,shot:shot)
        check(normal.first==1 && normal.ghost != nil && normal.incoming.starts(with:limited.incoming),"full guide")
        let rival=Career().opponent
        var match=Match(.ranking,rival,0,seed:147)
        match.frame=base
        let bad=Shot(yaw:0,power:0.22)
        for i in 1...3 {
            var sim=Physics(balls:match.frame.balls,shot:bad)
            sim.finish()
            match.resolve(sim,Stroke(shot:bad,tactic:.escape,choice:ShotChoice(id:1,seeksCover:false)))
            check(match.memo?.ruling.miss==true && match.offeredReplay && match.askAgain(restore:true),"restore blocked")
            check(match.frame.balls==base.balls && match.frame.retries==i && match.frame.scores==[5*i,0],"each penalty counts")
            check(!match.frame.missWarning && match.frame.winner==nil,"no full-ball warning through a snooker")
            match=try JSONDecoder().decode(Match.self,from:JSONEncoder().encode(match))
        }
        var sim=Physics(balls:match.frame.balls,shot:shot)
        sim.finish()
        match.resolve(sim,Stroke(shot:shot,tactic:.escape,choice:ShotChoice(id:1,seeksCover:false)))
        let e=match.report!.rivalEscapes!
        check(match.frame.retries==0 && e.valid && e.first.attempts==1 && e.first.made==0,"one first attempt")
        check(e.repeatShot.attempts==3 && e.repeatShot.made==1 && match.report!.escape.attempts==4,"separate retries")
        let user=Match(.ranking,rival,0,seed:255)
        user.frame=base;user.frame.turn=0
        user.resolve(sim,Stroke(shot:shot))
        check(user.report?.humanEscapes?.first.made==1 && user.report?.rivalEscapes==nil &&
              user.report?.escape.attempts==0 && user.report?.valid==true,"separate player escape")
        var crossing=base
        crossing.scores=[31,0]
        let prior=crossing
        let r=shoot(&crossing,bad)
        check(r.penalty==5 && !r.miss,"foul itself takes frame past points available")
        check(!crossing.requestReplay(from:prior,restore:true),"cannot replace")
        var trapped=setup([0:.zero,1:V(0.2,1.22)])
        for id in 16...21 {trapped.balls[id]=Ball(id,V.dir(Double(id-16) * .pi/3)*0.054)}
        check(trapped.fullyBlocked && CushionSearch(balls:trapped.balls,target:1).routes(proofOnly:true).isEmpty,"no verified escape")
        let forced=shoot(&trapped,bad)
        check(forced.penalty>=4 && !forced.miss,"no automatic miss when surrounded")
        print("Escapes · first cushion guide · physical contact · replacement · saved retries · both player reports")
    }
    // A colour hides one edge and the rail cuts off the other. A straight
    // hit is still possible in between. Mirror both real self-play layouts.
    static func railWindows() {
        let cases = [
            (V(0.028641,-0.060626), V(0.857519,1.686957), V(0.001489,0.003601), 0.455, V(0.0025,0)),
            (V(-0.860689,0.726614), V(0.428198,1.735385), V(0.072891,1.430743), 0.8785, V(0,0.010))
        ]
        for (cue,red,blue,yaw,shift) in cases {
            for sign in [1.0,-1.0] {
                let shot = Shot(yaw:yaw + (sign < 0 ? .pi : 0), power:0.42)
                var f = setup([0:sign * cue, 1:sign * red, 19:sign * blue])
                check(f.isSnookered() && !f.hasDirectContact(fullOnly:true) && !f.fullyBlocked,
                      "rail leaves a thin but legal direct cut")
                var sim = Physics(balls:f.balls, shot:shot)
                sim.finish()
                check(sim.report.railsBeforeContact == 0 && sim.report.first == [1] &&
                      f.apply(sim.report, balls:sim.balls, direction:shot.direction).penalty == 0,
                      "direct route verified by physical stroke")
                var closed = setup([0:sign * cue, 1:sign * red, 19:sign * (blue + shift)])
                check(closed.fullyBlocked && shoot(&closed, shot).penalty == 5,
                      "moving the blue closes the gap")
            }
        }
    }
    static func corridors() {
        var f = setup([0:V(0,-0.45), 1:V(0,1.05), 19:V(0,0.3)])
        let routes = CushionSearch(balls:f.balls,target:1).routes()
        guard let route = routes.first(where: { $0.rails == 1 && $0.farMargin > $0.margin }) else {
            fatalError("Missing off-centre one-rail option")
        }
        let sigma = route.dispersion(read:0.012, cue:0.001)
        let estimate = route.contactEstimate(sigma:sigma)
        let z = sigma * sqrt(2)
        check(estimate > erf(route.margin / z) && estimate < erf(route.farMargin / z),
              "both sides of the available angle matter")
        // Same line to the same red. A colour behind the cue obstructs
        // the bridge without moving the contact window on the other side.
        f.balls[16] = Ball(16, f.balls[0].p - route.shot.direction * 0.14)
        guard let impeded = CushionSearch(balls:f.balls,target:1).routes().first(where: {
            $0.shot == route.shot && $0.target == route.target
        }) else { fatalError("Bridge ball should leave the route available") }
        let wide = impeded.dispersion(read:0.012, cue:0.001)
        check(impeded.bridge > route.bridge && wide > sigma &&
              impeded.contactEstimate(sigma:wide) < estimate, "obstructed bridge")
    }

    static func restoredSample(_ base:Frame, _ n:Int, first:Int) {
        var f = base
        let straight = Shot(yaw:(f.balls[1].p - f.balls[0].p).yaw, power:0.45)
        for _ in 0..<2 {
            let prior = f
            check(shoot(&f, straight).miss && f.requestReplay(from:prior, restore:true),
                  "blue hit first and referee restored the balls")
        }
        check(f.retries == 2 && f.balls == base.balls, "same table after two retakes")
        var ok = 0
        for i in 0..<n {
            var trial = f
            let plan = Opponent.plan(frame:f, skill:0.92, style:.balanced, seed:1234147 &+ UInt64(i))
            if shoot(&trial, plan.shot).penalty == 0 { ok += 1 }
        }
        print("long · two retakes · skill 0.92 · \(ok)/\(n) versus first \(first)/\(n)")
        if n >= 150 { check(ok > first && ok < n, "retakes help but do not guarantee contact") }
    }

    static func sample(_ n:Int) {
        var clean:[String:[Int]]=[:]
        for (tag,base) in examples() {
            check(base.isSnookered() && base.fullyBlocked == (tag != "edge"),"edge versus full block")
            var totals:[Int]=[],results:[String]=[]
            for skill in [0.20,0.58,0.92] {
                var ok=0,safe=0,rails=[0,0,0,0]
                for i in 0..<n {
                    var f=base
                    let p=Opponent.plan(frame:f,skill:skill,style:.balanced,seed:1234147 &+ UInt64(i))
                    var sim=Physics(balls:f.balls,shot:p.shot)
                    while !sim.settled && sim.report.first.isEmpty {sim.tick()}
                    sim.finish()
                    let k=min(3,sim.report.railsBeforeContact ?? 0)
                    let r=f.apply(sim.report,balls:sim.balls,direction:p.shot.direction)
                    if r.penalty==0 {
                        ok+=1;rails[k]+=1
                        if r.points>0 || !Opponent.simplePot(f) {safe+=1}
                    }
                }
                totals.append(ok)
                results.append("\(ok)/\(n) contained \(safe) rails \(rails)")
                if tag=="tight" {check(rails[0]+rails[1]==0,"requires multiple cushions")}
            }
            clean[tag]=totals
            print(tag,"· skill 0.20 / 0.58 / 0.92 ·",results.joined(separator:" | "))
            if tag == "long" { restoredSample(base, n, first:totals[2]) }
            fflush(stdout)
        }
        if n>=150 {
            for name in ["short","mid","long","pack","tight"] {
                let hits=clean[name]!
                check(hits[2]>hits[0] && hits[1]>0,"skill differentials \(name)")
            }
            check(clean["short"]![0]>clean["long"]![0]+n/5,"length matters")
            check(clean["short"]![2] > clean["long"]![2] + n/10 && clean["long"]![2] > n/2,
                  "elite players can miss a long isolated red despite a clear rebound")
            check(clean["pack"]![2] > clean["long"]![2], "wide pack route is a useful alternative")
            check(clean["edge"]![1]>clean["mid"]![1],"edges reachable")
            check(clean["tight"]![2]>n/4 && clean["tight"]![2]<clean["mid"]![2]-n/8,"difficult, feasible multi-rail")
        }
    }
    static func main() throws {
        setbuf(stdout,nil)
        chase()
        try returns()
        railWindows()
        corridors()
        sample(max(1,Int(CommandLine.arguments.dropFirst().first ?? "16") ?? 16))
    }
}
