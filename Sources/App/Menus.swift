import AppKit

extension Overlay {
    func home() {
        fade(area,[Ink.deep.a(0.994),Ink.deep.a(0.924),Ink.deep.a(0.48),Ink.deep.a(0.01)],
             stops:[0,0.21,0.425,0.73])
        fade(area,[Ink.deep.a(0.52),Ink.deep.a(0.02),Ink.deep.a(0),Ink.deep.a(0.83)],
             vertical:true,stops:[0,0.24,0.7,1])
        let x = max(84,(w-1080)*0.5)
        let y = centerY-237
        button("help",rect(w-272,37,123,39),"操作指南","keyboard",.link,size:15)
        button("settings",rect(w-142,37,94,39),"设置","gearshape",.link,size:15)
        label("巅峰斯诺克",x-5,y,65,Ink.paper,.serif,spacing:2)
        emblem(V(x+15,y+63),0.9)
        label("BAIZE",x+46,y+64,24,Ink.gold,.brand,spacing:5.8)
        stroke(x+169,y+56,0,17,Ink.gold.a(0.51))
        label("SNOOKER",x+190,y+63,15,Ink.gold,.smallcaps,spacing:5)
        let pending=game.season.resumable
        var entries:[(String,String,String,String)]=[]
        if let m=pending {entries.append(("resume","继续对局",m.label,"play.fill"))}
        entries += [
            ("tour","职业赛季",game.season.circuit?.event.title ?? "2026 / 27 · 开启生涯","calendar"),
            ("practice","单人练习",pending==nil ? "\(Drill.allCases.count) 项训练":"\(career.completedDrills.count) / \(Drill.allCases.count)","scope"),
            ("ranking","排名赛",game.season.ranking?.done == false ? "对局中":"单局决胜","chart.bar.xaxis"),
            ("road","大师之路",game.season.journey?.done == false ? "对局中":career.worldReady ? "世锦赛":"世锦赛 · 2026","trophy"),
            ("players","名将约战",game.season.exhibition?.done == false ? "对局中":"32 人球员库","person.2.fill")
        ]
        let width=382.0
        var rowY = y + (pending==nil ? 134:112)
        for (i,e) in entries.enumerated() {
            let hot=hover==e.0 || keyboard==e.0
            let first=i==0
            let rect=rect(x-2,rowY,width,first ? 64:59)
            let tint=first ? Ink.deep:(hot ? Ink.gold:Ink.paper)
            if first {
                card(rect,hot ? Ink.lit:Ink.gold,9)
            } else {
                if hot {card(rect,Ink.paper.a(0.075),8)}
                if i>1 {stroke(x+11,rowY-1,width-19,0,Ink.line)}
            }
            icon(e.3,V(rect.minX+31,rect.midY),20,tint)
            label(e.1,rect.minX+59,rect.midY,20,tint,.semibold)
            label(e.2,rect.maxX-53,rect.midY+1,14,first ? Ink.deep.a(0.75):Ink.muted,.medium,.right,width:151)
            icon(first ? "arrow.right":"chevron.right",V(rect.maxX-26+(hot ? 3:0),rect.midY),first ? 20:15,tint)
            tag(e.0,rect,e.1)
            rowY += first ? 72:60
        }
        let foot=h-60
        if let circuit=game.season.circuit {
            let rank=(circuit.rankings().firstIndex(where:{$0.id==0}) ?? 32)+1
            let box=rect(x-11,foot-23,270,46)
            if hover=="tour.me" {card(box,Ink.paper.a(0.08),7)}
            label("单季榜",x,foot,14,Ink.muted,.medium)
            label("#\(rank)",x+59,foot-1,19,Ink.paper,.number)
            stroke(x+111,foot-8,0,16,Ink.line)
            label("余额",x+127,foot,14,Ink.muted,.medium)
            label(sterling(circuit.wallet),x+165,foot,15,Ink.paper,.number,width:86)
            tag("tour.me",box,"查看我的赛季")
            button("history",rect(x+268,foot-23,107,46),"生涯记录","clock",.link,size:14)
        } else {
            let b=rect(x-13,foot-23,349,46)
            if hover=="history" {card(b,Ink.paper.a(0.08),7)}
            label("本地排名",x,foot,14,Ink.muted,.medium)
            label("#\(career.rank)",x+72,foot-1,19,Ink.paper,.number)
            stroke(x+123,foot-8,0,16,Ink.line)
            label("\(career.rating) 积分",x+145,foot,15,Ink.paper,.medium)
            stroke(x+227,foot-8,0,16,Ink.line)
            label("生涯记录",x+250,foot,14,Ink.gold,.semibold)
            icon("chevron.right",V(x+321,foot),12,Ink.gold)
            tag("history",b,"生涯记录")
        }
    }
    func lessons() {
        heading("单人练习",trailing:"已完成  \(career.completedDrills.count) / \(Drill.allCases.count)")
        let x=leading,y=head+111
        let left=356.0, step=540.0/Double(Drill.allCases.count)
        for (i,d) in Drill.allCases.enumerated() {
            let a="pick."+d.rawValue
            let b=rect(x,y+Double(i)*step,left,step-5)
            let selected=d == game.selectedDrill
            let color=selected ? Ink.gold:Ink.paper
            if selected || hover==a {card(b,selected ? Ink.gold.a(0.124):Ink.paper.a(0.061),8)}
            if career.completedDrills.contains(d.rawValue) {
                icon("checkmark.circle.fill",V(b.minX+27,b.midY),18,Ink.green)
            } else {
                label(String(format:"%02d",i+1),b.minX+27,b.midY,14,selected ? color:Ink.dim,.number,.center)
            }
            label(d.title,b.minX+58,b.midY,18,color,selected ? .semibold:.medium)
            if let current=(game.season.practice?.drill==d ? game.season.practice:game.season.practiceShelf[d.rawValue]),current.drill == d && current.drillShots>0 && current.lastGrade==nil {
                label("进行中",b.maxX-45,b.midY,13,Ink.muted,.medium,.right)
            }
            if selected {icon("chevron.right",V(b.maxX-20,b.midY),14,Ink.gold)}
            tag(a,b,d.title)
        }
        stroke(x+left+31,y,0,535)
        let xx=x+left+78, ww=span-left-78
        let d=game.selectedDrill
        label(d.title,xx,y+24,27,Ink.paper,.semibold)
        if let tries=career.attempts[d.rawValue] { label("已练 \(tries) 次",w-x,y+25,14,Ink.muted,.regular,.right) }
        label(d.objective,xx,y+67,16,Ink.muted,.medium,width:ww)
        let f=d.layout()
        if trialCache[d]==nil,let s=Coach.plan(in:f,drill:d) {trialCache[d]=Prediction(balls:f.balls,shot:s,extendedKick:d == .multiRail)}
        let map=rect(xx+4,y+106,ww-8,276)
        miniTable(box:map,balls:f.balls,paths:trialCache[d],large:true)
        lines(d.tip,rect(xx,y+409,ww,60),15,Ink.muted)
        let saved = game.season.practice?.drill==d ? game.season.practice:game.season.practiceShelf[d.rawValue]
        let suspended=saved?.lastGrade==nil && (saved?.drillShots ?? 0)>0
        button("train",rect(xx,y+479,233,54),suspended ? "继续练习":"开始练习","play.fill",.primary,size:18)
        label("按 H 查看参考杆法",w-x,y+506,14,Ink.muted,.medium,.right)
    }
    func rival(_ rival:Rival,_ x:Double,_ y:Double,_ width:Double) {
        label(rival.name,x,y,40,Ink.paper,.serif)
        label(rival.style.title,x,y+57,19,Ink.gold,.semibold)
        label(rival.level,x+width,y+56,14,Ink.muted,.medium,.right)
        lines(rival.style.read,rect(x,y+91,width,79),16,Ink.muted)
    }
    func rankLobby() {
        heading("排名赛",trailing:"单局决胜  ·  15 颗红球")
        let x=leading,y=head+124
        let running=game.season.ranking.flatMap{$0.done ? nil:$0}
        let comp=running?.rival ?? career.opponent
        let width=451.0
        label(running?.label ?? Tour.stage(.ranking,career.played),x,y+15,23,Ink.paper,.semibold)
        label(running != nil ? "对局中":"第 \(career.played+1) 站",x+width,y+15,15,Ink.muted,.regular,.right)
        stroke(x,y+54,width,0)
        rival(comp,x,y+117,width)
        if let m=running {
            label("当前比分",x,y+308,16,Ink.muted)
            label("\(m.frame.scores[0])  –  \(m.frame.scores[1])",x+width,y+307,27,Ink.paper,.number,.right)
        } else {
            label("赛后积分",x,y+308,16,Ink.muted)
            label("胜  "+signed(career.change(against:comp,win:true)),x+width-132,y+307,18,Ink.green,.semibold,.right)
            label("负  "+signed(career.change(against:comp,win:false)),x+width,y+307,18,Ink.warn,.semibold,.right)
        }
        stroke(x,y+348,width,0)
        lines("按本地积分匹配电脑对手。进入前 16 名，即可直接参加世锦赛正赛。",rect(x,y+377,width,83),15)
        button("compete",rect(x,y+462,238,55),running==nil ? "开始排名赛":"继续排名赛","play.fill",.primary,size:18)
        button("history",rect(x+272,y+466,143,47),"生涯记录","clock.arrow.circlepath",.link)
        let x2=x+543,ww=span-543
        label("本地排名",x2,y+15,21,Ink.paper,.semibold)
        button("standings",rect(w-x-111,y-7,119,42),"全部排名","list.number",.link,size:14)
        let low=clamp(career.rank-5,0,23)
        for j in 0..<9 {
            ladderRow(low+j,rect(x2,y+61+Double(j)*51,ww,49))
        }
    }
    func ladderRow(_ id:Int,_ box:NSRect,small:Bool=false) {
        let you=(id+1)==career.rank
        let list=Array(Tour.ladder.reversed())
        let opponent=you ? nil : list[id-(id>=career.rank ? 1:0)]
        let color=you ? Ink.gold:Ink.paper
        if you {card(box,Ink.gold.a(0.13),6)}
        if id==15 {stroke(box.minX,box.maxY-0.5,box.width,0,Ink.gold.a(0.42))}
        label("\(id+1)",box.minX+29,box.midY,small ? 14:16,you ? color:Ink.dim,.number,.center)
        label(opponent?.name ?? game.playerName,box.minX+66,box.midY,small ? 15:17,color,.medium,width:box.width*0.53-76)
        label(opponent?.style.title ?? "本地球手",box.minX+box.width*0.53,box.midY,small ? 13:14,you ? color:Ink.dim)
        label("\(opponent?.rating ?? career.rating)",box.maxX-19,box.midY,small ? 15:17,color,.number,.right)
    }
    func standings() {
        heading("本地排名",trailing:"前 16 名直通世锦赛")
        let x=leading,y=head+103,width=(span-64)/2
        for i in 0..<32 {
            ladderRow(i,rect(x+Double(i/16)*(width+64),y+Double(i%16)*35,width,34),small:true)
        }
    }
    func history() {
        heading("生涯记录",trailing:"本地球手  ·  第 \(career.rank) 名")
        let x=leading,y=head+128
        let cells=[("排名赛胜负","\(career.rankedWins) 胜  \(career.rankedLosses) 负"),
                   ("排名赛胜率",fraction(career.rankedWins,career.played)),
                   ("最佳连胜","\(career.bestStreak)"),("最高单杆","\(career.high)"),
                   ("单杆破百","\(career.centuries)"),("世锦赛冠军","\(career.titles)")]
        for (i,item) in cells.enumerated() {
            let a=x+Double(i)*span/6
            label(item.0,a,y,15,Ink.muted)
            label(item.1,a,y+47,25,Ink.paper,.number,width:span/6-13)
        }
        stroke(x,y+100,span,0)
        label("最近完成的比赛",x,y+142,20,Ink.paper,.semibold)
        if !career.recent.isEmpty {label("点选一场查看对手表现",x+182,y+142,14,Ink.dim,.medium)}
        label("局分",x+640,y+142,14,Ink.muted,.medium,.center)
        label("最高单杆",x+813,y+142,14,Ink.muted,.medium,.center)
        label("积分变化",x+span-7,y+142,14,Ink.muted,.medium,.right)
        if career.recent.isEmpty {
            label("完成第一场排名赛或大师挑战后，这里会留下你的战绩。",centerX,y+301,17,Ink.muted,.regular,.center)
            button("ranking",rect(centerX-110,y+358,220,51),"进入排名赛","arrow.right",.primary)
        }
        for (i,r) in career.recent.prefix(8).enumerated() {
            let cy=y+192+Double(i)*46
            if r.report != nil {
                let box=rect(x-10,cy-21,span+22,42)
                let key="report.\(i)"
                if keyboard==key || hover==key {card(box,Ink.paper.a(0.09),5)}
                tag(key,box,"查看"+r.rival+"的表现")
                icon("chevron.right",V(x+span+22,cy),14,Ink.dim)
            }
            let win=r.frames[0]>r.frames[1]
            label(win ? "胜":"负",x,cy,17,win ? Ink.green:Ink.warn,.semibold)
            label(r.mode == .exhibition ? r.label:r.mode.title+" · "+r.label,x+49,cy,16,Ink.muted)
            label(r.rival,x+410,cy,16,Ink.paper,.medium,width:187)
            label("\(r.frames[0]) – \(r.frames[1])",x+640,cy,16,Ink.paper,.number,.center)
            label("\(r.highest)",x+813,cy,16,Ink.paper,.number,.center)
            label(r.mode == .ranking ? signed(r.delta):"—",x+span-7,cy,16,r.delta>0 ? Ink.green:Ink.muted,.number,.right)
        }
    }
}

