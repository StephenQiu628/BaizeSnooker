import AppKit

/// Drive AppKit controls on a separate journal. The preset endgames shorten
/// the fixtures, but the black, the gold and the last-second shot still pass
/// through Play, Physics and the actual referee unmodified.
enum TourControls {
    static func run(root:URL) throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("baize-tour-ui-"+UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:folder)}
        var g=Play(journal:Journal(directory:folder),root:root)
        g.settings.soundLevel=0
        var view=Overlay(game:g)
        var checks=0
        func check(_ value:Bool,_ note:String,_ line:Int = #line) {
            if !value {fatalError("Tour controls \(line) · "+note)}
            checks+=1
        }
        func paint(_ width:Int=1280,_ height:Int=800)throws {
            try autoreleasepool {
                view.frame=rect(0,0,Double(width),Double(height))
                _=try TrainingBoard.render(nil,view,width,height)
                check(g.journal.error==nil,g.journal.error ?? "")
                let zones=view.zones.filter(\.focusable)
                for (i,z) in zones.enumerated() {
                    check(view.area.contains(z.box),"offscreen \(g.page) \(z.action)")
                    for other in zones.dropFirst(i+1) {
                        let overlap=z.box.intersection(other.box)
                        check(overlap.isEmpty || overlap.width<2 || overlap.height<2,"overlap \(z.action) \(other.action)")
                    }
                }
            }
        }
        func press(_ id:String)throws {
            try paint()
            guard let z=view.zones.first(where:{$0.action==id}) else {
                fatalError("No \(id) on \(g.page) · \(view.zones.map(\.action))")
            }
            view.pointerBegan(mid(z.box));view.pointerEnded(mid(z.box))
        }
        func key(_ k:UInt16) {view.press(k);view.releaseKey(k)}
        func reload() {
            g.remember()
            check(g.journal.error==nil,"write")
            g=Play(journal:Journal(directory:folder),root:root)
            view=Overlay(game:g)
            check(g.journal.error==nil && g.season.validate(),"read")
        }
        // Opening a tour must not alter an existing championship.
        g.season.circuit=CareerCircuit(seed:0x8917)
        g.season.career.qualified=3
        _=g.season.drawWorld(seed:233)
        let original=g.season.stage(.world)
        try press("tour")
        let first=g.season.circuit!.playerMatch!
        try press("tour.length.1")
        check(g.season.circuit?.full==true && g.season.circuit?.playerMatch?.opponent.id==first.opponent.id,"same draw")
        try press("tour.length.0")
        try press("tour.draw")
        for i in 0...4 {
            try press("tour.round.\(i)")
            try paint(1000,625)
        }
        try press("tour.round.0")
        try press("tour.profile.0")
        try paint(1550,735)
        key(53)
        try press("tour.tab.2")
        for m in CircuitMetric.allCases {
            try press("tour.metric."+m.rawValue)
            check(g.tour.metric==m,"change sort order")
        }
        try press("tour.page.me.4")
        try paint(1000,625)
        try press("tour.profile.0")
        try press("tour.back")
        try press("tour.tab.3")
        try paint()
        try press("tour.room")
        key(124)
        try paint()
        for item in CueDesign.all {
            guard let image=g.cueAlbum[item.id] else {fatalError("missing cue art")}
            check(image.size==NSSize(width:1536,height:122),"native resolution")
            try press("cueRoom.pick.\(item.id)")
            try press("cueRoom.detail")
            try paint(1000,625)
            check(g.cueDetail,"inspect")
            let strip=view.cueStrip
            view.pointerBegan(mid(strip));view.pointerMoved(V(strip.minX,strip.midY));view.pointerEnded(mid(strip))
            check(g.cueFocus<0.001 && g.wallet==0 && g.collection.equipped==0,"inspect only")
            key(49)
        }
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.sortedKeys]
        let saved=try encoder.encode(g.season)
        try press("fit.enter")
        check(g.onTrial != nil && g.active==nil && g.lens(1.6).cueStyle==6,"free grip inspection")
        try paint(1000,625)
        key(124)
        check(g.roomSelection==0 && g.lens(1.6).cueStyle==0,"change cue without purchase")
        key(123);key(8)
        check(g.fitting?.camera==1 && g.lens(1.6).cueStyle==6,"tip view")
        for preset in 0...2 {
            try press("fit.shot.\(preset)")
            try press("fit.shoot")
            guard let trial=g.onTrial else {fatalError("no fitting")}
            check(trial.time != nil && g.visibleCue?.impactTime==nil,"windup")
            var played=false
            for _ in 0...180 {
                g.tick(1.0/60)
                if let t=g.visibleCue?.impactTime,t>0,t<0.245,let cue=g.visibleCue {
                    played=true
                    let flex=CueFlex(cue,basis:cue.basis(trial.layout.balls))
                    check((flex != nil)==(preset != 0),"stroke-dependent flex")
                    check(g.currentBalls[0].p != trial.layout.balls[0].p,"ball has left cue")
                }
            }
            check(played && g.onTrial?.time==nil && trial.physics==nil,"automatic reset")
        }
        try press("fit.speed");key(8)
        check(g.lens(1.6).addressElevation != nil && g.fitting?.slow==false,"player angle at real speed")
        key(49)
        for _ in 0..<37 {g.tick(1.0/60)}
        check(g.visibleCue?.impactTime != nil,"full speed contact")
        key(53)
        let after=try encoder.encode(g.season)
        check(g.fitting==nil && g.page == .cueRoom && g.active==nil && saved==after,"preview never changes the save")
        try press("cueRoom.pick.1")
        check(g.roomSelection==1 && !view.zones.contains(where:{$0.action=="cueRoom.buy"}),"insufficient funds")
        key(53);try press("tour.tab.0")
        try press("tour.event.3")
        try paint(1000,625)
        check(!view.zones.contains(where:{$0.action=="tour.play"}),"future event is read only")
        key(36)
        try press("tour.skip")
        key(53)
        check(!g.tour.confirming && g.season.circuit?.finished==false,"cancel withdrawal")
        try press("tour.play")
        check(g.active?.mode == .circuit && g.active?.rival.proID==first.opponent.id,"tour opponent")
        try press("tour.view")
        try press("tour.tab.0")
        try paint(1000,625)
        check(!view.zones.contains(where:{$0.action=="tour.skip" || $0.action=="tour.room"}),"viewing draw isolates table")
        key(53)
        check(g.page == .table && g.active?.seed==first.matchKey && g.season.journey===original,"back to original table")
        key(53);try paint()
        check(!view.zones.contains(where:{$0.action=="surrender"}),"no reward for a walkover")
        g.concede()
        check(g.page == .paused && g.wallet==0,"cannot concede before the first stroke")
        key(53)
        // Force only the score and last ball position. Code picks the
        // legal drawing seed from the ordinary referee and plays for real.
        let m=g.active!
        var choice:Frame?,pot:Shot?
        for seed in 0...25 {
            var f=Frame(seed:UInt64(seed))
            for i in 1...20 {f.balls[i].on=false}
            f.inHand=false;f.target=7;f.scores=[52,59]
            f.balls[0].p=V(0.03,0);f.balls[21].p=V(0.42,0)
            let aim=Opponent.pots(balls:f.balls,target:7).first!.shot
            var sim=Physics(balls:f.balls,shot:aim);sim.finish()
            var candidate=f
            _=candidate.apply(sim.report,balls:sim.balls)
            if candidate.blackChoice==0 {choice=f;pot=aim;break}
        }
        m.frame=choice!
        g.turn();g.shot=pot!;g.updateAim()
        key(49);key(49)
        check(g.page == .decision && m.frame.tieBreak && m.frame.scores==[59,59],"regular re-spotted black")
        reload();try press("resume")
        check(g.page == .decision && g.frame?.blackChoice==0,"draw survives reload")
        try press("black.0")
        check(g.ready && g.frame?.inHand==true && g.frame?.target==7 && g.frame?.balls[21].on==true,"first choice")
        try press("place");try paint(1000,625);try press("place")
        g.shot.power=0.01;g.shoot();g.skip()
        check(g.page == .frameEnd && g.frame?.scores==[59,66] && g.active?.frames==[0,1],"decisive seven-point foul")
        try paint()
        try press("tour.view")
        try paint()
        key(53);try press("nextRound")
        let gross=g.season.circuit!.player.money
        check(g.page == .circuit && g.wallet==5_000 && gross==5_000,"first-round loss")
        try press("tour.room");try press("cueRoom.pick.1");try press("cueRoom.buy")
        try paint(1000,625)
        key(53)
        check(g.wallet==5_000 && g.roomConfirm==nil,"cancel purchase")
        try press("cueRoom.buy");try press("cueRoom.confirm")
        check(g.wallet==3_000 && g.collection.equipped==1,"equip")
        reload();try press("tour")
        check(g.wallet==3_000 && g.collection.equipped==1 && g.season.circuit?.player.money==gross,"purchase after reload")
        func goTo(_ id:String)throws {
            for _ in 0..<12 where g.season.circuit?.event.id != id {
                if g.season.circuit?.finished==false {try press("tour.skip");try press("tour.pass")}
                try press("tour.next")
            }
            check(g.season.circuit?.event.id==id,"reach "+id)
        }
        try goTo("golden");try press("tour.play")
        check(g.frame?.goldOn==true && g.lens(1.6).cueStyle==1,"gold and saved cue")
        key(8);try paint(1000,625);key(8);key(8)
        let gold=g.active!
        gold.frame=Drill.golden.layout()
        gold.high[0]=140;gold.stats[0].centuries=1;gold.shotSerial=35
        g.turn()
        g.shot=Coach.plan(in:gold.frame,drill:.golden)!
        g.shoot();g.skip()
        check(g.frame?.target==8 && g.aiming==22 && g.aimOrder.map(\.id)==[22],"only legal gold target")
        try paint()
        g.shot=Coach.plan(in:gold.frame,drill:.golden)!
        g.shoot();g.skip()
        check(g.page == .frameEnd && gold.high[0]==167,"gold conversion")
        check(gold.unlocked?.contains("金球 167")==true && gold.unlocked?.contains("单季破百")==true,"announced once")
        try press("nextRound")
        try press("tour.tab.3");try paint(1000,625)
        try press("tour.tab.0")
        try goTo("shootOut")
        check(g.season.circuit?.player.money==gross,"no ranking money for entertainment")
        try press("tour.play")
        let timer=g.active!
        check(timer.timed && g.page == .lag,"start shootout")
        for _ in 0..<5 where timer.contest?.winner==nil {try press("lag.auto")}
        try press(timer.contest?.winner==0 ? "lag.0":"lag.start")
        check(g.page == .table && g.ready && timer.clock?.started==false,"no time charged for lag")
        _=timer.clock?.roll(30)
        g.tick(3.25)
        key(53);g.tick(40)
        check(timer.clock?.shot==11.75,"clock paused")
        key(53)
        try press("tour.view");g.tick(30);key(53)
        check(timer.clock?.shot==11.75,"draw never charges the clock")
        reload();try press("resume")
        check(g.active?.clock?.shot==11.75,"resume countdown")
        var speech:[String]=[]
        g.settings.soundLevel=0.5;g.referee.review={speech.append($0)}
        g.tick(0.02,elapsed:12)
        check(g.motion == .opponent && g.frame?.handAnywhere==true && g.frame?.scores==[0,5],"time foul gives opponent hand")
        check(speech.first=="Time foul" && speech.last?.hasSuffix("five")==true,"referee announces time foul")
        g.settings.soundLevel=0
        let resumed=g.active!
        resumed.frame=Frame(special:.shootout)
        resumed.clock=ShootClock()
        resumed.contest=nil;resumed.lagWinner=0
        _=resumed.clock?.roll(599.9)
        g.turn();g.tick(0.2)
        check(g.page == .decision && g.frame?.blueDecider==true,"winner selects who shoots first")
        try press("blue.0")
        check(g.frame?.blueDecider==true && g.ready && !resumed.timed,"blue after time expires")
        try paint()
        try press("place");try paint(1000,625);try press("place")
        let plan=Opponent.decision(frame:resumed.frame,skill:1,style:.balanced,seed:147).insight!.intended
        if let p=plan.cuePlacement {_=resumed.frame.place(p)}
        g.shot=plan.shot;g.shoot();g.skip()
        check(g.frame?.bluePots==[1,0] && g.frame?.winner==nil,"other side must still take its shot")
        let cutoff=Date().addingTimeInterval(12)
        while g.plan==nil && Date()<cutoff {RunLoop.main.run(until:Date().addingTimeInterval(0.002))}
        check(g.plan != nil,"other blue ready")
        g.skip();try paint()
        check(g.frame?.blueAttempts==[1,1] && g.season.validate(),"equal tries serialized")
        g.exit()
        // Finish the isolated test season, browse historical results and
        // make sure the previous world and purchased cue both remain intact.
        try press("tour")
        try goTo("world")
        try press("tour.skip");try press("tour.pass")
        let prior=g.season.circuit!
        try press("tour.next")
        check(g.season.circuit?.year==2027 && g.wallet==prior.wallet,"cross season")
        try press("tour.year.2026");try paint(1100,720)
        try press("tour.tab.2")
        let place=prior.rankings().firstIndex(where:{$0.id==0})!
        try press("tour.page.me.\(place/TourBrowser.pageSize)");try press("tour.profile.0")
        try press("tour.review.3");try paint(1280,720)
        check(g.tour.year==2026 && g.tour.event==3 && g.tour.tab == .draw,"archived tournament")
        try press("tour.here")
        check(g.tour.year==2027 && g.tour.event==0,"back to new season")
        reload()
        check(g.season.journey?.seed==original.seed && g.collection.equipped==1,"legacy world and cabinet still present")
        print("✓ Tour UI · \(checks) checks · normal 59–59 re-black, gold, blue, awards, cue, clock, opponent and archived standings")
    }
}
