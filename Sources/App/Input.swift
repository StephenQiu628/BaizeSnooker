import AppKit

extension Overlay {
    func activate(_ id:String) {
        let a=id.split(separator:".").map(String.init)
        guard let op=a.first else {return}
        let i=Int(a.last ?? "") ?? 0
        let g=game
        switch op {
        case "tour":tourAction(a)
        case "lag","blue":lagAction(id)
        case "cueRoom":cueAction(id)
        case "fit":fittingAction(id)
        case "example":g.openExample()
        case "tactics":g.openTactics()
        case "compare":g.comparePro(i)
        case "study":g.openStudy()
        case "studyRest":
            g.reviewAnimation=nil
            g.showRest.toggle()
            g.refresh(false)
        case "studyRoll":g.rollStudy()
        case "studyPace":g.testPace(i)
        case "studyBack":g.closeStudy()
        case "studyJump":g.selectStudy(min(i,g.studyCount-1))
        case "studyPrev":g.selectStudy(g.studyIndex-1)
        case "studyNext":g.selectStudy(g.studyIndex+1)
        case "studyView":
            if let v=StudyView(rawValue:i),g.study?.stroke(v) != nil {
                g.resetStudyView()
                g.studyView=v
                g.refresh(false)
            }
        case "stepStudy":
            g.settings.studyPauses = g.settings.studyPauses != true
            g.journal.save()
            g.refresh(false)
        case "back":
            if g.page == .circuit {g.closeTour()}
            else if g.page == .cueRoom {cueAction("cueRoom.back")}
            else if g.page == .help || g.page == .settings {g.journal.save();g.switchPage(g.backTo)}
            else if g.page == .standings {g.switchPage(.ranking)}
            else if g.page == .history {g.switchPage(g.lastMenu)}
            else if g.page == .players {g.switchPage(g.playerSource)}
            else if g.page == .bracket {g.switchPage(g.bracketSource)}
            else if g.page == .newWorld {g.switchPage(.road)}
            else if g.page == .newChallenge {g.switchPage(.players)}
            else if g.page == .report {g.switchPage(g.reportFrom);g.reportRecord=nil}
            else {g.exit()}
        case "resume": if let m=g.season.resumable {g.begin(m)}
        case "home":g.exit()
        case "practice":
            g.switchPage(.practice)
        case "lessons":g.exit(to:.practice)
        case "pick":
            if let d=Drill(rawValue:a.last ?? "") {
                g.selectedDrill=d
                g.refresh(false)
            }
        case "train": g.start(.practice,drill:g.selectedDrill)
        case "ranking":g.switchPage(.ranking)
        case "road":g.switchPage(.road)
        case "compete":g.start(.ranking)
        case "history":g.lastMenu=g.page;g.switchPage(.history)
        case "report":
            if g.page == .history {
                guard career.recent.indices.contains(i) else {break}
                g.reportRecord=career.recent[i]
            } else {g.reportRecord=nil}
            g.reportFrom=g.page;g.switchPage(.report)
        case "standings":g.switchPage(.standings)
        case "journey":enterChampionship()
        case "format":
            if !career.joined || career.round==5 {g.season.career.full=(i==1);g.journal.save()}
        case "settings","help":
            if g.page == .table {
                if g.replay != nil { g.skip();return }
                if g.placing {g.placeMode()}
                g.pickBall=false
                g.pause()
            }
            g.backTo=g.page
            g.switchPage(op=="settings" ? .settings:.help)
        case "guide":
            if let mode=Guide(rawValue:i) {
                g.settings.guides=mode
                if mode != .off {g.settings.lastGuide=mode}
            }
            g.updateAim()
        case "escapeGuide":
            if let option=EscapeGuide(rawValue:i) {g.settings.escapeGuide=option;g.updateAim()}
        case "mini":g.settings.minimap=(i==1)
        case "cut":g.settings.automaticCut=(i==1)
        case "mark":g.settings.markedWhite=(i==1)
        case "rate":g.settings.speedAI=[1,1.75,3][i]
        case "sens":g.settings.sensitivity=[0.55,1,1.65][i]
        case "vertical":g.settings.dragDownRaises=(i==0)
        case "eye":
            g.settings.elevation=[0.209,0.293,0.574][i]
            g.elevation=g.settings.elevation
        case "referee":
            if let option=RefereeMode(rawValue:i) {
                g.settings.referee=option
                if option == .off || (option == .matches && g.active?.isPractice==true) {g.referee.stop()}
            }
        case "crowd":g.settings.crowd = !g.settings.crowdEnabled
        case "mute":
            g.settings.soundLevel=g.settings.soundLevel==0 ? 0.55:0
            g.audio.volume=g.settings.soundLevel
            if g.settings.soundLevel==0 {g.referee.stop()}
        case "localName":
            guard g.page == .settings,let window else {return}
            let alert=NSAlert()
            alert.messageText="本地球手姓名"
            alert.informativeText="记分牌和英语裁判将使用这个名字。最多 18 个字符，留空恢复默认称呼。"
            let name=NSTextField(frame:rect(0,0,300,27))
            name.stringValue=g.referee.homeName ?? ""
            alert.accessoryView=name
            alert.addButton(withTitle:"保存")
            alert.addButton(withTitle:"取消")
            alert.window.initialFirstResponder=name
            alert.beginSheetModal(for:window) { [weak g] reply in
                if reply == .alertFirstButtonReturn { g?.setPlayerName(name.stringValue,persist:true) }
            }
        case "pause":g.pause()
        case "unpause":g.switchPage(.table);g.updateAim()
        case "surrender":if g.active?.canConcede==true {g.switchPage(.warning)}
        case "cancel":g.switchPage(.paused)
        case "concede":g.concede()
        case "camera":
            if !g.placing {
                g.camera=Camera(rawValue:(g.displayCamera.rawValue+1)%3) ?? .cue
                g.switched=true;g.zoom=false;g.refresh()
            }
        case "guides":
            g.settings.toggleGuides();g.updateAim()
            let hint=g.escapeGuide == .firstCushion ? "解球引导至首库":(g.escapeGuide == .hidden ? "本杆按设置隐藏解球引导":"已开启"+g.settings.guides.title)
            g.notice(g.settings.guideOn ? hint:"引导线已隐藏",1.35)
            g.journal.save()
        case "place":g.placeMode()
        case "resetSpin":if g.ready {g.shot.spin = .zero;g.updateAim()}
        case "target":g.cycleTarget()
        case "hint":g.offerHint()
        case "undo":
            if g.canUndo {
                g.active?.retryPractice();g.turn();g.remember();g.notice("已恢复上一杆的球位与杆法")
            }
        case "restart":g.active?.resetTable();g.turn();g.remember()
        case "nextDrill":
            if let d=g.active?.drill, d.index+1 < Drill.allCases.count {
                g.selectedDrill=Drill.allCases[d.index+1]
                g.start(.practice,drill:g.selectedDrill)
            }
        case "replay":g.watchLast()
        case "skip":g.skip()
        case "speed":
            g.settings.speedAI = g.settings.speedAI == 1 ? 1.75:(g.settings.speedAI==1.75 ? 3:1)
            g.journal.save()
        case "shoot":g.shoot()
        case "nominate":g.pickBall.toggle()
        case "ball":g.assign(i==0 ? nil:i)
        case "again","replace":
            if g.active?.askAgain(restore:op=="replace")==true {
                if g.active?.frame.missWarning==true {g.referee.warn(option:g.settings.refereeMode,volume:g.settings.soundLevel)}
                g.turn();g.remember();g.notice(op=="replace" ? "恢复原位 · 对手重打":"对手从当前球位重打")
            }
        case "acceptFoul":g.active?.offeredReplay=false;g.remember()
        case "black":g.active?.frame.chooseBlack(i);g.turn();g.remember()
        case "nextRound":
            guard let m=g.active else {break}
            if !m.done {m.resetTable();g.turn();g.remember()}
            else if m.mode == .circuit {g.exit();g.openTour()}
            else if m.mode == .ranking {g.exit(to:.ranking)}
            else if m.mode == .exhibition {g.begin(g.season.challenge(m.rival.proID ?? g.selectedPro))}
            else if m.frames[0]>m.frames[1] {g.exit(to:.road)}
            else {g.start(m.mode,fresh:true)}
        default:championshipAction(op,i)
        }
        if g.page == .settings {g.journal.save()}
        g.refresh(g.page != .table || op == "camera")
        needsDisplay=true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let track {removeTrackingArea(track)}
        let new=NSTrackingArea(rect:.zero,options:[.inVisibleRect,.mouseMoved,.mouseEnteredAndExited,.activeInKeyWindow],owner:self,userInfo:nil)
        track=new;addTrackingArea(new)
    }
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    func pointer(_ event:NSEvent)->V {
        let p=convert(event.locationInWindow,from:nil)
        return V(p.x,p.y)/unit
    }
    func zone(_ p:V)->String {
        zones.last(where:{$0.box.contains(pt(p))})?.action ?? ""
    }
    override func mouseMoved(with event:NSEvent) {
        let z=zone(pointer(event))
        if z != hover {
            hover=z
            if !z.isEmpty {NSCursor.pointingHand.set()}
            else {NSCursor.arrow.set()}
            needsDisplay=true
        }
    }
    override func mouseExited(with event:NSEvent) {hover="";needsDisplay=true}
    func tablePosition(_ p:V)->V? {
        game.lens(w/h).unproject(p/V(w,h))
    }
    func manipulate(_ p:V,_ fine:Bool) {
        let g=game
        let previous=prev
        let d=p-previous
        prev=p
        switch down {
        case "lag.power":adjustLag(p)
        case "cueRoom.strip":focusCue(p)
        case "sound":
            g.settings.soundLevel=clamp((p.x-progressBar.minX)/progressBar.width,0,1)
            g.audio.volume=g.settings.soundLevel
            if g.settings.soundLevel==0 {g.referee.stop()};g.refresh(false)
        case "power":
            if g.ready {g.shot.power=clamp((p.x-powerBox.minX)/powerBox.width,0.01,1);g.updateAim()}
        case "spin":
            if g.ready {
                var spin=(p-spinCenter)*V(1,-1)/(spinRadius*0.77)
                if spin.len<0.08 {spin = .zero}
                g.shot.spin=spin;g.updateAim()
            }
        case "map":
            if g.ready {
                let rel=p-mid(smallMap)
                g.aimAt(V(rel.y,rel.x)/min(smallMap.width/(2*Table.l),smallMap.height/(2*Table.w)))
            }
        case "_place":
            if let point=tablePosition(p),let id=g.selection {_=g.move(point,id:id)}
        case "_aim":
            guard g.ready else {return}
            if fine || g.displayCamera == .cue {
                let turn=fine ? 0.000115:0.00255
                g.shot.yaw+=d.x*turn*g.settings.sensitivity*(g.zoom ? 0.47:1)
                if g.displayCamera == .cue {
                    // Measure the dead zone from mouse-down so slow drags still accumulate.
                    func pitchOffset(_ y:Double)->Double {
                        let offset=y-start.y
                        return offset-clamp(offset,-3,3)
                    }
                    let dy=pitchOffset(p.y)-pitchOffset(previous.y)
                    let gain=(fine ? 0.00030:0.00245)*(g.zoom ? 0.47:1)
                    let change=(g.settings.raisesOnDownDrag ? dy:-dy)*gain
                    g.elevation=clamp(g.elevation+change,0.185,1.18)
                }
                g.updateAim()
            } else if let point=tablePosition(p) {g.aimAt(point)}
        default:break
        }
    }
    override func mouseDown(with event:NSEvent) {
        window?.makeFirstResponder(self)
        pointerBegan(pointer(event),fine:event.modifierFlags.contains(.shift))
    }
    func pointerBegan(_ p:V,fine:Bool=false) {
        keyboard="";down=zone(p);dragged=false;start=p;prev=p;original=game.shot
        if down.isEmpty && game.page == .table {
            if game.placing {
                down="_place"
                if let q=tablePosition(p),let m=game.active,m.drill == .solo {
                    let near=m.frame.balls.filter{$0.on}.min{($0.p-q).len<($1.p-q).len}
                    if let b=near,(b.p-q).len < 0.081 {game.selection=b.id;game.refresh(false);return}
                }
            } else if game.ready {
                pressedBall=nil
                down="_aim"
                if !fine && game.displayCamera == .cue,let f=game.frame {
                    // A click on a projected ball points at its centre. Holding
                    // and dragging is always a pure angular adjustment.
                    let lens=game.lens(w/h)
                    if let hit=f.balls.dropFirst().filter({$0.on}).compactMap({ ball -> (Int,Double)? in
                        guard let q=lens.project(xyz(ball.p,Table.r)) else {return nil}
                        let v=(q*V(w,h)-p).len
                        let size=(lens.project(xyz(ball.p,Table.r)+lens.right*Table.r).map{(($0-q)*V(w,h)).len} ?? 0)
                        return v<max(9,size+2) ? (ball.id,v):nil
                    }).min(by:{$0.1<$1.1}) {pressedBall=hit.0}
                }
            }
        }
        manipulate(p,fine)
        needsDisplay=true
    }
    override func mouseDragged(with event:NSEvent) {
        pointerMoved(pointer(event),fine:event.modifierFlags.contains(.shift))
    }
    func pointerMoved(_ p:V,fine:Bool=false) {
        if (p-start).len>2 {dragged=true}
        manipulate(p,fine)
    }
    override func mouseUp(with event:NSEvent) {
        pointerEnded(pointer(event),fine:event.modifierFlags.contains(.shift),count:event.clickCount)
    }
    func pointerEnded(_ p:V,fine:Bool=false,count:Int=1) {
        let action=down
        down="";needsDisplay=true
        if action=="sound" {game.journal.save();return}
        if action=="_aim" && !dragged && game.displayCamera == .cue && !fine,
           let id=pressedBall,let b=game.frame?.balls[id] { game.aimAt(b.p) }
        if action=="_place" {game.remember()}
        if action.isEmpty || action.hasPrefix("_") || ["power","map","spin","lag.power","cueRoom.strip"].contains(action) {return}
        if zone(p)==action {
            if action.hasPrefix("pick.") && count>1 {activate(action);activate("train")}
            else {activate(action)}
        }
    }
    override func rightMouseDown(with event:NSEvent) {
        beginPull(pointer(event))
    }
    func beginPull(_ p:V) {
        guard game.ready else {return}
        start=p;original=game.shot;game.pull=0
        game.refresh()
    }
    override func rightMouseDragged(with event:NSEvent) {
        movePull(pointer(event))
    }
    func movePull(_ p:V) {
        guard game.ready,game.pull != nil else {return}
        let displacement=p-start
        let power=clamp(displacement.y/190,0,1)
        game.pull=power
        game.shot.power=power;game.updateAim()
    }
    override func rightMouseUp(with event:NSEvent) { endPull() }
    func endPull() {
        guard let pull=game.pull,game.ready else {return}
        if pull>0.045 {game.shoot()}
        else {game.pull=nil;game.shot=original;game.updateAim()}
    }
    override func scrollWheel(with event:NSEvent) {
        guard game.ready, event.momentumPhase.isEmpty else {return}
        let delta=event.scrollingDeltaY*(event.hasPreciseScrollingDeltas ? 0.0016:0.022)
        game.shot.power+=delta
        game.updateAim()
    }
    func movement(_ code:UInt16,_ fine:Bool, dt:Double=0) {
        guard game.ready else {return}
        let g=game
        let amount=(fine ? (dt>0 ? 0.0038*dt:0.000045) : (dt>0 ? 0.135*dt:0.00055))*(g.zoom ? 0.5:1)
        let power=dt>0 ? dt*0.40:(fine ? 0.002:0.01)
        let cue=dt>0 ? dt*1.3:(fine ? 0.02:0.09)
        switch code {
        case 123:g.shot.yaw-=amount
        case 124:g.shot.yaw+=amount
        case 125:g.shot.power-=power
        case 126:g.shot.power+=power
        case 13:g.shot.spin.y+=cue
        case 1:g.shot.spin.y-=cue
        case 0:g.shot.spin.x-=cue
        case 2:g.shot.spin.x+=cue
        default:return
        }
        g.updateAim()
    }
    func repeatKeys(_ dt:Double) {
        guard let key=activeKey,game.ready else {return}
        keyElapsed+=dt
        if keyElapsed>0.24 {movement(key,holdFine,dt:dt)}
    }
    override func flagsChanged(with event:NSEvent) {
        holdFine=event.modifierFlags.contains(.shift);game.pressedShift=holdFine;needsDisplay=true
    }
    func resetInput() {
        activeKey=nil;heldZoom=false;holdFine=false;game.zoom=false;game.pressedShift=false
        if game.pull != nil && game.motion == .ready {game.shot=original;game.pull=nil;game.updateAim()}
        down="";hover="";keyboard="";game.refresh()
    }
    func esc() {
        switch game.page {
        case .home:break
        case .lag:activate("lag.back")
        case .table:
            if game.pull != nil && game.motion == .ready {resetInput()}
            else {game.pause()}
        case .paused:activate("unpause")
        case .study:activate("studyBack")
        case .warning:activate("cancel")
        case .decision:activate("home")
        case .frameEnd:
            if game.active?.mode == .circuit {game.exit();game.openTour()}
            else {activate("home")}
        case .drillEnd:activate("lessons")
        default:activate("back")
        }
    }
    func focusStep(_ forward:Bool) {
        let z=zones.filter(\.focusable)
        if z.isEmpty {return}
        let p=z.firstIndex(where:{$0.action==keyboard}) ?? (forward ? -1:0)
        keyboard=z[(p+(forward ? 1:-1)+z.count)%z.count].action
        needsDisplay=true
    }
    override func keyDown(with event:NSEvent) {
        let k=event.keyCode
        if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.control) {super.keyDown(with:event);return}
        if event.isARepeat {return}
        press(k,fine:event.modifierFlags.contains(.shift),number:Int(event.charactersIgnoringModifiers ?? ""))
    }
    func press(_ k:UInt16,fine:Bool=false,number:Int?=nil) {
        if k==53 {esc();return}
        let g=game
        if g.page == .lag && lagKey(k) {return}
        if g.onTrial != nil {
            if k==123 || k==124 {activate(k==123 ? "fit.left":"fit.right");return}
            if k==8 {activate("fit.next");return}
            if keyboard.isEmpty && (k==49 || k==36 || k==76) {activate("fit.shoot");return}
        }
        if g.onTrial==nil && g.page == .cueRoom && k==49 && keyboard.isEmpty {activate("cueRoom.detail");return}
        if k==17 {
            if g.page == .study {g.closeStudy()} else {g.openStudy()}
            return
        }
        if g.page == .study {
            if k==9 {g.rollStudy();return}
            if k==123 || k==124 {keyboard="";g.selectStudy(g.studyIndex+(k==123 ? -1:1));return}
            if k==49 {g.closeStudy();return}
            if let n=number,(1...StudyView.allCases.count).contains(n) {activate("studyView.\(n-1)");return}
            if keyboard.isEmpty && (k==36 || k==76) {g.closeStudy();return}
        }
        if g.page != .table {
            if g.page == .circuit && (k==123 || k==124) {keyboard="";tourArrow(k==124);return}
            if g.page == .cueRoom && (k==123 || k==124) {keyboard="";activate(k==124 ? "cueRoom.right":"cueRoom.left");return}
            if g.page == .bracket && (k==123 || k==124) {
                keyboard="";activate("drawRound.\(clamp(g.drawRound+(k==124 ? 1:-1),0,4))");return
            }
            if g.page == .players && (123...126).contains(k) && keyboard.isEmpty {
                let offset=k==123 ? -8:k==124 ? 8:k==125 ? 1:-1
                activate("pickPro.\((g.selectedPro+31+offset)%32+1)");return
            }
            if g.page == .practice && (k==125 || k==126) {
                let n=Drill.allCases.count
                g.selectedDrill=Drill.allCases[(g.selectedDrill.index+n+(k==125 ? 1:-1))%n]
                keyboard="";needsDisplay=true;return
            }
            if k==48 || k==125 || k==126 {focusStep(!fine && k != 126);return}
            if k==36 || k==76 || k==49 {
                if !keyboard.isEmpty {activate(keyboard);return}
                switch g.page {
                case .home:activate(g.season.resumable==nil ? "tour":"resume")
                case .circuit:tourDefault()
                case .practice:activate("train")
                case .ranking:activate("compete")
                case .road:activate("journey")
                case .players:activate(g.active == nil ? "challenge":"back")
                case .bracket:activate(g.active == nil && career.round<5 ? "journey":"back")
                case .newWorld,.newChallenge:activate("back")
                case .drillEnd:activate(g.active?.lastGrade?.passed==true && g.active?.drill != .solo ? "nextDrill":"undo")
                case .frameEnd:activate("nextRound")
                case .decision:activate(g.frame?.blueDecider==true ? "blue.0":"black.0")
                case .paused:activate("unpause")
                default:break
                }
            } else if k==15 && g.page == .drillEnd {activate("undo")}
            else if k==9 && g.canReplay {activate("replay")}
            return
        }
        if k==8 {activate("camera");return}
        if k==5 {activate("guides");return}
        if k==46 {g.settings.minimap.toggle();g.refresh(false);g.journal.save();return}
        if k==49 || k==36 || k==76 {
            if g.motion != .ready {g.skip()}
            else if g.placing {g.placeMode()}
            else {g.shoot()}
            return
        }
        if k==11 {activate("place");return}
        if let num=number, (2...7).contains(num),
           g.frame?.target==0 || g.frame?.freeBallAvailable==true {
            g.assign(14+num);return
        }
        guard g.ready else {return}
        switch k {
        case 6:heldZoom=true;g.zoom=true;g.refresh()
        case 48:g.cycleTarget(backwards:fine)
        case 15:activate("undo")
        case 4:activate("hint")
        case 9:activate("replay")
        case 7:activate("resetSpin")
        case 3:if g.frame?.target==0 || g.frame?.freeBallAvailable==true {activate("nominate")}
        case 123...126,0,1,2,13:
            activeKey=k;keyElapsed=0;holdFine=fine
            movement(k,holdFine)
        default:break
        }
    }
    override func keyUp(with event:NSEvent) {releaseKey(event.keyCode)}
    func releaseKey(_ k:UInt16) {
        if activeKey==k {activeKey=nil}
        if k==6 {heldZoom=false;game.zoom=false;game.refresh()}
    }
}
