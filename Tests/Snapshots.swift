import AppKit
import MetalKit

@main struct Gallery {
    static func main()throws {
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.appearance=NSAppearance(named:.darkAqua)
        let root=URL(fileURLWithPath:"Resources")
        let arena=try MTLCreateSystemDefaultDevice().map{try Arena(root:root,device:$0)}
        let folder=URL(fileURLWithPath:"/private/tmp/baize-gallery-\(getpid())",isDirectory:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        let g=Play(journal:Journal(directory:folder),root:root)
        g.settings.soundLevel=0
        let overlay=Overlay(game:g)
        let args=CommandLine.arguments.dropFirst()
        func shoot(_ name:String,_ w:Int=1280,_ h:Int=800)throws {
            if !args.isEmpty && !args.contains(name) {return}
            overlay.frame=rect(0,0,Double(w),Double(h))
            let target=try TrainingBoard.render(arena,overlay,w,h)
            print(name,overlay.zones.count)
            let out=URL(fileURLWithPath:"/private/tmp/baize-view-"+name+".png")
            try target.representation(using:.png,properties:[:])!.write(to:out)
        }
        try shoot("home");try shoot("small",1000,625)
        g.switchPage(.practice);try shoot("practice")
        g.selectedDrill = .bank;try shoot("bank")
        g.switchPage(.ranking);try shoot("ranking")
        g.switchPage(.road);try shoot("career")
        g.switchPage(.players);try shoot("players");try shoot("playersSmall",1000,625)
        for p in Pro.all {g.selectedPro=p.id;try shoot("pro"+String(p.id))}
        g.switchPage(.newWorld);try shoot("welcome")
        g.switchPage(.standings);try shoot("standings")
        g.switchPage(.settings);try shoot("settings")
        g.switchPage(.help);try shoot("help")
        g.switchPage(.history);try shoot("history")
        g.start(.practice,drill:.straight)
        try shoot("straight");try shoot("square",1050,902)
        g.shoot();g.skip();try shoot("drillEnd")
        g.exit()
        g.start(.ranking);try shoot("game");try shoot("smallGame",1000,625)
        g.pause();try shoot("paused")
        g.switchPage(.table)
        g.camera = .tv;try shoot("matchTV")
        g.camera = .overhead;try shoot("matchFull")
        g.placing=true;try shoot("place")
        g.placing=false;g.exit()
        try shoot("resuming")
        g.start(.ladder);try shoot("qualify");g.concede();try shoot("result")
        g.exit(to:.road)
        g.season.career.qualified=3;g.season.career.round=4;g.season.career.joined=true
        try shoot("finals")
        g.start(.world);g.active!.frame.target=0;g.pickBall=true;try shoot("nominate")
        g.exit(to:.road)
        g.season.redrawWorld(seed:202612)
        try shoot("world")
        overlay.openDraw(from:.road)
        try shoot("draw");try shoot("drawSmall",1000,625)
        g.start(.world);try shoot("versus");g.pause();try shoot("worldPause")
        g.concede();try shoot("worldResult")
        overlay.openDraw(from:.frameEnd)
        for i in 0..<5 {g.drawRound=i;try shoot("results"+String(i))}
        g.exit(to:.road);try shoot("retry")
        g.switchPage(.players);g.selectedPro=12;try shoot("playerInWorld")
    }
}