extension Overlay {
    func matchReport() {
        let r=game.reportRecord
        let rival=r?.rival ?? game.active?.rival.name ?? ""
        let event=r?.label ?? game.active?.label ?? ""
        let summary=r?.report ?? game.active?.report ?? MatchReport()
        heading("对手表现",trailing:event+"    ·    "+rival)
        let x=leading,y=head+127
        let col=(span-86)/2
        let xx=x+col+86
        func breakdown(_ left:Double,_ name:String,_ values:[(String,Outcome)]) {
            label(name,left,y,21,Ink.gold,.semibold)
            label("成功 / 尝试",left+col-91,y,14,Ink.muted,.medium,.right)
            label("占比",left+col,y,14,Ink.muted,.medium,.right)
            for (i,item) in values.enumerated() {
                let a=item.1
                let line=y+52+Double(i)*51
                label(item.0,left,line,16,Ink.paper,.medium)
                label(a.attempts>0 ? "\(a.made) / \(a.attempts)":"—",left+col-91,line,16,Ink.muted,.number,.right)
                label(fraction(a.made,a.attempts),left+col,line,17,a.attempts>0 ? Ink.paper:Ink.dim,.number,.right)
                card(rect(left,line+23,col,3),Ink.line,1.5)
                if a.made>0 {
                    card(rect(left,line+23,col*Double(a.made)/Double(a.attempts),3),Ink.gold,1.5)
                }
            }
        }
        stroke(xx-43,y-10,0,328)
        breakdown(x,"进攻",[("全部进攻得分",summary.attack),("中袋命中",summary.middle),("翻袋命中",summary.bank),
                           ("远台得分",summary.long),("清彩阶段进攻得分",summary.clearance)])
        breakdown(xx,"防守与解球",[("未留下简单球",summary.tight),("全部防守中做成斯诺克",summary.hidden),
                                  ("主动藏球中做成斯诺克",summary.cover),("解球未犯规",summary.escape)])
        lines("远台指白球到目标球相距半张台以上。中袋、翻袋看指定球和目标袋，翻袋还须先碰库。",rect(x,y+290,col,52),14,Ink.muted,4)
        lines("前两项按全部防守计算。即使还能直碰，只要每颗目标球至少有一侧极薄边被非目标球挡住，也算斯诺克。",rect(xx,y+245,col,83),14,Ink.muted,4)
        stroke(x,y+349,span,0)
        label("完全被挡时的解球",x,y+383,20,Ink.gold,.semibold)
        let columns=[x+span*0.40,x+span*0.70,x+span]
        for (i,title) in ["首杆解出","首杆解出后没漏简单球","复位后解出"].enumerated() {
            label(title,columns[i],y+383,15,Ink.muted,.medium,.right)
        }
        let players=[summary.humanEscapes ?? EscapeRecord(),summary.rivalEscapes ?? EscapeRecord()]
        for (i,record) in players.enumerated() {
            let row=y+426+Double(i)*39
            label(i==0 ? game.playerName:rival,x,row,16,Ink.paper,.medium,width:218)
            for (j,item) in [record.first,record.contained,record.repeatShot].enumerated() {
                let value=item.attempts==0 ? "—":"\(item.made) / \(item.attempts)    "+fraction(item.made,item.attempts)
                label(value,columns[j],row,16,item.attempts==0 ? Ink.dim:Ink.paper,.number,.right)
            }
        }
        label("仅计完全不能直碰的球位，排除手中球和自由球。合法解到才算解出，复位后的每次尝试单列。",x,y+507,14,Ink.muted,.medium)
        stroke(x,y+535,span,0)
        label("上方为对手本场表现，下方对比双方解球。没有记录的项目显示为 —。",x,y+567,14,Ink.dim,.medium)
        button("back",rect(w-x-125,y+545,125,41),"返回","arrow.uturn.backward",.link,size:15)
    }
}
