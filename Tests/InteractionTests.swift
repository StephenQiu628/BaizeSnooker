import AppKit

/// Replay of a complete manual test session on the 1280×800 overhead table.
/// Screen points, cue control and button presses only. No shot-plan calls for the
/// player's turn, no injected outcomes. The seed reproduces the opponent's play.
@main struct InputMatch {
    static func main() throws {
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let root=URL(fileURLWithPath:"Resources")
        try AudioMixTests.run(root:root)
        try TourControls.run(root:root)
        try LagControls.run(root:root)
        let folder=URL(fileURLWithPath:NSTemporaryDirectory(),isDirectory:true)
            .appendingPathComponent("baize-controls-"+UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:folder)}
        var g=Play(journal:Journal(directory:folder),root:root)
        g.settings.soundLevel=0
        var o=Overlay(game:g)
        var checks=0
        func check(_ expression:Bool,_ message:String,_ line:Int = #line) {
            if !expression {fatalError("Line \(line): "+message)}
            checks+=1
        }
        func paint(_ w:Int=1280,_ h:Int=800) throws {
            try autoreleasepool {
                o.frame=rect(0,0,Double(w),Double(h))
                _=try TrainingBoard.render(nil,o,w,h)
                check(g.journal.error==nil,g.journal.error ?? "")
                for a in o.zones where a.focusable {
                    check(a.box.minX>=0 && a.box.maxX<=o.w && a.box.minY>=0 && a.box.maxY<=o.h,"out of bounds \(a.action)")
                    for b in o.zones where a.action != b.action && b.focusable {
                        let overlap=a.box.intersection(b.box)
                        check(overlap.isEmpty || overlap.width<2 || overlap.height<2,"\(g.page) \(a.action) overlaps \(b.action)")
                    }
                }
            }
        }
        func key(_ k:UInt16,_ fine:Bool=false) {
            o.press(k,fine:fine);o.releaseKey(k)
        }
        func tap(_ x:Double,_ y:Double) {
            let p=V(x,y)
            o.pointerBegan(p);o.pointerEnded(p)
        }
        func button(_ id:String) throws {
            try paint()
            guard let z=o.zones.first(where:{$0.action==id}) else {fatalError("No button \(id) on \(g.page)")}
            tap(z.box.midX,z.box.midY)
        }
        func untilReady() {
            var ticks=0
            while g.page == .table && g.motion != .ready && ticks<14_400 {
                if g.motion == .opponent && g.plan==nil {
                    let cutoff=Date().addingTimeInterval(20)
                    while g.plan==nil && Date()<cutoff {RunLoop.main.run(until:Date().addingTimeInterval(0.002))}
                    check(g.plan != nil,"opponent timed out")
                }
                g.tick(1/60);ticks+=1
            }
            check(ticks<14_400,"table failed to settle")
            check(g.season.validate(),"invalid shelf")
        }
        func reload() {
            g.remember()
            g=Play(journal:Journal(directory:folder),root:root)
            o=Overlay(game:g)
            key(36)
        }

