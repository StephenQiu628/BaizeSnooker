import AppKit

extension Overlay {
    var smallMap:NSRect {rect(w-265,119,225,112)}
    var spinCenter:V { V(89,h-91) }
    var spinRadius:Double { 43 }
    var powerBox:NSRect {rect(centerX-251,h-82,351,36)}
    var progressBar:NSRect {rect(leading+521,head+99+55*8+5,268,37)}

    func miniTable(box:NSRect,balls:[Ball],paths:Prediction?,large:Bool) {
        let scale=min(box.width/(2*Table.l),box.height/(2*Table.w))
        let half=Table.w*scale
        let center=mid(box)
        let interior=rect(center.x-Table.l*scale,center.y-half,Table.l*2*scale,half*2)
        let pad=large ? 9.0:4.0
        func map(_ p:V)->V { center + V(p.y,p.x)*scale }
        card(interior.insetBy(dx:-pad-1.5,dy:-pad-1.5),Ink.deep.a(0.93),pad*1.46,Ink.gold.a(0.33),0.85)
        card(interior.insetBy(dx:-pad,dy:-pad),large ? .rgb(0x522e22):.rgb(0x23363a),pad*1.25)
        card(interior.insetBy(dx:-pad*0.47,dy:-pad*0.47),.rgb(0x08503a),pad)
        card(interior,.rgb(large ? 0x0e7950:0x0b623f),1.8)
        let base=map(V(-Table.w,Table.baulk)), arc=Table.arc
        stroke(base.x,base.y,0,half*2,Ink.paper.a(0.44),large ? 1:0.65)
        var curve:[V]=[]
        for j in 0...32 {
            let a=Double(j)*Double.pi/32
            curve.append(map(V(cos(a)*arc,Table.baulk-sin(a)*arc)))
        }
        pathLine(curve,width:large ? 1:0.65,color:Ink.paper.a(0.44))
        for (i,p) in Table.pockets.enumerated() {
            let r=large ? 9.0:3.4
            dot(map(p),r,Ink.deep,Ink.gold.a(0.72),large ? 1.6:0.65)
            if i==paths?.pot && large {dot(map(p),r+6,.clear,Ink.lit.a(0.86),1.4)}
            else if !large && paths != nil && i==game.suggestedPocket {
                dot(map(p),r+2.6,.clear,Ink.gold,1.25)
            }
        }
        if let paths {
            pathLine(paths.incoming.map(map),width:large ? 1.5:1,color:Ink.paper.a(0.91))
            if large || game.settings.guides == .paths {
                pathLine(paths.object.map(map),width:large ? 1.6:1,color:Ink.lit)
                pathLine(paths.outgoing.map(map),width:large ? 1.35:0.8,color:Ink.paper.a(0.84),dash:large ? [4,5]:[2,3])
            }
            if let target=paths.ghost {dot(map(target),max(2,Table.r*scale),.clear,Ink.paper.a(0.9))}
        }
        for b in balls where b.on {
            let size=max(2.0,Table.r*scale)
            let c=map(b.p)
            if large {
                dot(c+V(0,2.5),size*1.09,Ink.deep.a(0.38))
                orb(c,size,Ink.balls[b.value])
            } else {
                dot(c,size,Ink.balls[b.value],b.value==3 || b.value==7 ? Ink.paper.a(0.5):Ink.deep.a(0.58),0.52)
            }
        }
    }
    func lineGuide() {
        guard let guide=game.trial,let f=game.frame,game.showGuide,game.ready else {return}
        let lens=game.lens(w/h)
        let screen=V(w,h)
        let elevated=game.displayCamera != .cue
        func project(_ p:V,_ z:Double=Table.r)->V? {lens.project(xyz(p,z)).map{$0*screen}}
        func radius(_ p:V)->Double {
            (project(p+v2(lens.right)*Table.r).map{($0-(project(p) ?? $0)).len}) ?? 3
        }
        func trace(_ path:[V],_ color:NSColor, width:Double=1.5, dashed:Bool=false,offset:Double=0) {
            guard path.count>1 else {return}
            var pts=[V]()
            for v in path {
                guard let point=project(v) else {break}
                pts.append(point)
            }
            guard pts.count>1 else {return}
            if offset>0 {
                let start=pts[0]
                while pts.count>1 && (pts[1]-start).len<offset {pts.remove(at:1)}
                if pts.count<2 {return}
                pts[0]+=offset*(pts[1]-start).unit
            }
            let d:[Double] = dashed ? [4,5]:[]
            pathLine(pts,width:width+1.7,color:Ink.deep.a(0.39),dash:d)
            pathLine(pts,width:width,color:color,dash:d)
        }
        var legal=true
        if let first=guide.first {
            legal=game.freeBall.map{$0==first} ?? (f.target==0 ?
                (game.nominated.map{$0==first} ?? (2...7).contains(Table.value(first))):Table.value(first)==f.target)
        }
        let color=legal ? Ink.paper.a(0.90):Ink.warn
        if elevated,let pocket=game.suggestedPocket,
           !(game.settings.guides == .paths && guide.pot != nil),
           let goal=project(Table.pockets[pocket],0) {
            let size=clamp(radius(Table.pockets[pocket])*2.45,7,34)
            dot(goal,size,.clear,Ink.gold.a(0.92),1.55)
        }
        let rCue=radius(f.balls[0].p)
        trace(guide.incoming,color,width:elevated ? 1.35:1.6,offset:rCue+2)
        if let p=guide.ghost,let c=project(p) {
            let r=radius(p)
            dot(c,r,Ink.paper.a(0.12),Ink.deep.a(0.60),2.7)
            dot(c,r,.clear,color,1.45)
            if let target=guide.first {
                if let point=project((p+f.balls[target].p)/2) {dot(point,2.2,legal ? Ink.lit:Ink.warn,Ink.deep.a(0.54),0.8)}
            }
            if game.settings.guides == .paths {
                let start=guide.object.first ?? p
                trace(guide.object,legal ? .rgb(0xffdf8b):Ink.warn,width:1.9,offset:radius(start)+1)
                trace(guide.outgoing,Ink.paper.a(0.85),width:1.35,dashed:true,offset:r+2)
                if let pot=guide.pot,let target=project(Table.pockets[pot],0) {
                    let size=clamp(radius(Table.pockets[pot])*2.0,6,32)
                    dot(target,size,.clear,Ink.lit.a(0.95),1.6)
                }
            }
        } else if let end=guide.stop,let c=project(end) { dot(c,4,.clear,color,1.5) }
    }
    func matchHUD() {
        guard let f=game.frame else {return}
        let m=match
        let playing=game.motion != .ready
        let live=game.currentBalls
        let cueView=game.displayCamera == .cue
        if game.placing {
            let camera=game.lens(w/h)
            if m.drill != .solo && !f.handAnywhere {
                let path=NSBezierPath()
                for j in 0...60 {
                    let a=Double(j)*Double.pi/60.0
                    let p=V(cos(a)*Table.arc,Table.baulk-sin(a)*Table.arc)
                    if let v=camera.project(xyz(p)) {
                        if j==0 {path.move(to:pt(v*V(w,h)))} else {path.line(to:pt(v*V(w,h)))}
                    }
                }
                path.close()
                Ink.gold.a(0.19).setFill();path.fill();Ink.lit.setStroke();path.lineWidth=1.8;path.stroke()
            }
            if let id=game.selection,let v=camera.project(xyz(f.balls[id].p,Table.r)) {
                dot(v*V(w,h),16,.clear,Ink.lit,1.5)
            }
        } else {lineGuide()}
        let dark=Ink.deep
        if cueView {
            fade(rect(0,0,w,208),[dark.a(0.96),dark.a(0.49),dark.a(0)],vertical:true)
            fade(rect(0,h-198,w,198),[dark.a(0),dark.a(0.39),dark.a(0.94)],vertical:true)
        } else {
            fade(rect(0,0,w,109),[dark.a(0.98),dark.a(0)],vertical:true)
            fade(rect(0,h-130,w,130),[dark.a(0),dark.a(0.98)],vertical:true)
        }
        button("pause",rect(30,40,42,40),"","pause.fill",.small)
        button("help",rect(81,40,42,40),"","questionmark.circle",.small)
        if game.canStudy {
            let drawVisible=cueView && m.mode == .world && game.season.draw != nil
            let studyBox:NSRect
            if drawVisible {studyBox=rect(215,103,136,39)}
            else if !cueView && !playing {studyBox=rect(w-176,87,147,35)}
            else {studyBox=rect(132,40,147,40)}
            button("study",studyBox,"大师思路  T","book",
                   game.settings.studyPauses == true ? .chosen:.small,size:14)
        }
        if game.replay != nil {
            label("上一杆回放",centerX,51,23,Ink.paper,.semibold,.center)
            label("仅回放，不重复计分",centerX,84,14,Ink.muted,.medium,.center)
        } else if m.isPractice,let d=m.drill {
            label(d.title,centerX,42,25,Ink.paper,.semibold,.center)
            label(d.objective,centerX,76,16,Ink.paper,.medium,.center,width:610)
            if !d.single {
                label("单杆 \(f.run)   ·   最高 \(f.high[0])",centerX,102,14,Ink.gold,.semibold,.center)
            }
        } else {
            let left=V(centerX-174,65),right=V(centerX+174,65)
            label(m.label+"   ·   "+Tour.format(m.bestOf),centerX,24,13,Ink.paper,.semibold,.center,width:502)
            let panel=rect(centerX-251,40,502,49)
            card(panel,Ink.deep.a(0.91),8,Ink.line)
            card(rect(centerX-57,40,114,49),Ink.panel,6)
            label(game.playerName,left.x,65,18,f.turn==0 ? Ink.gold:Ink.paper,.semibold,.center,width:103)
            if let id=m.rival.proID,let p=Pro.byID(id) {
                headshot(id,V(centerX+140,65),33,ring:f.turn==1 ? Ink.gold:Ink.line)
                label(p.short,centerX+194,65,16,f.turn==1 ? Ink.gold:Ink.paper,.semibold,.center,width:67)
            } else {label(m.rival.name,right.x,65,18,f.turn==1 ? Ink.gold:Ink.paper,.semibold,.center,width:91)}
            if f.turn==0 {dot(V(panel.minX+18,65),3.7,Ink.gold)}
            else {dot(V(panel.maxX-18,65),3.7,Ink.gold)}
            label("\(f.scores[0])",centerX-92,64,26,Ink.paper,.number,.center)
            label("\(f.scores[1])",centerX+92,64,26,Ink.paper,.number,.center)
            if let clock=m.clock,!f.blueDecider {
                clockFace(m,clock)
            } else {
                let middle=f.blueDecider ? "蓝球决胜":m.bestOf==1 ? "单局":"\(m.frames[0])  –  \(m.frames[1])"
                label(middle,centerX,64,15,f.blueDecider ? Ink.lit:Ink.muted,.number,.center)
            }
            let diff=f.scores[0]-f.scores[1]
            let gap=diff==0 ? "平分":(diff>0 ? "领先 \(diff)":"落后 \(-diff)")
            let trailing=diff>0 ? 1:0
            let needed=f.snookersNeeded(by:trailing)
            let chase=needed>0 ? "   ·   "+(trailing==0 ? "你":"对手")+"约需 \(needed) 杆斯诺克":""
            let label2=f.tieBreak ? "重摆黑球":(f.missWarning ? "再次未中将判负":"单杆 \(f.run)   ·   台面 \(f.remaining)   ·   "+gap+chase)
            let line:String
            if f.blueDecider {
                line="直进蓝球   ·   \(f.bluePots[0]) – \(f.bluePots[1])   ·   各打同样杆数后决胜"
            } else if f.target==8 {line="单杆 147    ·    再进金球得 20 分"}
            else if f.goldOn {line=label2+"   ·   可冲 167"}
            else if m.timed && m.clock?.started==false {line="开球后计时    ·    每杆须有球碰库或入袋"}
            else {line=label2}
            label(line,centerX,105,14,f.missWarning ? Ink.warn:f.goldOn || f.blueDecider ? Ink.lit:Ink.paper,.medium,.center,width:532)
            if m.mode == .circuit {
                button("tour.view",rect(centerX+264,40,88,39),"签表","list.bullet",.small,size:13)
            }
        }
        if game.page == .table,cueView,game.replay==nil,m.mode == .world,
           let draw=game.season.draw {
            scoreboard(draw,m)
        }
        button("camera",rect(w-256,39,114,41),game.displayCamera.title+"  C","camera",.small,size:14)
        button("guides",rect(w-134,39,105,41),"引导  G",game.showGuide ? "eye":"eye.slash",
               game.showGuide ? .chosen:.small,size:14)
        if game.settings.minimap && cueView {
            miniTable(box:smallMap,balls:live,paths:game.showGuide ? game.trial:nil,large:false)
            if game.ready {tag("map",smallMap,"点选球台方向",false)}
        }
        if game.replay != nil {
            button("skip",rect(centerX-107,h-102,214,52),"结束回放","forward.end",.small)
            return
        }
        if game.placing {
            let s=m.drill == .solo ? "拖动任意球调整球位":(f.handAnywhere ? "手中球 · 可在全台空位摆放":"点选半圆内的位置移动白球")
            label(s,centerX-86,h-70,17,Ink.paper,.medium,.center)
            button("place",rect(centerX+75,h-95,181,50),"完成摆球  B","checkmark",.primary)
            return
        }
        if game.pickBall {
            var values=f.balls.filter{ $0.on && (16...21).contains($0.id) && (f.target==0 || $0.value != f.target) }
            values.sort{$0.id<$1.id}
            let bx=centerX-Double(values.count)*34
            card(rect(bx-20,h-134,Double(values.count)*68+145,114),Ink.deep.a(0.94),12,Ink.line)
            label(f.freeBallAvailable ? "指定自由球":"指定彩球",centerX,h-109,15,Ink.paper,.semibold,.center)
            for (j,b) in values.enumerated() {
                let x=bx+Double(j)*68+25.0
                let action="ball.\(b.id)"
                if hover==action {dot(V(x,h-63),23,Ink.gold.a(0.2))}
                orb(V(x,h-68),15,Ink.balls[b.value])
                label("\(b.value)",x,h-40,12,Ink.paper,.number,.center)
                tag(action,rect(x-28,h-93,56,66),Table.names[b.value])
            }
            button("ball.0",rect(bx+Double(values.count)*68,h-88,91,40),"取消指定",nil,.secondary,size:13)
            return
        }
        if playing {
            let who=game.cpu ? m.rival.name : game.playerName
            let tact=game.activeShot
            let text=game.cpu ? game.plan.map{game.seeksCover ? "尝试做斯诺克":$0.tactic.title} ?? "观察球局":(game.motion == .windup ? "运杆":"出杆")
            if game.cpu,let thought=game.insight {
                label(who+"  ·  "+thought.shortTitle,centerX,h-79,18,Ink.lit,.semibold,.center,width:535)
                let line=thought.headline+"    ·    "+thought.intended.tip+"  "+powerText(thought.intended.shot.power)
                label(line,centerX,h-46,15,Ink.paper,.medium,.center,width:572)
            } else {
                label(who+"  ·  "+text,centerX,h-75,18,Ink.paper,.semibold,.center)
                if game.plan != nil || !game.cpu {label("力度 "+powerText(tact.power),centerX,h-45,14,Ink.muted,.number,.center)}
            }
            if game.cpu {
                button("speed",rect(w-278,h-93,96,43),speedName(game.settings.speedAI),"gauge.with.dots.needle.50percent",.small,size:14)
            }
            button("skip",rect(w-169,h-93,138,43),"跳过本杆","forward.end.fill",.small,size:15)
        } else {
            playerUI(f,m)
        }
        if game.statusTime>0 && !game.status.isEmpty {
            let ypos=cueView ? 134.0 : (m.offeredReplay ? h-22.0:h-144.0)
            let len = min(540,(game.status as NSString).size(withAttributes:[.font:Letter.medium.font(15)]).width+46)
            card(rect(centerX-len*0.5,ypos-17,len,35),Ink.deep.a(0.87),17)
            label(game.status,centerX,ypos,15,game.status.contains("罚") ? Ink.warn:Ink.paper,.medium,.center,width:len-26)
        }
    }

