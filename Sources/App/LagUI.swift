import AppKit

extension Play {
    /// A completed lag and the choice of who breaks are separate checkpoints.
    /// A save made during the animation resumes on the same, settled result.
    func prepareLag(_ m:Match)->Bool {
        guard m.mode == .circuit, m.frame.special == .shootout, m.frame.winner == nil,
              let clock=m.clock, m.pending == nil else {return false}
        if m.frame.blueDecider {
            guard let winner=m.lagWinner,m.blueStarter==nil,m.frame.blueAttempts == [0,0] else {return false}
            if winner==0 {switchPage(.decision);return true}
            // Some players prefer knowing whether they need to score.
            let first=m.rival.style == .safety ? 0:1
            if m.frame.chooseBlue(first) {m.blueStarter=first;journal.save()}
            return false
        }
        guard m.lagWinner==nil,!clock.started,m.shotSerial==0,m.frame.scores == [0,0] else {return false}
        lagTime=m.contest?.duration ?? 0
        lagPower=m.contest?.powers[0] ?? OpeningLag.suggestedPower
        switchPage(.lag)
        return true
    }

    func selectBlue(_ side:Int) {
        guard page == .decision,let m=active,m.lagWinner==0,m.blueStarter==nil,
              m.frame.chooseBlue(side) else {return}
        m.blueStarter=side
        turn();remember()
    }

    var lagBalls:[Ball] {
        // The Metal palette is indexed by instance. Keep all slots present
        // and use yellow to distinguish the opponent's white during the lag.
        var balls=Table.rack()
        let points=active?.contest?.positions(at:lagTime) ?? OpeningLag.starts
        for id in balls.indices {balls[id].on=false}
        balls[0]=Ball(0,points[0])
        balls[16]=Ball(16,points[1])
        return balls
    }

    func tickLag(_ dt:Double) {
        guard page == .lag,let lag=active?.contest,lagTime<lag.duration,dt>0 else {return}
        let old=lagTime
        // Both lanes share one playback speed. Race timing and the shot
        // clock start only after the real break-off.
        lagTime=min(lag.duration,lagTime+dt*max(1,lag.duration/3.8))
        if settings.soundLevel>0 {
            let step=OpeningLag.sampleStep
            let begin=max(1,Int(old/step)+1)
            var strongest:Impact?
            for (lane,points) in lag.paths.enumerated() {
                let end=min(points.count-2,Int(lagTime/step))
                guard begin<=end else {continue}
                for i in begin...end {
                    let dy=points[i].y-points[i-1].y
                    guard dy*(points[i+1].y-points[i].y)<0 else {continue}
                    let speed=abs(points[i-1].y-points[max(0,i-2)].y)/step
                    if speed > (strongest?.speed ?? 0) {
                        strongest=Impact(kind:.rail,id:lane==0 ? 0:16,other:dy>0 ? 3:0,
                                         speed:speed,position:points[i])
                    }
                }
            }
            if let strongest {audio.impact(strongest)}
        }
        if lagTime>=lag.duration {switchPage(.lag)} else {refresh()}
    }

    fileprivate func playLag(automatic:Bool) {
        guard page == .lag,let m=active,m.lagWinner==nil,m.contest?.winner==nil,
              lagTime >= (m.contest?.duration ?? 0) else {return}
        let attempt=(m.contest?.attempt ?? 0)+1
        let lag=OpeningLag(seed:m.seed,skill:m.rival.skill,power:automatic ? nil:lagPower,attempt:attempt)
        m.contest=lag
        lagTime=automatic ? lag.duration:0
        if !automatic {audio.strike(Shot(power:lagPower))}
        switchPage(.lag)
        journal.save()
    }

    fileprivate func startAfterLag(_ first:Int) {
        guard page == .lag,let m=active,m.lagWinner==nil,let lag=m.contest,
              lagTime>=lag.duration,let winner=lag.winner,(0...1).contains(first) else {return}
        m.lagWinner=winner
        m.frame=Frame(first:first,seed:m.sequence,special:.shootout)
        turn();remember()
    }
}

