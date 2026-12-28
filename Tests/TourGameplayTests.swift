import Foundation

/// End-to-end boundaries that neither a bracket simulation nor a pure frame
/// test alone can exercise. All journals live in the temporary test directory.
@main struct TourGameplayTests {
    static var checks=0
    static func expect(_ ok:Bool,_ text:String,_ line:Int = #line) {
        if !ok {fatalError("Line \(line) · \(text)")};checks+=1
    }
    static func reload(_ j:Journal)->Journal {
        j.save()
        expect(j.error==nil,j.error ?? "save")
        let next=Journal(directory:j.folder)
        expect(next.error==nil,"load from active journal")
        expect(next.state.validate(),"decoded season")
        return next
    }
    static func play(_ s:Season,_ m:Match,shot:Shot) {
        var p=Physics(balls:m.frame.balls,shot:shot);p.finish()
        s.settle(m,result:p,stroke:Stroke(shot:shot))
    }
    static func before(_ id:String,folder:URL)->Journal {
        let j=Journal(directory:folder.appendingPathComponent(UUID().uuidString))
        let s=j.state
        s.circuit=CareerCircuit(seed:0x167)
        for _ in 0..<CareerCircuit.calendar.count where s.circuit?.event.id != id {
            if s.circuit?.finished != true {expect(s.moveTour(skip:true),"pass")}
            expect(s.moveTour(),"next event")
        }
        expect(s.circuit?.event.id==id,"arrive at "+id)
        return j
    }
    static func gold(_ folder:URL) {
        var j=before("golden",folder:folder)
        let s=j.state,initial=s.circuit!
        let m=s.enterEvent()!
        expect(!initial.event.ranking && m.frame.special == .gold && m.frame.balls.count==23,"23 balls")
        // A completed 140 break through the pink. Last black and gold are
        // physical strokes using the same solver and aims as the practice.
        m.frame=Drill.golden.layout()
        m.stats[0].centuries=1;m.high[0]=140
        m.shotSerial=35
        let black=Coach.plan(in:m.frame,drill:.golden)!
        m.pending=Stroke(shot:black)
        j=reload(j)
        let rematch=j.state.campaign!
        expect(rematch.pending==nil && rematch.frame.target==8 && rematch.frame.run==147,"recovered black grants one extra attempt")
        expect(rematch.stats[0].maximums==1 && rematch.stats[0].centuries==1,"147 and one century")
        expect(!rematch.done && j.state.circuit?.wallet==initial.wallet,"no early settlement")
        guard let bonus=Coach.plan(in:rematch.frame,drill:.golden) else {
            preconditionFailure("black leaves no playable gold at \(rematch.frame.balls[0].p)")
        }
        rematch.draftTarget=22
        rematch.pending=Stroke(shot:bonus)
        j=reload(j)
        let finished=j.state.campaign!
        expect(finished.done && finished.high[0]==167 && finished.frame.scores[0]==167,"true +20")
        expect(finished.stats[0].golds==1 && finished.stats[0].maximums==1,"single conversion")
        expect(j.state.circuit?.player.golds==1 && j.state.circuit?.player.centuries==1,"posted once")
        expect(j.state.career.centuries==1,"lifetime count")
        let earned=j.state.circuit!
        j.state.recordMatch(finished)
        expect(j.state.circuit==earned,"no repeated settlement")
        while j.state.circuit?.finished==false {
            let next=j.state.enterEvent()!
            while !next.done {
                if next.frame.winner != nil {next.resetTable()}
                next.frame.concede(1);next.finishFrame();j.state.recordMatch(next)
            }
        }
        j=reload(j)
        let result=j.state.circuit!
        expect(result.wallet==initial.wallet+250_000+CircuitEvent.goldBonus,"prize and bonus paid")
        for by in [CircuitMetric.world,.money] {
            let a=initial.rankings(by:by),b=result.rankings(by:by)
            expect(a.map(\.id)==b.map(\.id) && a.map(\.money)==b.map(\.money) &&
                   a.map(\.world)==b.map(\.world),"entertainment has zero ranking impact")
        }
        expect(result.achievements()[0].unlocked && result.achievements()[2].unlocked &&
               result.achievements()[3].unlocked,"achievements")
        var cabinet=CueCollection()
        expect(cabinet.purchase(6,spend:{j.state.circuit!.withdraw($0)}),"physical cue purchase")
        j.state.cueCollection=cabinet
        let balance=result.wallet-CueDesign.find(6)!.price
        j=reload(j)
        expect(j.state.circuit?.wallet==balance && j.state.cueCollection?.equipped==6,"atomic ownership")
        expect(j.state.circuit?.player==result.player,"shop does not change rankings or gross")
        expect(j.state.moveTour() && j.state.campaign==nil && j.state.circuit?.wallet==balance,"advance")
        let next=j.state.enterEvent()!
        expect(next.frame.special==nil && next.frame.balls.count==22,"gold does not leak to UK")
        _=reload(j)
    }