    // Rotate the scorebug only between shots. No timer or banner covers the
    // aiming line, and watching the draw never advances the game clock.
    func scoreboard(_ draw:WorldDraw,_ m:Match) {
        let other=draw.rounds[m.stage].filter{!$0.hasPlayer}
        let box=rect(133,39,208,42)
        card(box,hover=="draw" ? Ink.panel:Ink.deep.a(0.86),8,hover=="draw" ? Ink.gold:Ink.line)
        if other.isEmpty {
            icon("trophy",V(184,60),17,Ink.gold)
            label("世锦赛签表",202,60,15,Ink.paper,.semibold)
        } else {
            let tie=other[(m.shotSerial/3)%other.count]
            let names=tie.ids.compactMap{Pro.byID($0)?.short}
            guard names.count==2 else {return}
            let marker=tie.done ? "完场":"其他球桌"
            label(marker+"  ·  查看签表",box.midX,51,11.5,Ink.gold,.medium,.center)
            let score="\(names[0])   \(tie.frames[0]) – \(tie.frames[1])   \(names[1])"
            label(score,box.midX,68,13.5,Ink.paper,.semibold,.center,width:188)
        }
        tag("draw",box,"世锦赛签表")
    }

    func clockFace(_ m:Match,_ clock:ShootClock) {
        let deciding=game.motion == .ready || game.motion == .opponent
        let thinking=game.motion == .opponent
            ? m.opponentTime*min(1,game.t/max(0.53,1.35/game.settings.speedAI)):0
        let running=clock.started || game.live != nil
        let left=max(0,clock.seconds-thinking-(game.live?.report.time ?? 0))
        let seconds=Int(ceil(left))
        let shot=max(0,clock.shot-thinking)
        let urgent=seconds<=30 || (deciding && shot<=3)
        let tint=urgent ? Ink.warn:Ink.lit
        label(String(format:"%d:%02d",seconds/60,seconds%60),centerX,54,18,tint,.number,.center)
        let text=deciding && running ? String(format:"本杆  %.1f 秒",shot):(!running ? "等待开球":left==0 ? "最后一杆":"走球中")
        label(text,centerX,75,12.5,urgent ? tint:Ink.paper,.number,.center)
        if deciding && running {
            card(rect(centerX-50,85,100*shot/clock.allowance,2),tint,1)
        }
    }