extension Overlay {
    var lagPowerBox:NSRect {rect(centerX-329,h-81,411,42)}

    private var lagReady:Bool {
        guard game.page == .lag,let m=game.active,m.lagWinner==nil else {return false}
        return m.contest?.winner==nil && game.lagTime >= (m.contest?.duration ?? 0)
    }

    func adjustLag(_ p:V) {
        guard lagReady,p.x.isFinite else {return}
        let box=lagPowerBox
        let fraction:Double=clamp((p.x-Double(box.minX))/Double(box.width),0,1)
        game.lagPower=(1000*fraction).rounded()/1000
        game.refresh(false)
    }

    func lagAction(_ id:String) {
        let g=game
        if id=="blue.0" || id=="blue.1" {g.selectBlue(id=="blue.0" ? 0:1);return}
        guard g.page == .lag,let m=g.active else {return}
        switch id {
        case "lag.back":g.exit();g.openTour()
        case "lag.play","lag.auto":g.playLag(automatic:id=="lag.auto")
        case "lag.skip":
            guard let lag=m.contest,g.lagTime<lag.duration else {return}
            g.lagTime=lag.duration;g.switchPage(.lag)
        case "lag.0","lag.1":
            if m.contest?.winner==0 {g.startAfterLag(id=="lag.0" ? 0:1)}
        case "lag.start":
            // Let the opponent break to retain the first chance at a long red.
            if m.contest?.winner==1 {g.startAfterLag(0)}
        default:break
        }
    }

    func lagKey(_ code:UInt16)->Bool {
        guard game.page == .lag,let m=game.active else {return false}
        if code==53 {lagAction("lag.back");return true}
        if lagReady {
            if code==123 || code==124 {
                keyboard=""
                let n=Int((game.lagPower*1000).rounded())+(code==123 ? -1:1)
                game.lagPower=Double(clamp(n,0,1000))/1000
                game.refresh(false)
                return true
            }
            if code==0 {lagAction("lag.auto");return true}
        }
        guard code==36 || code==76 || code==49 else {return false}
        if !keyboard.isEmpty {lagAction(keyboard)}
        else if lagReady {lagAction("lag.play")}
        else if let lag=m.contest {
            lagAction(game.lagTime<lag.duration ? "lag.skip":lag.winner==0 ? "lag.0":"lag.start")
        }
        return true
    }