    static func clocks(_ folder:URL) {
        let j=before("shootOut",folder:folder)
        let m=j.state.enterEvent()!
        expect(m.clock==ShootClock() && m.bestOf==1,"one-frame shootout")
        expect(m.spendTime(50)==nil && m.clock==ShootClock(),"opening starts on command")
        let first=Coach.aim(m)
        var sim=Physics(balls:m.frame.balls,shot:first);sim.finish()
        m.pending=Stroke(shot:first)
        let resumed=reload(j)
        let n=resumed.state.campaign!
        expect(n.clock?.started==true && n.clock?.seconds==600-sim.report.time,"recovered elapsed time")
        expect(n.clock?.shot==15,"first half")
        let side=n.frame.turn
        expect(n.spendTime(9.5)==nil,"thinking")
        let same=reload(resumed)
        let k=same.state.campaign!
        expect(k.clock?.shot==5.5,"remember time")
        let outcome=k.spendTime(5.6)
        expect(outcome?.penalty==5 && k.frame.turn==1-side && k.frame.handAnywhere,"timeout")
        expect(k.memo==nil && !k.offeredReplay && k.stats[side].fouls==1,"time foul is not a replayable stroke")
        expect(k.frame.place(V(0.53,0.35)),"placement outside D")
        _=k.clock?.roll(302)
        expect(k.clock?.allowance==10 && k.clock?.shot==10,"short clock")
        let rest=k.clock!.seconds-0.9
        _=k.clock?.roll(rest)
        k.frame.scores=[23,23]
        expect(k.spendTime(1) != nil && k.frame.blueDecider && k.frame.target==5 && k.frame.winner==nil,"blue-ball shootout")
        let blue=reload(same)
        let b=blue.state.campaign!
        expect(b.spendTime(100)==nil && b.frame.blueDecider,"no clock in decider")
        for i in 0..<2 {
            let shot:Shot
            if i==0 {
                let plan=Opponent.decision(frame:b.frame,skill:0.93,style:.safety,seed:12).insight!.intended
                if let p=plan.cuePlacement {expect(b.frame.place(p),"blue in D")}
                shot=plan.shot
            } else {
                shot=Shot(yaw:0,power:0.01)
            }
            play(blue.state,b,shot:shot)
            expect(b.frame.winner == (i==0 ? nil:0),"equal attempts")
        }
        expect(b.frame.scores==[23,23] && b.frames==[1,0] && b.frame.bluePots==[1,0],"blue breaks the tie without changing score")
        _=reload(blue)

        let buzzer=before("shootOut",folder:folder)
        let last=buzzer.state.enterEvent()!
        last.frame.balls=Drill.straight.layout().balls
        last.frame.inHand=false
        _=last.clock?.roll(599.95)
        last.pending=Stroke(shot:Coach.plan(in:last.frame,drill:.straight)!)
        let after=reload(buzzer)
        let ended=after.state.campaign!
        expect(ended.frame.winner==0 && ended.frame.scores==[1,0] && ended.done,"last ball counts after the buzzer")
        expect(ended.clock?.seconds==0,"time exhausted")
    }

    static func isolation(_ folder:URL) throws {
        let j=Journal(directory:folder.appendingPathComponent("legacy"))
        let s=j.state
        s.career.qualified=3
        _=s.drawWorld(seed:0x551)
        let final=s.stage(.world)
        final.draft=Shot(yaw:0.004,power:0.54)
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        let old=try encoder.encode(final)
        let untouched=try encoder.encode(s)
        expect(!String(decoding:untouched,as:UTF8.self).contains("\"circuit\""),"no key in legacy save")
        let updated=reload(j)
        let a=updated.state.enterEvent()!
        expect(updated.state.campaign===a && updated.state.last == .circuit,"independent season")
        play(updated.state,a,shot:Coach.aim(a))
        let next=reload(updated)
        let refreshed=try encoder.encode(next.state.journey!)
        expect(old==refreshed,"legacy world score and shot untouched")
        expect(next.state.resumable?.mode == .circuit,"tour is resumable")
        let cash=next.state.circuit?.wallet
        let practice=next.state.stage(.practice,drill:.golden)
        for _ in 0..<2 {play(next.state,practice,shot:Coach.plan(in:practice.frame,drill:.golden)!)}
        expect(practice.lastGrade?.passed==true && next.state.circuit?.wallet==cash,"no money from rehearsal")
        expect(next.state.circuit?.player.golds==0 && next.state.career.high==0,"no achievements from rehearsal")
        _=reload(next)
    }

    static func main() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("baize-tour-"+UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        gold(root);clocks(root);try isolation(root)
        print("✓ Tour gameplay · \(checks) checks · physical 147→167, pending strokes, blue shootout, clocks, independent saves and purchases")
    }
}
