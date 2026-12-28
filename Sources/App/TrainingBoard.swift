import AppKit
import MetalKit

/// Alternative local, terminal-based player for manual QA on a headless Mac.
/// Only accepts game actions. No AX access, OS screen capture, synthetic events,
/// network services or access to the desktop game's player profile.
enum TrainingBoard {
    static func render(_ arena:Arena?,_ overlay:Overlay,_ w:Int,_ h:Int) throws -> NSBitmapImageRep {
        let g=overlay.game
        let target=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:w*4,bitsPerPixel:32)!
        let gc=NSGraphicsContext(bitmapImageRep:target)!.cgContext
        if let arena {
            let rep=try photo(arena,w,h,g.lens(Double(w)/Double(h)),g.currentBalls,g.visibleCue,
                              drops:g.shownDrops,orientation:g.showTable && g.settings.markedWhite ? g.cueOrientation:nil,
                              cueBalls:g.frame?.balls)
            gc.draw(rep.cgImage!,in:overlay.bounds)
        } else {
            gc.setFillColor(Ink.panel.cgColor);gc.fill(overlay.bounds)
        }
        gc.translateBy(x:0,y:CGFloat(h))
        gc.scaleBy(x:1,y:-1)
        NSGraphicsContext.saveGraphicsState()
        let current=NSGraphicsContext(cgContext:gc,flipped:true)
        NSGraphicsContext.current=current
        if arena==nil && g.showTable {
            // Diagnostic projections when a test host has no GPU. Shared game
            // coordinates keep aiming and collision checks pixel-for-pixel.
            let lens=g.lens(Double(w)/Double(h))
            let size=V(Double(w),Double(h))
            func xy(_ p:V,_ z:Double=Table.r)->V? {lens.project(xyz(p,z)).map{$0*size}}
            let cloth=Ink.green.blended(withFraction:0.65,of:.black)!
            if g.displayCamera == .overhead,let a=xy(V(-Table.w,-Table.l)),let b=xy(V(Table.w,Table.l)) {
                overlay.miniTable(box:rect(a.x,a.y,b.x-a.x,b.y-a.y),balls:g.currentBalls,paths:nil,large:true)
            } else {
                card(overlay.bounds,cloth)
                for p in Table.pockets {if let point=xy(p,0){dot(point,12,Ink.deep)}}
                for b in g.currentBalls where b.on {
                    guard let p=xy(b.p),let r=xy(b.p+v2(lens.right)*Table.r) else {continue}
                    orb(p,min(120,(p-r).len),Ink.balls[b.value])
                }
            }
        }
        gc.beginTransparencyLayer(auxiliaryInfo:nil)
        overlay.draw(overlay.bounds)
        gc.endTransparencyLayer()
        NSGraphicsContext.restoreGraphicsState()
        return target
    }
    static func run()throws {
        guard let root=Bundle.main.resourceURL else {throw GameError("找不到球场资源。")}
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.appearance=NSAppearance(named:.darkAqua)
        let arena=try MTLCreateSystemDefaultDevice().map { try Arena(root:root,device:$0) }
        print(arena==nil ? "CPU · 诊断投影":"Metal · 比赛视图")
        let fm=FileManager.default
        let folder=URL(fileURLWithPath:"/private/tmp",isDirectory:true).appendingPathComponent("baize-board-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? fm.removeItem(at:folder)}
        let output=folder.appendingPathComponent("table.png")
        func openTable()->Overlay {
            let g=Play(journal:Journal(directory:folder),root:root)
            g.settings.soundLevel=0
            return Overlay(game:g)
        }
        var view=openTable()
        var width=1280,height=800
        let keys:[String:UInt16]=["esc":53,"space":49,"enter":36,"tab":48,"up":126,"down":125,
                                    "left":123,"right":124,"a":0,"s":1,"d":2,"w":13,"x":7,"c":8,
                                    "b":11,"v":9,"r":15,"h":4,"g":5,"t":17,"z":6,"m":46,"f":3]
        func display()throws {
            try autoreleasepool {
                view.frame=rect(0,0,Double(width),Double(height))
                let image=try render(arena,view,width,height)
                try image.representation(using:.png,properties:[:])?.write(to:output,options:.atomic)
            }
        }
        func advance(_ count:Int) {
            for _ in 0..<count {
                let game=view.game
                func pending() -> Bool {
                    game.preparingExample || (game.motion == .opponent && game.plan == nil)
                }
                if pending() {
                    let until=Date().addingTimeInterval(8)
                    while pending() && Date()<until {
                        RunLoop.main.run(until:Date().addingTimeInterval(0.002))
                    }
                }
                view.repeatKeys(1/60)
                game.tick(1/60)
            }
        }
        try display()
        print("TABLE",output.path)
        print("点球台 x,y  拖曳 x,y,x,y  微调 +x,y,x,y  拉杆 *x,y,x,y  按键 space g c r ...   走帧 @60  重开 reload  退出 quit")
        while true {
            let g=view.game
            let f=g.frame
            print(g.page,g.motion,g.displayCamera,g.settings.guides,f?.scores ?? [],"·",g.active?.memo?.ruling.message ?? "","·",g.journal.error ?? "")
            print("› ",terminator:"");fflush(stdout)
            guard let line=readLine(),line != "quit" else {g.remember();return}
            let commands=line.lowercased().split(separator:" ").map(String.init)
            for (i,word) in commands.enumerated() {
                let fine=word.first=="+",pull=word.first=="*"
                let cmd=String(word.dropFirst(fine || pull ? 1:0))
                let key=cmd.split(separator:":").first.map(String.init) ?? ""
                if key=="reload" {
                    view.game.remember();view=openTable()
                } else if key=="window",cmd.contains(":") {
                    let dims=cmd.dropFirst(7).split(separator:"x").compactMap{Int($0)}
                    if dims.count==2 {(width,height)=(clamp(dims[0],900,2000),clamp(dims[1],600,1400))}
                } else if cmd.hasPrefix("@"),let frames=Int(cmd.dropFirst()) {
                    advance(clamp(frames,0,4200))
                } else if cmd.contains(",") {
                    let c=cmd.split(separator:",").compactMap{Double($0)}
                    if [2,4].contains(c.count) && c.allSatisfy({$0.isFinite && abs($0)<5000}) {
                        let p=V(c[0],c[1])/view.unit
                        let q=c.count==2 ? p:V(c[2],c[3])/view.unit
                        if pull {view.beginPull(p);view.movePull(q);view.endPull()}
                        else {
                            view.pointerBegan(p,fine:fine)
                            if c.count==4 {view.pointerMoved(q,fine:fine)}
                            view.pointerEnded(q,fine:fine)
                        }
                    }
                } else if let code=keys[key] {
                    view.press(code,fine:fine)
                    if cmd.contains(":"),let steps=Int(cmd.split(separator:":").last ?? "") {
                        advance(clamp(steps,0,900))
                    }
                    view.releaseKey(code)
                } else if let number=Int(key),(1...7).contains(number) {view.press(65535,number:number)}
                if i<commands.count-1 && view.revision != view.game.revision {try display()}
            }
            try display()
        }
    }
}
