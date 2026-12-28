import AppKit

extension Play {
    var canStudy: Bool {
        guard active?.rival.proID != nil, replay == nil, !placing, !pickBall, pull == nil else {return false}
        return page == .table || page == .paused || page == .frameEnd
    }
    var pendingLesson: Bool { cpu && motion != .ready }
    var studyCount: Int {
        if tactics {return TacticsLesson.examples.count}
        return example?.count ?? ((active?.studies?.count ?? 0)+(pendingLesson ? 1 : 0))
    }
    var primaryID:Int? {
        if tactics {return selectedPro}
        return example == nil ? active?.rival.proID : MaximumLesson.playerID
    }
    var comparePlayers:[Int] {
        guard let id=primaryID else {return []}
        return [id]+[2,7,12,16,5,8].filter{$0 != id}.prefix(5)
    }
    func openTactics() {
        guard page == .players,active==nil else {return}
        tactics=true
        studyFrom = .players
        switchPage(.study)
        selectStudy(0)
    }
    func comparePro(_ id:Int) {
        guard page == .study,comparePlayers.contains(id),let pro=Pro.byID(id),
              let before=study?.planned.before,!before.inHand else {return}
        if id==primaryID {
            compareID=nil
            selectStudy(studyIndex)
            return
        }
        let level=tactics ? 0.84 : (active?.rival.skill ?? primaryID.flatMap(Pro.byID)?.skill ?? 0.84)
        guard let other=TacticsLesson.consider(before,as:pro,skill:level) else {return}
        resetStudyView()
        studyView = .plan
        study=other
        compareID=id
        refresh(false)
    }
    var diagram: StudyStroke? { paceProbe ?? study?.stroke(studyView) }

    func openExample() {
        guard page == .players,active == nil,!preparingExample else {return}
        preparingExample=true
        refresh(false)
        let request=revision
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let shots=MaximumLesson.simulate()
            DispatchQueue.main.async { [weak self] in
                guard let self else {return}
                self.preparingExample=false
                self.refresh(false)
                guard self.page == .players,self.revision==request,self.active==nil,!shots.isEmpty else {return}
                self.example=shots
                self.studyFrom = .players
                self.switchPage(.study)
                self.selectStudy(0)
            }
        }
    }
    func resetStudyView() {
        paceDelta=0;paceProbe=nil;reviewAnimation=nil;showRest=false
    }
    func testPace(_ delta:Int) {
        guard page == .study,let source=study?.stroke(studyView),(-1...1).contains(delta) else {return}
        resetStudyView()
        if delta != 0 {
            var p=source.plan
            p.shot.power=Shot.power(forSpeed:p.shot.speed * (1 + Double(delta)*0.05))
            paceProbe=StudyStroke(source.before,p)
            paceDelta=delta
        }
        refresh(false)
    }
    func rollStudy() {
        guard page == .study,let shown=diagram else {return}
        showRest=false
        reviewTime=0
        if reviewAnimation == nil { reviewAnimation=Physics(balls:shown.before.balls,shot:shown.plan.shot) }
        else {reviewAnimation=nil}
        refresh(false)
    }
    // Review playback is isolated from the match clock, audio, saves and RNG.
    func advanceReview(_ dt:Double) {
        guard reviewAnimation != nil else {return}
        reviewTime+=min(0.1,dt)*1.45
        while reviewTime>=Physics.step {
            reviewAnimation?.tick()
            reviewTime-=Physics.step
            if reviewAnimation?.settled==true {
                reviewAnimation=nil
                showRest=true
                break
            }
        }
        refresh(false)
    }

    func openStudy() {
        guard canStudy else { return }
        studyFrom = page
        switchPage(.study)
        selectStudy(max(0,studyCount-1))
    }
    func selectStudy(_ i: Int) {
        guard page == .study,i>=0,i<max(1,studyCount) else {return}
        resetStudyView()
        let rows=example ?? active?.studies ?? []
        studyIndex=i
        studyView = .plan
        study=nil
        if !tactics {compareID=nil}
        if tactics,let pro=Pro.byID(compareID ?? selectedPro) {
            study=TacticsLesson.consider(TacticsLesson.examples[i].frame,as:pro)
        } else if rows.indices.contains(i),let note=rows[i].stroke.insight {
            let h=rows[i]
            study=MasterStudy(h.frame,note,actual:h.stroke.shot)
            let next=rows.indices.contains(i+1) ? rows[i+1].stroke.insight : (pendingLesson ? insight : nil)
            let expectedScore=rows.indices.contains(i+1) ? rows[i+1].frame.scores : active?.frame.scores
            if h.ruling.points>0 && study?.played?.after.scores == expectedScore {
                study?.response=next?.intended
            }
        } else if let m=active,pendingLesson,let note=insight {
            study=MasterStudy(m.frame,note)
            studiedThisTurn=true
        }
        refresh(false)
    }
    func closeStudy() {
        guard page == .study else {return}
        if pendingLesson { studiedThisTurn=true }
        study=nil
        tactics=false
        compareID=nil
        example=nil
        resetStudyView()
        switchPage(studyFrom)
    }
}