    func lagPanel() {
        guard let m=game.active else {return}
        let cx=centerX,lag=m.contest
        let finished=lag.map { game.lagTime >= $0.duration } ?? false
        let lens=game.lens(w/h)
        func screen(_ p:V)->V? {lens.project(xyz(p,Table.r)).map{$0*V(w,h)}}
        fade(rect(0,0,w,126),[Ink.deep.a(0.90),Ink.deep.a(0)],vertical:true)
        fade(rect(0,h-155,w,155),[Ink.deep.a(0),Ink.deep.a(0.94)],vertical:true)
        button("lag.back",rect(36,31,150,42),"保存并返回","chevron.left",.small,size:15)
        label("开球后开始计时",w-39,53,15,Ink.muted,.medium,.right)

        card(rect(cx-343,16,686,74),Ink.deep.a(0.93),12,Ink.line)
        label("单局限时赛",cx,37,13,Ink.gold,.medium,.center,spacing:1)
        label("比球争先",cx,63,21,Ink.paper,.semibold,.center,spacing:1)
        for side in 0...1 {
            let sign=side==0 ? -1.0:1.0
            let x=cx+sign*210
            stroke(cx+sign*96,31,0,44,Ink.line)
            let tint=Ink.balls[side==0 ? 0:2]
            orb(V(x-94,51),10,tint)
            label(side==0 ? game.playerName:m.rival.name,x-71,40,16,Ink.paper,.semibold,width:173)
            let value:String
            if let lag,finished {
                value=lag.legal[side] ? String(format:"距底库 %.2f 厘米",lag.distances[side]*100):"未碰顶库"
            } else {value=side==0 ? "白球  ·  上方":"黄球  ·  下方"}
            label(value,x-71,65,14,finished && lag?.winner==side ? Ink.green:Ink.muted,.medium,width:174)
            if let start=screen(OpeningLag.starts[side]),lag==nil,game.showGuide {
                let arrow=start+V(111,0)
                pathLine([start+V(19,0),arrow],width:1.6,color:tint.a(0.7),dash:[6,5])
                pathLine([arrow+V(-8,-5),arrow,arrow+V(-8,5)],width:1.7,color:tint)
            }
        }
        if let left=screen(V(0,-Table.l)),let right=screen(V(0,Table.l)) {
            let labels:[(Double,String)]=[(max(38,left.x-70),"底库"),(min(w-38,right.x+70),"顶库")]
            for (x,text) in labels {
                card(rect(x-29,left.y-17,58,34),Ink.deep.a(0.78),7,Ink.line)
                label(text,x,left.y,14,Ink.paper,.medium,.center)
            }
        }
        let y=h-60
        if lagReady {
            let tip=lag==nil ? "两球同时出发，碰右侧顶库后折返。停得更靠近左侧底库的一方选先手。":"两球太接近，重新比球。可微调力度，也可自动比球。"
            label(tip,cx,h-123,16,Ink.paper,.medium,.center)
            card(rect(cx-505,h-101,1010,82),Ink.deep.a(0.95),14,Ink.line)
            label("力度",cx-477,y,16,Ink.muted,.medium)
            label(String(format:"%.1f%%",game.lagPower*100),cx-354,y,20,Ink.gold,.number,.right)
            let box=lagPowerBox
            let filled=Double(box.width)*game.lagPower
            card(rect(box.minX,y-10,box.width,7),Ink.muted.a(0.26),3.5)
            if filled>0 {card(rect(box.minX,y-10,filled,7),Ink.gold,3.5)}
            for step in 1..<10 {
                let x=Double(box.minX)+Double(box.width)*Double(step)/10
                stroke(x,y-10,0,7,Ink.deep.a(0.5))
            }
            dot(V(box.minX+filled,y-6.5),8,Ink.paper,Ink.deep.a(0.35))
            label("拖动力度条    ·    ←  →  微调 0.1%",box.midX,y+14,13,Ink.muted,.medium,.center)
            tag("lag.power",box,"比球力度",false)
            button("lag.auto",rect(cx+116,y-23,150,46),"自动比球  A",nil,.secondary)
            button("lag.play",rect(cx+281,y-23,196,46),"比球    空格","arrow.right",.primary)
        } else if let lag,finished {
            card(rect(cx-406,h-103,812,86),Ink.deep.a(0.95),14,Ink.line)
            let human=lag.winner==0
            label(human ? "你赢得争先":"对手赢得争先",cx-376,y-13,20,Ink.gold,.semibold)
            label(human ? "请选择开球顺序。平分加赛时可再选先手。":"对手选择让你开球。",cx-376,y+15,14,Ink.muted,.medium)
            if human {
                button("lag.0",rect(cx+12,y-23,170,46),"我开球",nil,.primary)
                button("lag.1",rect(cx+196,y-23,180,46),"对手开球")
            } else {
                button("lag.start",rect(cx+161,y-23,215,46),"进入比赛","arrow.right",.primary)
            }
        } else {
            card(rect(cx-275,h-96,550,72),Ink.deep.a(0.93),12,Ink.line)
            label("比球中，等待两颗球停稳",cx-243,y,17,Ink.paper,.medium)
            button("lag.skip",rect(cx+71,y-21,182,42),"查看结果    空格",nil,.secondary,size:15)
        }
    }
}