        // The rear rail or an obstructing ball must raise the cue, never the camera.
        var railTable=[Ball(0,V(0,-Table.l+Table.r+0.008))]
        let pose=CuePose(shot:Shot(),withdrawal:0.021)
        for offset in [0.0,0.008,0.030,0.075,0.13,0.36] {
            railTable[0].p.y = -Table.l+Table.r+offset
            let lens=pose.address(railTable,elevation:0.209,zoom:1,aspect:1.60)
            let low=pose.address(railTable,elevation:0.185,zoom:1,aspect:1.60)
            let shaft=pose.basis(railTable,lens:lens)
            let sample=shaft[0]+shaft[1]*0.28
            let shaftPixel=lens.project(P3(Double(sample.x),Double(sample.y),Double(sample.z)))!
            let white=lens.project(xyz(railTable[0].p,Table.r))!
            check(low.eye.z<lens.eye.z && abs(white.x-0.5)<1e-9,"can lower the camera behind a rail")
            check(shaftPixel.y>white.y || shaft[1].w==0,"raised shaft fades out of the sightline")
            check((lens.unproject(white)!-railTable[0].p).len<1e-9,"picking follows the eye")
        }
        let open=pose.address([Ball(0,.zero)],elevation:0.209,zoom:1,aspect:1.6)
        let rearObstruction=[Ball(0,.zero),Ball(1,V(0,-Table.d-0.006))]
        let behind=pose.address(rearObstruction,elevation:0.209,zoom:1,aspect:1.6)
        let elevatedShaft=pose.basis(rearObstruction,lens:behind)
        check(open.eye==Lens.address(.zero,yaw:0,elevation:0.209,zoom:1,aspect:1.6).eye &&
              behind.eye==open.eye && elevatedShaft[1].z>0.4 && elevatedShaft[1].w==0,"bridge over the ball without moving the eye")
        let oldSettings=Data(#"{"guides":2,"lastGuide":2,"minimap":true,"automaticCut":true,"soundLevel":0.55,"speedAI":1.75,"sensitivity":1,"markedWhite":true,"elevation":0.293}"#.utf8)
        let legacy=try JSONDecoder().decode(Options.self,from:oldSettings)
        check(legacy.raisesOnDownDrag && g.settings.raisesOnDownDrag,"legacy and new default pitch")
        try button("settings");try paint(1000,625)
        check(legacy.escapeMode == .firstCushion && g.settings.escapeMode == .firstCushion,"existing and new escape guides")
        try button("escapeGuide.0")
        check(Journal(directory:folder).state.options.escapeMode == .hidden,"hide special guide")
        try button("escapeGuide.1")
        try button("vertical.1")
        check(Journal(directory:folder).state.options.dragDownRaises==false,"old pitch saved")
        try button("vertical.0")
        check(Journal(directory:folder).state.options.dragDownRaises==true,"new pitch saved")
        try button("crowd");check(!g.settings.crowdEnabled,"crowd muted")
        try button("crowd");check(g.settings.crowdEnabled,"crowd restored")
        check(legacy.refereeMode == .all && g.settings.refereeMode == .all,"default referee")
        try button("referee.0")
        check(Journal(directory:folder).state.options.refereeMode == .off,"mute referee")
        try button("referee.1");check(g.settings.refereeMode == .matches,"match referee")
        try button("referee.2");check(g.settings.refereeMode == .all,"practice referee")
        try button("guide.1");key(53)
        check(g.settings.guides == .basic,"basic guide")
        try button("settings");try button("guide.2");key(53)
        try button("help");try paint(1000,625);key(53)
        try button("road");try button("format.1")
        check(g.season.career.full,"full championship")
        try button("format.0");key(53)
        try button("ranking");try button("standings");try paint();key(53);key(53)
        try button("practice");try button("train")
        key(5);check(g.trial==nil && g.ready,"toggle off")
        try paint()
        func dragCue(_ delta:V,_ fine:Bool=false,steps:Int=1) {
            let p=V(480,320)
            o.pointerBegan(p,fine:fine)
            for step in 1...steps {o.pointerMoved(p+delta*(Double(step)/Double(steps)),fine:fine)}
            o.pointerEnded(p+delta,fine:fine)
        }
        let height=g.elevation,yaw=g.shot.yaw
        dragCue(V(0,40),steps:40)
        let raised=g.elevation
        check(raised>height && g.shot.yaw==yaw,"slow downward drag raises only cue view")
        dragCue(V(0,-40))
        check(abs(g.elevation-height)<1e-10,"pitch independent of event count")
        dragCue(V(0,40),true)
        check(g.elevation>height && g.elevation<raised,"Shift fine pitch")
        dragCue(V(0,-40),true)
        dragCue(V(10,2),true)
        check(abs(g.elevation-height)<1e-10 && abs(g.shot.yaw-yaw-0.00115)<1e-10,"ignore vertical jitter while aiming")
        dragCue(V(-10,-2),true)
        g.settings.dragDownRaises=false
        dragCue(V(0,30))
        check(g.elevation<height,"reversed pitch")
        dragCue(V(0,-30))
        g.settings.dragDownRaises=true
        check(abs(g.elevation-height)<1e-10 && abs(g.shot.yaw-yaw)<1e-10,"restored aim")
        key(5);check(g.trial?.pot==5,"straight guide")
        key(49);untilReady()
        check(g.active?.lastGrade?.passed==true,"straight")
        try button("replay");untilReady()
        check(g.active?.drillShots==1 && g.page == .drillEnd,"no replay scoring")
        key(15)
        let pullHeight=g.elevation
        o.beginPull(V(530,416));o.movePull(V(530,484))
        check(abs(g.shot.power-68.0/190.0)<1e-10 && g.elevation==pullHeight,"downward right drag controls power only")
        o.endPull()
        untilReady();check(g.active?.lastGrade?.passed==true,"manual pull")
        key(36);key(8);try paint()
        tap(640,457)
        check(g.trial?.pot==3,"cut prediction")
        key(49);untilReady()
        check(g.active?.lastGrade?.passed==true,"cut")
        key(53);try button("pick.draw");try button("train");try paint()
        tap(89,737);tap(559,735);key(49);untilReady()
        check(g.active?.lastGrade?.passed==true,"draw")
        key(53);try button("pick.kick");try button("train")
        check(g.ready && g.frame?.fullyBlocked==true && g.trial?.first==19,"no solved escape on entry")
        key(8);try paint()
        tap(696,627);key(49);untilReady()
        check(g.active?.lastGrade?.passed==true && g.active?.memo?.report.railsBeforeContact==1,"manual first cushion")
        key(15);key(4);check(g.trial?.first==1 && g.trial?.incoming.count==3,"one-rail reference")
        key(49);untilReady()
        check(g.active?.lastGrade?.passed==true && g.active?.memo?.report.railsBeforeContact==1,"one cushion drill")
        try button("nextDrill")
        check(g.ready && g.active?.drill == .multiRail && g.frame?.fullyBlocked==true,"tight hook drill")
        key(4);check(g.trial?.first==1 && (g.trial?.incoming.count ?? 0)>=4,"multi-rail reference")
        key(49);untilReady()
        check(g.active?.lastGrade?.passed==true && (g.active?.memo?.report.railsBeforeContact ?? 0)>=2,"multiple cushions")
        key(15);check(g.ready && g.trial?.first==1,"retry a multi-rail escape")
        key(8);key(5);try paint()
        tap(175,517);tap(589,736);key(49);untilReady()
        check(g.active?.lastGrade?.passed==true && g.active?.memo?.report.railsBeforeContact==2 &&
              g.active?.memo?.report.rails.count==3,"blind two-cushion replay excludes later object rebound")
        key(15);key(5);key(49);untilReady()
        key(53);key(53)
        try button("road");try button("journey");key(8);try paint()
        let clearance:[(Double,Double,Double,Double,Int)] = [
            (374,458,544,738,1),(374,321,551,740,0),(372,379,563,742,4),
            (640,376,521,709,9),(866,400,508,693,5),(1021,377,0,709,3)]
        for (index,t) in clearance.enumerated() {
            tap(t.0,t.1);tap(89,t.3)
            if t.2>0 {tap(t.2,736)}
            if index==5 {
                o.pointerBegan(V(882,302),fine:true)
                o.pointerMoved(V(830,302),fine:true)
                o.pointerEnded(V(830,302),fine:true)
            }
            for _ in 0..<t.4 {key(123)}
            check(g.trial?.pot != nil,"six-colour prediction \(index)")
            key(49);untilReady()
            check(g.frame?.scores[0] == [2,5,9,14,20,27][index],"clearance \(index)")
            if index==3 {
                key(53);try button("home");reload()
                check(g.frame?.run==14 && g.camera == .overhead,"resume break and camera")
            }
            try paint()
        }
        check(g.season.career.qualified==1 && g.page == .frameEnd,"qualification")

        try button("home");try button("ranking")
        let m=Match(.ranking,g.season.career.opponent,0,seed:10889513861853195515)
        var referee=[String]()
        g.settings.soundLevel=0.55
        g.audio.reviewTime=0
        g.referee.review={referee.append($0)}
        g.season.ranking=m
        try button("compete");key(8);try paint(1000,625);try paint()
        key(11);try paint();tap(330,432);key(11)
        // Preserve the recorded speed of shot four explicitly. In 1.2.2
        // it was inherited from the distance to a blocked red (number 4).
        let play:[(Double,Double,Double,Int)] = [
            (930,432,642,0),(1084,531,487,0),(1021,403,534,7),(830,258,494.1474556255935,0),
            (941,456,565,0),(1029.5,340.5,489,0),(717.9,313.5,512,0),(1096.2,500.7,534,7),
            (1066,193,493,0),(1016.05,588.36,562,7),(907,170,553,0),(1013.35,191.3,512,0),
            (1021,376.72,505,7),(889,453.6,506,0),(336.9,594.6,544,6),(874.4,395.58,578,0),
            (1103.1,350.15,484,0),(1100.4,540.7,486,7),(1012.48,370.65,506,0),(524.2,190,518,0),
            (1081,312,465,0),(1069,155,495,0),(875.1,185.8,572,0),(601,175,497,0),
            (1085.3,587,518,0),(885.57,399.6,527,6),(361,600.7,734,0),(372.1,400.1,511,4),
            (241.9,222.8,550,0),(1021.85,402.78,561,0)]
        for (i,command) in play.enumerated() {
            try paint()
            check(g.ready && g.camera == .overhead,"not player's turn \(i+1)")
            if i==3 {
                check(g.aiming==7 && g.suggestedPocket==2,"prefer red 7 for the left middle over red 4")
                let order=g.aimOrder
                key(48);check(g.aiming == order[1].id,"next recommendation")
                key(48,true);check(g.aiming==7,"back to first recommendation")
                key(48,true);check(g.aiming == order.last?.id,"previous wraps around")
                key(48);check(g.aiming==7,"forward wraps around")
            }
            if command.3>0 {o.press(65535,number:command.3)}
            tap(command.0,command.1)
            if command.2>0 {tap(command.2,736)}
            switch i+1 {
            case 1:tap(110,709)
            case 3:for _ in 0..<4 {key(124)}
            case 18:tap(89,728)
            case 25:tap(89,733)
            case 27:key(123,true)
            default:break
            }
            key(49);untilReady()
            if i==0 {
                check(m.offeredReplay && m.memo?.ruling.miss==true,"requested replay")
                try button("replace");untilReady()
                check(m.frame.scores==[4,0],"preserve penalty")
                key(53);try button("report");try paint()
                check(g.page == .report && m.report?.hidden.attempts==2,"live report")
                key(53);key(53)
            }
            if i==2 {
                check(m.frame.scores==[12,0],"opening red and black")
                check(referee.suffix(2)==["one","eight"],"break includes the black but excludes penalty points")
                check(referee.prefix(2)==["Foul and a miss","Player one, four"],"opponent penalty")
            }
        }
        check(g.page == .frameEnd && m.frame.scores==[46,45],"complete frame \(m.frame.scores)")
        check(m.shotSerial==61 && m.high==[13,14],"real match record")
        check(g.season.career.rating==945 && g.season.career.rank==30,"ranking")
        let a=m.report!
        check(a.valid && a.attack.attempts+a.hidden.attempts+a.escape.attempts==31,"all 31 CPU shots classified")
        check(a.hidden.attempts==8 && a.middle.attempts==6,"tactic totals")
        check(a.cover.made==2 && a.cover.attempts==2 && a.hidden.made==2 && a.attack.made==13,"actual choice denominators")
        check(referee.last=="Frame and match, Player one","frame and match result")
        let tally=referee.count
        try button("report");try paint();key(53);key(9);untilReady()
        check(referee.count==tally && referee.contains("fourteen"),"CPU break, replay silent")
        g.settings.soundLevel=0
        print("Referee",referee)
        check(g.season.career.rankedWins==1 && m.shotSerial==61,"replay does not settle")
        try button("home");try button("history");try button("report.0");try paint()
        check(g.reportRecord?.report?.hidden.attempts==8,"saved report")
        key(53);key(53)
        try button("practice");try button("pick.solo");try button("train")
        key(11);try paint()
        let b=g.frame!.balls[19].p
        let src=g.lens(1.6).project(xyz(b,Table.r))!*V(1280,800)
        o.pointerBegan(src);o.pointerMoved(V(700,297));o.pointerEnded(V(700,297));key(11)
        check((g.frame!.balls[19].p-b).len>0.1,"free practice ball placement")
        key(8);key(8);key(8)
        check(g.camera == .cue && g.displayCamera == .cue,"camera cycle")
        key(53);try button("home")
        let log=Journal(directory:folder)
        check(log.state.career.rating==945 && log.state.ranking?.shotSerial==61,"persisted result")
        // Test the new modes from the visible controls. The ranking, drill and
        // qualification results above must survive both campaign and exhibition.
        try button("players");try paint(1000,625)
        check(g.page == .players && g.selectedPro==16,"select Ding by default")
        let missing=Pro.all.filter{g.portraits.image($0.id)==nil}.map(\.id)
        check(missing==[22,23,30],"only unverified photos use monograms")
        check(g.portraits.records.values.allSatisfy{p in
            !p.author.isEmpty && !p.license.isEmpty && p.side>0 &&
            p.x>=p.side/2 && p.x+p.side/2<=500 && p.y>=p.side/2 &&
            g.portraits.image(p.id).map{$0.size.height*500/$0.size.width>=p.y+p.side/2}==true
        },"portrait crop and credits")
        try button("pickPro.12");key(124)
        check(g.selectedPro==20,"keyboard next column")
        try button("pickPro.22");try paint(1000,625)
        try button("proGroup.0");try button("pickPro.12")
        try button("tactics");try paint(1000,625)
        check(g.tactics && g.active==nil && g.studyCount==5 && g.study?.played==nil,"open five decision boards")
        try button("compare.2")
        let long=g.study!.planned
        try button("compare.7")
        check(g.study?.planned.before==long.before && g.study?.planned.plan.tactic == .safety &&
              long.plan.pocket != nil && g.study?.planned.after.isSnookered()==true,
              "same red, attack versus deliberate cover")
        key(124);try button("compare.5")
        check(g.studyIndex==1 && g.study?.planned.plan.tactic == .bank,"a real double")
        try button("compare.12")
        check(g.study?.planned.plan.tactic == .middle,"middle pocket from the same break-off")
        try button("studyBack")
        check(g.page == .players && g.selectedPro==12 && !g.tactics && g.compareID==nil,"leave without changing opponent")
        try button("example")
        let exampleTimeout=Date().addingTimeInterval(12)
        while g.preparingExample && Date()<exampleTimeout {RunLoop.main.run(until:Date().addingTimeInterval(0.004))}
        check(g.page == .study && MaximumLesson.isMaximum(g.example ?? []) && g.studyCount==36,
              "standalone maximum reconstructed without a saved match")
        try paint(1000,625);try button("studyView.3")
        let recorded=g.study!.played!.plan.shot
        o.press(65535,number:5)
        check(g.studyView == .ordinary && g.diagram?.plan.ball==g.study?.note.intended.ball &&
              g.diagram?.plan.pocket==g.study?.note.intended.pocket &&
              g.diagram?.plan.shot.yaw==g.study?.note.intended.shot.yaw,"same-line ordinary pace comparison")
        try paint(1000,625);try button("studyView.3")
        try button("studyPace.-1")
        check(g.paceDelta == -1 && abs(g.diagram!.plan.shot.speed-0.95*recorded.speed)<0.0001 &&
              g.study?.played?.plan.shot==recorded,"reduced pace isolated from recording")
        try button("studyRoll")
        for _ in 0..<750 {g.tick(1/60)}
        check(g.showRest && g.reviewAnimation==nil && g.studyIndex==0,"playback reaches rest")
        try button("studyRest");try button("studyPace.1");key(9)
        check(g.reviewAnimation != nil && g.diagram!.plan.shot.speed>recorded.speed,"faster stroke playback")
        try button("studyJump.30")
        check(g.studyIndex==30 && g.study?.planned.before.run==120 && g.paceDelta==0 &&
              g.reviewAnimation==nil && !g.showRest,"jump to clearance resets experiments")
        for _ in 0..<5 {key(124)}
        try button("studyView.3")
        check(g.studyIndex==35 && g.diagram?.after.scores==[0,147] && g.diagram?.after.winner==1,
              "last black scored, match and lesson stay separate")
        key(53)
        check(g.page == .players && g.active==nil && g.example==nil && g.season.exhibition==nil,
              "leave example without a saved exhibition")
        try button("challenge");try paint()
        check(g.active?.mode == .exhibition && g.active?.rival.proID==12,"Rocket exhibition")
        key(53);try button("home");try button("players")
        try button("pickPro.8");try button("challenge")
        check(g.page == .newChallenge,"suspended exhibition guarded")
        key(53);check(g.season.exhibition?.rival.proID==12,"cancel keeps suspended game")
        try button("challenge");try button("switchPro")
        check(g.active?.rival.proID==8,"switch to Murphy")
        key(53);try button("surrender");try button("concede")
        check(g.page == .frameEnd && g.season.career.rating==945 && g.season.career.qualified==1,"exhibition isolated")
        try button("nextRound");check(g.active?.rival.proID==8 && g.ready,"new exhibition with same player")
        key(53);try button("surrender");try button("concede");try button("otherPro")
        check(g.page == .players && g.selectedPro==8 && g.active==nil,"back to selected pro")
        key(53);try button("road");try button("edition");try button("nextFormat.1");try paint(1000,625)
        key(53);check(g.season.draw==nil && !g.season.career.full,"cancel does not affect chosen format")
        try button("edition");try button("redraw");try paint(1000,625)
        check(g.page == .bracket && g.season.validate(),"wild card draw")
        let before=g.season.draw!, opponent=before.opponent(0)!.id
        check(before.rounds[0].count==16 && !before.full,"all 32 drawn")
        try button("profile.16");check(g.selectedPro==16 && g.playerSource == .bracket,"active profile")
        key(53);key(124);check(g.drawRound==1,"keyboard bracket")
        key(123);try button("journey");try paint()
        check(g.active?.mode == .world && g.active?.rival.proID==opponent,"draw matches table")
        try button("draw");try button("returnDraw");check(g.ready,"scoreboard returns to aimer")
        key(53);try button("draw");try button("profile.2");try paint()
        check(g.active?.mode == .world && !o.zones.contains(where:{$0.action=="challenge"}),"profile cannot replace paused match")
        try button("backToDraw");try button("returnDraw");check(g.page == .paused,"return to pause")
        key(53);reload()
        check(g.active?.rival.proID==opponent && g.season.draw?.seed==before.seed,"draw restored")
        key(53);try button("surrender");try button("concede")
        check(g.season.draw?.eliminated==true && g.season.validate(),"whole draw completes on player loss")
        try button("draw");check(g.drawRound==4,"champion shown after exit")
        for r in 0..<5 {try button("drawRound.\(r)");try paint(1000,625)}
        key(53);check(g.page == .frameEnd,"return from results")
        try button("nextRound")
        check(g.active?.rival.proID==opponent && g.season.draw?.champion==nil,"retry same table")
        check(g.season.draw?.rounds[0].filter{!$0.hasPlayer}.allSatisfy{$0.done}==true,"other results retained")
        key(53);try button("home");try button("road");try paint(1000,625)
        try button("edition");key(53);check(g.season.draw?.seed==before.seed,"safe cancellation")
        try button("edition");try button("nextFormat.1");try button("redraw")
        check(g.season.draw?.full==true && g.season.draw?.rounds[0][0].bestOf==19,"long redraw")
        let saved=Journal(directory:folder)
        check(saved.state.draw==g.season.draw && saved.state.career.rating==945 && saved.state.career.entries==2,"both editions counted once")
        // Keep these endgames in the test journal, separate from the recorded
        // full match. Exercise the actual turn transition and pause controls.
        func staged(_ f:Frame,_ seed:UInt64)->Match {
            let game=Match(.ranking,Rival("对手",0.84,.safety),0,seed:seed)
            game.frame=f
            g.season.ranking=game
            return game
        }
        var chase=Frame(first:1)
        for id in 1...19 {chase.balls[id].on=false}
        chase.inHand=false;chase.target=6;chase.scores=[30,0]
        chase.balls[0]=Ball(0,V(0,-0.6))
        chase.balls[20]=Ball(20,V(0.35,-0.3))
        chase.balls[21]=Ball(21,V(0,0.6))
        let chasing=staged(chase,21)
        g.begin(chasing)
        check(g.cpu && g.motion == .opponent && g.page == .table,"three snookers still playable")
        try paint(1000,625);untilReady()
        check(chasing.shotSerial==1 && chasing.memo?.stroke.tactic == .safety &&
              chasing.memo?.stroke.choice?.seeksCover==true && chasing.frame.winner==nil,"CPU seeks cover")
        chase.scores=[32,0];g.begin(staged(chase,22))
        check(g.page == .frameEnd && g.frame?.winner==0,"computer concedes beyond three")
        chase.scores=[0,32];chase.turn=0;g.begin(staged(chase,23))
        check(g.ready && g.page == .table && g.frame?.winner==nil,"human keeps the choice")
        check(g.suggestedPocket==nil && g.frame?.mustKeepPink==true,"avoid suggesting frame-losing pot")
        try paint(1000,625)
        let blocked=staged(Drill.kick.layout(),24)
        blocked.draft=Coach.plan(in:blocked.frame,drill:.kick)
        g.begin(blocked)
        check(g.snookered && g.trial?.hitsRail==true && g.trial?.first==nil &&
              g.trial?.incoming.count==2,"no rebound information in a competitive snooker")
        key(53);try button("settings");try button("escapeGuide.0")
        check(!g.showGuide && g.trial==nil && g.settings.guideOn,"hide only while snookered")
        try button("escapeGuide.2");key(53);key(53)
        check(g.ready && g.trial?.first==1,"optional full rebound")
        key(5);check(g.trial==nil && g.suggestedPocket==nil,"global guide switch")
        key(5);key(49);untilReady()
        check(blocked.report?.humanEscapes?.first.made==1 && blocked.report?.valid==true,"player escape registered")
        key(53);try button("report");try paint(1000,625)
        check(g.page == .report,"compare escape attempts")
        let choice=staged(Drill.lineup.layout(),25)
        g.begin(choice)
        key(48);key(124,true)
        let selected=g.aiming, savedShot=g.shot
        check(selected==g.aimOrder[1].id && g.ready,"second ball and manual adjustment")
        reload()
        check(g.aiming==selected && g.shot==savedShot,"preserve chosen ball and manual direction")
        key(48,true);check(g.aiming==g.aimOrder[0].id,"return to best choice after resume")
        // A coach view pauses a real named opponent. It must not commit,
        // re-roll, change the aiming draft, or leak the actual delivery.
        let teaching=Match(.exhibition,Rival(Pro.byID(16)!),0,seed:0x147)
        teaching.frame=Drill.lineup.layout(seed:0x147)
        g.season.exhibition=teaching
        g.begin(teaching)
        g.setPlayerName("  Alex  Lee   ")
        let draft=g.shot
        try paint(1000,625)
        try button("study")
        check(g.page == .study && g.studyCount==0 && g.study==nil,"introduction before first opponent shot")
        try button("stepStudy")
        key(17)
        check(g.ready && draft==g.shot && g.settings.studyPauses==true,"return from lesson to untouched draft")
        teaching.frame.turn=1
        teaching.draft=nil
        g.turn();untilReady()
        check(g.page == .study && g.cpu && teaching.shotSerial==0 && g.study?.played==nil,"pre-shot pause")
        check(g.study?.planned.plan.pocket != nil && g.study?.next != nil,"red links to playable colour")
        let first=g.plan, planned=g.study!.note
        try button("compare.7")
        check(g.compareID==7 && g.plan==first && g.insight==planned && g.study?.played==nil,
              "another player may only propose an independent plan")
        try button("compare.16")
        check(g.compareID==nil && g.study?.note==planned && g.plan==first,"original plan restored")
        try paint(1000,625)
        try button("studyView.1")
        check(g.studyView == .next && g.study?.next?.ruling.points ?? 0 > 0,"legal continuation")
        if g.study?.alternative != nil {try button("studyView.2");try paint()}
        for _ in 0..<90 {g.tick(1/60)}
        check(g.plan==first && teaching.shotSerial==0 && teaching.pending==nil,"frozen lesson doesn't deliver")
        key(49)
        check(g.page == .table && g.motion == .opponent,"resume without skipping")
        untilReady()
        check(teaching.shotSerial==1 && teaching.studies?.count==1 && teaching.studies?.first?.stroke.insight==planned,
              "preserve the intended and delivered shot")
        if g.page != .study {key(17)}
        if g.studyIndex>0 {key(123)}
        try button("studyView.3");try paint(1000,625)
        check(g.study?.played?.ruling==teaching.studies?.first?.ruling &&
              g.study?.played?.plan.shot==first?.shot,"independent stroke review")
        let frozen=teaching.frame
        try button("stepStudy")
        key(53)
        check(g.page == .table && teaching.frame==frozen && g.settings.studyPauses==false,"review never re-scores")
        reload()
        check(g.season.validate() && g.active?.studies?.first?.stroke.insight==planned &&
              g.active?.frame==frozen,"reload lesson with no new score")
        key(53);try button("study");try paint(1000,625);key(53)
        check(g.page == .paused,"return to pause")
        print("Input · \(checks) checks · 6-colour break 27 · \(m.shotSerial) strokes · \(m.frame.scores) · 945 points · CPU attacks \(a.attack), safety \(a.hidden), seeking cover \(a.cover).")
    }
}