extension Overlay {
    func studyPanel() {
        let g=game,x=centerX-544,y=head
        let demo=g.example != nil
        let situation=g.tactics ? TacticsLesson.examples[g.studyIndex] : nil
        guard let id=g.compareID ?? g.primaryID,
              let pro=Pro.byID(id),let frame=g.study?.planned.before ?? g.active?.frame else {return}
        let lesson=g.study,total=g.studyCount,shown=g.diagram
        let live=g.pendingLesson && g.studyIndex==total-1
        let headline=lesson?.note.shortTitle ?? (live ? "正在读台" : pro.signature)
        let indicator=g.tactics ? "球位   \(g.studyIndex+1) / \(total)" :
            total==0 ? "本局准备" : (demo ? "示范":"对手")+"第 \(g.studyIndex+1) / \(total) 杆"
        fade(area,[Ink.deep.a(0.91),Ink.stage.a(0.93),Ink.deep.a(0.96)],vertical:true)
        headshot(id,V(x+32,y+31),62,ring:Ink.gold)
        let title:String
        if g.tactics { title="攻守推演" }
        else if g.compareID != nil { title="换人推演" }
        else if let rows=g.example { title=MaximumLesson.isMaximum(rows) ? "147 满分示范":"围球示范" }
        else {title="大师思路"}
        label(title,x+81,y+17,28,Ink.paper,.serif)
        label(pro.short+"   ·   "+headline,x+82,y+50,15,Ink.gold,.semibold,width:315)
        let shownFrame = shown?.before ?? frame
        let context = g.studyView == .next ? "推演至下一杆" : "出杆前"
        let demoIndex = g.studyIndex + (g.studyView == .next ? 1 : 0)
        let caption:String
        if let situation {caption=situation.title+"    ·    同档推演"}
        else if g.compareID != nil {caption="沿用原球位    ·    同档推演"}
        else if demo {caption=demoIndex<30 ? "第 \(demoIndex/2+1) 组红黑    ·    模拟球局":"清彩阶段    ·    模拟球局"}
        else {caption="\(g.playerName)   \(shownFrame.scores[0])   –   \(shownFrame.scores[1])   "+pro.short}
        label(caption,centerX,y+19,17,Ink.paper,.semibold,.center,width:350)
        label("\(context)    ·    单杆 \(shownFrame.run) 分    ·    台面 \(shownFrame.remaining) 分",centerX,y+47,14,Ink.muted,.medium,.center)
        button("studyPrev",rect(x+802,y+10,46,42),"","chevron.left",.small,enabled:g.studyIndex>0)
        label(indicator,x+945,y+31,16,Ink.paper,.number,.center,width:170)
        button("studyNext",rect(x+1042,y+10,46,42),"","chevron.right",.small,enabled:g.studyIndex+1<total)
        stroke(x,y+80,1088,0)

        for view in StudyView.allCases {
            let i=view.rawValue
            button("studyView.\(i)",rect(x+Double(i)*137,y+97,129,39),"\(i+1)   "+view.title,nil,
                   g.studyView==view ? .chosen:.secondary,size:15,enabled:lesson?.stroke(view) != nil)
        }
        let box=rect(x+12,y+158,654,327)
        let moving=g.reviewAnimation != nil
        let layout=g.showRest ? shown?.after.balls : shown?.before.balls
        miniTable(box:box,balls:g.reviewAnimation?.balls ?? layout ?? frame.balls,
                  paths:moving || g.showRest ? nil : shown?.paths,large:true)
        let scale=box.width/(2*Table.l)
        func map(_ p:V)->V {mid(box)+V(p.y,p.x)*scale}
        let showReference=g.studyView == .played || g.studyView == .ordinary || g.studyView == .alternative
        var lineKey=""
        if let shown,!moving,g.showRest,g.studyView != .next,shown.ruling.points>0,
           shown.after.winner==nil,!shown.after.tieBreak,let aim=lesson?.note.next,let pocket=aim.pocket,
           let line=Opponent.inspect(aim,in:shown.after) {
            let available=shown.stillOn(aim)
            if available || line.obstruction != nil {
                let start=map(shown.after.balls[0].p),goal=map(shown.after.balls[aim.ball].p)
                let tint=available ? Ink.lit:Ink.warn
                pathLine([start,map(line.contact)],width:1.5,color:tint.a(0.85),dash:[4,4])
                pathLine([goal,map(line.aim)],width:1.5,color:tint.a(0.85),dash:[4,4])
                dot(goal,9,.clear,Ink.lit,1.5)
                dot(map(Table.pockets[pocket]),14,.clear,Ink.lit,1.4)
                lineKey="原定下一杆"
                if !available,let ball=line.obstruction {
                    dot(map(ball.p),12,.clear,Ink.warn,2.6)
                    lineKey="挡路的"+Table.names[ball.value]
                }
            }
        }
        if let shown,!moving,!g.showRest {
            let b=shown.before.balls[shown.plan.ball]
            if b.on {dot(map(b.p),10,.clear,Ink.lit,1.6)}
            if let p=shown.paths.stop {
                dot(map(p),7,Ink.deep.a(0.29),Ink.green,1.9)
                dot(map(p),2,Ink.green)
            }
            if g.studyView == .next,let spare=lesson?.note.insurance {
                let point=map(shown.before.balls[spare.ball].p)
                dot(point,11,.clear,.rgb(0x94d9ff),2.3)
            }
            if showReference,let p=lesson?.planned.paths.stop {
                let c=map(p)
                stroke(c.x-6,c.y,12,0,Ink.paper,1.7)
                stroke(c.x,c.y-6,0,12,Ink.paper,1.7)
            }
        }
        let keyY=y+516
        if !moving && !g.showRest {
            pathLine([V(x+15,keyY),V(x+47,keyY)],width:1.6,color:Ink.paper,dash:[4,3])
            label("白球走位",x+57,keyY,14,Ink.muted)
            pathLine([V(x+179,keyY),V(x+209,keyY)],width:2,color:Ink.lit)
            label("目标球",x+219,keyY,14,Ink.muted)
            dot(V(x+332,keyY),6,Ink.deep,Ink.green,1.6)
            label("白球落点",x+348,keyY,14,Ink.muted)
        } else {
            label(g.paceDelta==0 ? "原杆速" : "试调杆速",x+12,keyY,14,Ink.gold,.medium)
            if !lineKey.isEmpty {
                let tint=lineKey=="原定下一杆" ? Ink.lit : Ink.warn
                dot(V(x+108,keyY),6,Ink.deep,tint,1.6)
                label(lineKey,x+121,keyY,14,tint,.medium)
            }
        }
        if moving || g.showRest {
            label(moving ? "走球演示" : "停球后  ·  "+(shown?.finish ?? ""),x+665,keyY,13,Ink.green,.medium,.right,width:438)
        } else if lesson?.note.insurance != nil && g.studyView == .next {
            dot(V(x+531,keyY),6,.clear,.rgb(0x94d9ff),2)
            label("保险红球",x+547,keyY,14,Ink.paper,.medium)
        } else if shown != nil && showReference {
            label("＋  原计划点",x+655,keyY,14,Ink.paper,.medium,.right)
        } else {
            label("左为开球端，右为黑球端",x+655,keyY,13,Ink.dim,.medium,.right)
        }

        if shown != nil {
            label("试调杆速",x+2,y+558,14,Ink.muted,.medium)
            for j in 0...2 {
                let text=["−5%","原速","+5%"][j]
                button("studyPace.\(j-1)",rect(x+77+Double(j)*74,y+539,68,37),text,nil,g.paceDelta==j-1 ? .chosen:.small,size:14)
            }
            button("studyRest",rect(x+360,y+539,140,37),g.showRest ? "看线路":"看停球位置",
                   g.showRest ? "arrow.triangle.branch":"circle.grid.2x2",.secondary,size:14)
            button("studyRoll",rect(x+510,y+539,166,37),moving ? "结束演示":"走球演示  V",moving ? "stop.fill":"play.fill",.secondary,size:14)
        }
        let side=x+706, inset=side+23
        card(rect(side,y+102,382,470),Ink.panel.a(0.90),15,Ink.line)
        func block(_ top:Double,_ name:String,_ body:String,_ tint:NSColor=Ink.gold) {
            label(name,inset,y+top,14,tint,.semibold)
            lines(body,rect(inset,y+top+15,335,84),15,Ink.paper,4)
        }
        if let lesson,let shown {
            let view=g.studyView
            let shot=shown.plan
            let title:String
            switch view {
            case .plan: title=lesson.note.headline
            case .played: title="实际出杆  ·  "+shot.aimLabel
            case .next: title="衔接  ·  "+shot.aimLabel
            case .alternative: title="备选  ·  "+shot.aimLabel
            case .ordinary: title="同线对照  ·  "+shot.aimLabel
            }
            let preview=g.paceDelta != 0
            label(preview ? "试调  ·  "+shot.aimLabel : title,inset,y+138,21,Ink.paper,.semibold,width:335)
            let speed=String(format:"%.2f m/s",shot.shot.speed)
            let note:String?
            if shot.tactic == .escape {note=shown.report.railsBeforeContact.map{"\($0) 库"}}
            else if shot.tactic == .bank {note="翻袋"}
            else if view == .plan && shot.pocket != nil {note=lesson.note.difficulty.map{ ["常规球","有难度","高难度"][$0] }}
            else {note=nil}
            label([shot.tip,powerText(shot.shot.power),speed,note].compactMap{$0}.joined(separator:"   ·   "),
                  inset,y+176,14,Ink.muted,.medium,width:334)
            stroke(inset,y+201,334,0)
            if view == .ordinary {
                let same=lesson.ordinary?.plan.shot == lesson.note.intended.shot
                block(228,"只考虑进球和避免白球落袋",same ?
                      "这一杆原本就是常规打法。用同样的杆速和击点就有合适的走位，无需增加难度。" :
                      "选同一颗球、同一个袋口，保持瞄准方向不变。用常规杆速和击点打进，再和原计划比较走位。")
            } else if view == .next {
                block(228,"上一杆为什么这样选",lesson.rationale)
            } else {
                block(228,preview ? "原来的思路":"为什么这样选",lesson.rationale)
            }
            if preview {
                let source=lesson.stroke(view)
                block(341,"只改变出杆速度",lesson.comparison(shown,reference:source,includeNext:view != .next))
                block(460,"试调结果",shown.finish+"。这次推演不影响正式球局。",Ink.green)
            } else {
                switch view {
                case .plan:
                    block(341,lesson.next == nil ? "预计落点":"白球走位",lesson.transition)
                    if let situation {block(460,"观察提示",situation.prompt,Ink.green)}
                    else if g.compareID != nil {
                        block(460,"换人推演",shown.finish+"。保持原对手的综合水平，按所选球员的打法重新读台。",Ink.green)
                    } else {
                        block(460,lesson.played == nil ? "观察提示":"本杆实战结果",lesson.result,Ink.green)
                    }
                case .next:
                    block(341,"理想走位后的下一杆",lesson.continuation(shown))
                    block(460,"下一杆推演结果",shown.finish+"。这是按上一杆的计划落点推演的结果。",Ink.green)
                case .alternative,.ordinary:
                    block(341,"与原计划比较",lesson.comparison(shown,reference:lesson.planned))
                    block(460,"推演结果",lesson.comparisonResult(shown),Ink.green)
                case .played:
                    block(341,"出杆后的球位",lesson.comparison(shown,reference:nil))
                    block(460,"本杆实战结果",lesson.result,Ink.green)
                }
            }
            stroke(inset,y+436,334,0)
        } else {
            label(live ? "正在比较路线" : "跟着"+pro.short+"读台",inset,y+143,23,Ink.paper,.semibold,width:333)
            block(199,"球员特点",pro.summary)
            block(330,"出杆前","先想自己会选择哪颗球，再看对手如何安排白球。打开逐杆暂停，轮到对手时会先展示计划。")
            block(454,"出杆后","按 T 回看原计划与实际落点。用左右方向键翻看对手在本局的每一杆。",Ink.green)
        }
        stroke(x,y+590,1088,0)
        if g.tactics {
            label("换球员看同一杆",x+5,y+633,17,Ink.paper,.semibold)
            label("← →   切换球位",x+5,y+657,14,Ink.muted,.medium)
        } else if demo {
            button("studyJump.0",rect(x,y+619,108,46),"开局",nil,.secondary,size:15)
            button("studyJump.30",rect(x+117,y+619,108,46),"看清彩",nil,.secondary,size:15)
        } else {
            let step=g.settings.studyPauses == true
            button("stepStudy",rect(x,y+619,187,46),step ? "逐杆暂停  开":"逐杆暂停  关",
                   step ? "pause.circle.fill":"pause.circle",step ? .chosen:.secondary,size:15)
        }
        if lesson != nil && !frame.inHand {
            let tip=g.tactics ? "固定球位与综合水平     ·     选球员比较打法     ·     1 – 5 查看路线" :
                "换人推演     ·     首位为原球员     ·     ← → 翻杆     ·     1 – 5 查看路线"
            label(tip,x+238,y+606,13,Ink.muted,.medium,width:619)
            for (i,player) in g.comparePlayers.enumerated() {
                guard let other=Pro.byID(player) else {continue}
                button("compare.\(player)",rect(x+236+Double(i)*104,y+622,98,41),other.short,nil,
                       id==player ? .chosen:.secondary,size:14)
            }
        } else {
            label("← →  逐杆翻看     1 – 5  查看路线     ·     电脑模拟思路",x+250,y+642,14,Ink.muted,.medium,width:560)
        }
        let back=(demo || g.tactics) ? "返回球员库" : g.studyFrom == .frameEnd ? "返回局末" : (g.studyFrom == .paused ? "返回暂停" :
                   (live && g.motion == .opponent ? "看他出杆" : "回到球台"))
        button("studyBack",rect(x+875,y+617,213,50),back+"    T","play.fill",.primary,size:17)
    }
}