    func speedName(_ s:Double)->String {String(format:s == 1.75 ? "%.2f×":"%.0f×",s)}
    func playerUI(_ f:Frame,_ m:Match) {
        let gt=game
        let id=gt.freeBall ?? gt.nominated
        let value=id.map{Table.value($0)} ?? f.target
        let colorName = (gt.freeBall != nil ? "自由 · ":"") + (value==0 ? "任意彩球":Table.names[value])
        let choose=f.target==0 || f.freeBallAvailable
        let top=gt.displayCamera == .cue
        let targetBox=rect(30,top ? 103:51,choose ? 176:(top ? 126:90),39)
        let box = !top ? targetBox.offsetBy(dx:103,dy:-10):targetBox
        card(box,Ink.deep.a(0.78),8,choose ? Ink.gold.a(0.48):Ink.line)
        if value==0 {
            for i in 0...2 { orb(V(box.minX+12+Double(i)*7,box.midY),6,Ink.balls[5+i]) }
        } else {orb(V(box.minX+19,box.midY),8.4,Ink.balls[value])}
        label(colorName,box.minX+37,box.midY,15,Ink.paper,.medium)
        if choose {
            label("选球",box.maxX-13,box.midY,13,Ink.gold,.medium,.right)
            tag("nominate",box,"指定用球")
        }
        let lead=(top || choose) ? 30:box.maxX+10
        if f.inHand || m.drill == .solo {
            button("place",rect(lead,top ? 151:(choose ? 90:42),120,38),m.drill == .solo ? "摆球  B":"手中球  B","hand.point.up.left",.small,size:14)
        }
        func cueNote(_ note:String,_ left:Double,_ y:Double) {
            let width=ceil((note as NSString).size(withAttributes:[.font:Letter.medium.font(14)]).width)+20
            card(rect(left,y-14,width,28),Ink.deep.a(0.84),7)
            label(note,left+10,y,14,Ink.gold,.medium)
        }
        if f.mustKeepPink && gt.freeBall==nil && !gt.snookered && f.touching.isEmpty {
            cueNote("先留住粉球 · 争取罚分",top ? 30:133,top ? (f.inHand ? 211:164):104)
        } else if !f.touching.isEmpty || f.freeBallAvailable || game.snookered {
            let escape=gt.showGuide && gt.escapeGuide == .firstCushion ? "斯诺克 · 引导至首库":"斯诺克 · 先解球"
            let note=f.freeBallAvailable ? "可指定自由球":(!f.touching.isEmpty ? "贴球 · 向外打":escape)
            cueNote(note,top ? 30:133,top ? (f.inHand ? 211:164):104)
        } else if let pocket=gt.suggestedPocket,let id=gt.aiming,!f.inHand,m.drill != .solo {
            let destination=["开球区左角袋","开球区右角袋","左中袋","右中袋","黑球端左角袋","黑球端右角袋"][pocket]
            let suggestion="可选 "+Table.names[Table.value(id)]+" · "+destination
            cueNote(suggestion,top ? 30:133,top ? 164:101)
        }
        if m.offeredReplay {
            let canRestore=m.memo?.ruling.miss == true
            let y=h-147,base=centerX-(canRestore ? 231:153)
            button("acceptFoul",rect(base,y,142,35),"自己打",nil,.small,size:15)
            button("again",rect(base+153,y,151,35),"对方接着打",nil,.small,size:15)
            if canRestore {
                button("replace",rect(base+315,y,151,35),"复位让对方打",nil,.small,size:15)
            }
        }
        let c=spinCenter,r=spinRadius
        dot(c,r+6,Ink.deep.a(0.60),Ink.paper.a(0.32))
        orb(c,r,NSColor.rgb(0xfcf6df))
        stroke(c.x-r+6,c.y,2*r-12,0,Ink.deep.a(0.33),0.85)
        stroke(c.x,c.y-r+6,0,2*r-12,Ink.deep.a(0.33),0.85)
        dot(c,r*0.74,.clear,Ink.deep.a(0.20))
        dot(c + V(gt.shot.spin.x,-gt.shot.spin.y)*(r*0.77),5.8,NSColor.rgb(0xbe2133),.white,1.4)
        tag("spin",rect(c.x-r-6,c.y-r-6,2*r+12,2*r+12),"白球击点",false)
        var text=""
        if gt.shot.spin.x < -0.15 {text="左塞"} else if gt.shot.spin.x>0.15 {text="右塞"}
        if gt.shot.spin.y < -0.15 {text+="低杆"} else if gt.shot.spin.y>0.15 {text+="高杆"}
        if text.isEmpty {text="中杆"}
        label(text,c.x,c.y+66,14,Ink.paper,.semibold,.center)
        button("resetSpin",rect(150,h-113,80,38),"复位 X",nil,.small,size:14)
        let pb=powerBox
        label("力度",pb.minX,pb.minY-16,15,Ink.paper,.semibold)
        label(powerText(gt.shot.power),pb.maxX,pb.minY-17,20,Ink.gold,.number,.right)
        card(rect(pb.minX,pb.midY-5,pb.width,10),Ink.deep.a(0.8),5,Ink.paper.a(0.26))
        let p=pb.minX+pb.width*gt.shot.power
        card(rect(pb.minX,pb.midY-5,max(7,p-pb.minX),10),Ink.gold,5)
        for j in 1...9 {stroke(pb.minX+Double(j)*pb.width/10,pb.midY-4,0,8,Ink.deep.a(0.5),1)}
        dot(V(p,pb.midY),8.5,Ink.paper,Ink.deep.a(0.36))
        tag("power",pb,"击球力度",false)
        button("shoot",rect(pb.maxX+38,h-106,175,58),"出杆   空格","arrow.up.right",.primary,size:18)
        if !(m.offeredReplay && !top && game.statusTime>0) {
            let tips=top ? "拖动瞄准    Shift 精调    滚轮调力    按住 Z 放大    Tab 换目标":"点台面瞄准    方向键精调    右键下拉出杆    Tab 换目标"
            label(gt.pressedShift ? "精调瞄准    Shift + Tab 切回上一颗球":tips,centerX+31,h-22,13,gt.pressedShift ? Ink.lit:Ink.muted,.medium,.center)
        }
        if m.isPractice {
            button("hint",rect(w-242,h-119,101,38),"参考 H","lightbulb",.small,size:14)
            button("undo",rect(w-132,h-119,102,38),"重打 R","arrow.uturn.backward",.small,size:14,enabled:game.canUndo)
            button("restart",rect(w-242,h-72,101,38),"重置","arrow.counterclockwise",.small,size:14)
            button("replay",rect(w-132,h-72,102,38),"回放 V","play.rectangle",.small,size:14,enabled:game.canReplay)
        } else {
            button("target",rect(w-184,h-116,154,39),"换目标  Tab","viewfinder",.small,size:14)
            button("replay",rect(w-184,h-66,154,39),"上一杆回放  V","play.rectangle",.small,size:14,enabled:game.canReplay)
        }
    }
}
