import AppKit

/// AppKit event tests on an isolated, silent match. No window is shown.
enum LagControls {
    static func run(root:URL) throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("baize-lag-"+UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:folder)}
        var count=0
        func check(_ ok:Bool,_ note:String,_ line:Int = #line) throws {
            guard ok else {throw GameError("Lag controls \(line) · "+note)}
            count+=1
        }
        var game=Play(journal:Journal(directory:folder),root:root)
        var view=Overlay(game:game)
        func load(_ name:String) {
            game=Play(journal:Journal(directory:folder.appendingPathComponent(name)),root:root)
            game.settings.soundLevel=0
            view=Overlay(game:game)
        }
        func paint(_ width:Int=1280,_ height:Int=800) throws {
            try autoreleasepool {
                view.frame=rect(0,0,Double(width),Double(height))
                _=try TrainingBoard.render(nil,view,width,height)
                try check(game.journal.error==nil,game.journal.error ?? "save")
                for (i,a) in view.zones.enumerated() {
                    try check(view.area.contains(a.box),"offscreen "+a.action)
                    for b in view.zones.dropFirst(i+1) {
                        let overlap=a.box.intersection(b.box)
                        try check(overlap.isEmpty || overlap.width<2 || overlap.height<2,
                                  "overlap \(a.action) and \(b.action)")
                    }
                }
            }
        }
        func tap(_ id:String) throws {
            try paint()
            guard let z=view.zones.first(where:{$0.action==id}) else {
                throw GameError("Missing \(id) on \(game.page) · \(view.zones.map(\.action))")
            }
            view.pointerBegan(mid(z.box));view.pointerEnded(mid(z.box))
        }
        func key(_ code:UInt16) {view.press(code);view.releaseKey(code)}
        func event(_ name:String) throws -> Match {
            load(name)
            game.season.circuit=CareerCircuit(seed:0x167)
            for _ in CareerCircuit.calendar where game.season.circuit?.event.rule != .shootOut {
                if game.season.circuit?.finished==false {_=game.season.moveTour(skip:true)}
                _=game.season.moveTour()
            }
            game.openTour()
            try tap("tour.play")
            guard let m=game.active else {throw GameError("Missing shootout")}
            try check(game.page == .lag && m.clock==ShootClock() && m.lagWinner==nil,"lag precedes break")
            try check(game.displayCamera == .overhead && game.visibleCue==nil &&
                      game.currentBalls.filter(\.on).map(\.id)==[0,16],"only white and yellow visible")
            try paint(1000,625)
            try paint(1000,900)
            try paint(1550,735)
            try paint()
            return m
        }
        func resume(_ name:String) throws -> Match {
            game.remember()
            try check(game.journal.error==nil,"before reload")
            load(name)
            try check(game.journal.error==nil && game.season.validate(),"resume existing journal")
            try tap("resume")
            guard let m=game.active else {throw GameError("No saved shootout")}
            return m
        }
        func tie(_ m:Match) {
            m.frame.scores=[21,21]
            _=m.clock?.roll(600)
            m.frame.finishClock()
            game.turn()
        }

        let manual=try event("manual")
        let slider=view.lagPowerBox
        view.pointerBegan(mid(slider));view.pointerMoved(V(slider.minX,slider.midY))
        view.pointerEnded(V(slider.minX,slider.midY))
        try check(game.lagPower==0,"mouse adjustment")
        key(124);try check(game.lagPower==0.001,"precision keyboard adjustment")
        key(123);key(49)
        guard let drawn=manual.contest else {throw GameError("Lag did not start")}
        try check(!drawn.automatic && drawn.winner==1 && !drawn.legal[0],"underhit loses lag")
        game.tick(0.25)
        try check(game.currentBalls[16].p != OpeningLag.starts[1] && manual.clock==ShootClock(),
                  "real animation leaves both clocks stopped")
        view.activate("lag.1");view.activate("lag.auto")
        try check(manual.lagWinner==nil && manual.contest==drawn,"no result change mid-flight")
        try tap("lag.back")
        try check(game.page == .circuit && game.active==nil,"return to calendar")
        let settled=try resume("manual")
        try check(game.page == .lag && settled.contest==drawn && game.lagTime==drawn.duration,
                  "no reroll on resume")
        try tap("lag.start")
        try check(game.ready && settled.lagWinner==1 && settled.clock==ShootClock(),"computer delegates break")
        let restored=try resume("manual")
        try check(game.ready && restored.lagWinner==1,"no second lag before first real shot")
        tie(restored)
        let first=restored.blueStarter
        try check(game.page == .table && first==restored.frame.turn,"computer decides blue order")
        let cpu=try resume("manual")
        try check(cpu.blueStarter==first && cpu.frame.turn==first && game.page == .table,
                  "computer choice persists")
        game.exit()

        let auto=try event("automatic")
        // Match the opposing power once to reach an exact tie, then use
        // only the ordinary controls for the second attempt.
        game.lagPower=OpeningLag(seed:auto.seed,skill:auto.rival.skill).powers[1]
        try tap("lag.play");try tap("lag.skip")
        try check(auto.contest?.winner==nil && auto.contest?.attempt==1,"equal return, no winner")
        try tap("lag.auto")
        try check(auto.contest?.automatic==true && auto.contest?.attempt==2 &&
                  game.lagTime==auto.contest?.duration,"one-click automatic re-lag")
        let logged=try resume("automatic")
        try check(logged.contest==auto.contest && logged.lagWinner==nil,"result before choosing order")
        game.exit()

        let home=try event("home")
        let steps=Int((0.551-game.lagPower)*1000+0.5)
        for _ in 0..<max(0,steps) {key(124)}
        try tap("lag.play")
        for _ in 0..<300 {game.tick(1/60)}
        try check(home.contest?.winner==0 && game.lagTime==home.contest?.duration,"manual winning return")
        try tap("lag.0")
        try check(game.ready && home.lagWinner==0 && home.shotSerial==0 && home.clock==ShootClock(),
                  "lag winner chooses to break")
        tie(home)
        try check(game.page == .decision && home.blueStarter==nil,"human chooses again on a tied frame")
        let blue=try resume("home")
        try check(game.page == .decision && blue.frame.blueAttempts==[0,0],"resume before first blue")
        try tap("blue.1")
        try check(blue.blueStarter==1 && blue.frame.turn==1 && game.page == .table,
                  "blue order independent of the break-off")
        view.activate("blue.0")
        try check(blue.frame.turn==1 && blue.blueStarter==1,"stale blue button ignored")
        game.exit()
        print("Lag controls · \(count) checks passed")
    }
}

#if LAG_CONTROLS_TEST
@main struct StandaloneLagControls {
    static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        try LagControls.run(root:URL(fileURLWithPath:"Resources"))
    }
}
#endif
