import AppKit

extension Overlay {
    func home() {
        fade(area,[Ink.deep.a(0.994),Ink.deep.a(0.924),Ink.deep.a(0.48),Ink.deep.a(0.01)],
             stops:[0,0.21,0.425,0.73])
        fade(area,[Ink.deep.a(0.52),Ink.deep.a(0.02),Ink.deep.a(0),Ink.deep.a(0.83)],
             vertical:true,stops:[0,0.24,0.7,1])
        let x = max(84,(w-1080)*0.5)
        let y = centerY-206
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
            ("practice","单人练习",pending==nil ? "9 项训练":"\(career.completedDrills.count) / 9","scope"),
            ("ranking","排名赛",game.season.ranking?.done == false ? "对局中":"单局决胜","chart.bar.xaxis"),
            ("road","大师之路",game.season.journey?.done == false ? "对局中":career.worldReady ? "世锦赛":"资格挑战","trophy")
        ]
        let width=356.0
        var rowY = y + 134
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
            label(e.2,rect.maxX-53,rect.midY+1,14,first ? Ink.deep.a(0.75):Ink.muted,.medium,.right,width:133)
            icon(first ? "arrow.right":"chevron.right",V(rect.maxX-26+(hot ? 3:0),rect.midY),first ? 20:15,tint)
            tag(e.0,rect,e.1)
            rowY += first ? 77:61
        }
        let foot=h-60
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
    func lessons() {
        heading("单人练习",trailing:"已完成  \(career.completedDrills.count) / \(Drill.allCases.count)")
        let x=leading,y=head+111
        let left=356.0
        for (i,d) in Drill.allCases.enumerated() {
            let a="pick."+d.rawValue
            let b=rect(x,y+Double(i)*60,left,55)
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
        if trialCache[d]==nil,let s=Coach.plan(in:f,drill:d) {trialCache[d]=Prediction(balls:f.balls,shot:s)}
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
        label(opponent?.name ?? "你",box.minX+66,box.midY,small ? 15:17,color,.medium)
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
    func journey() {
        heading("大师之路",trailing:"世锦赛冠军  \(career.titles)  次")
        let x=leading,y=head+109
        let existing=game.season.journey.flatMap{$0.done ? nil:$0}
        let champ=career.round==5 && career.joined
        let inWorld = existing.map{$0.mode == .world} ?? career.worldReady
        let i=existing?.stage ?? (inWorld ? (champ ? 0:career.round):career.qualified)
        let rivalNow=existing?.rival ?? (inWorld ? Tour.world[i]:Tour.qualifiers[i])
        let rowWidth=494.0
        let total=(career.full ? Tour.complete:Tour.compact)
        label("晋级路线",x,y+15,21,Ink.paper,.semibold)
        label(career.qualified<3 && career.worldReady ? "排名直通":"每轮获胜后保存进度",x+rowWidth,y+15,14,Ink.muted,.regular,.right)
        var offset=y+66
        for idx in 0..<8 {
            if idx==3 {
                stroke(x,offset-21,rowWidth,0)
                label("世界锦标赛",x+1,offset+5,15,Ink.gold,.semibold)
                offset+=44
            }
            let e=idx<3 ? idx:idx-3
            let isCurrent = !champ && idx==(inWorld ? 3+i:i)
            let won = idx<3 ? idx<career.qualified : e<career.round
            let skipped = idx<3 && !won && career.worldReady
            let row=rect(x-5,offset-18,rowWidth+11,49)
            let ty=row.midY
            let stage=idx<3 ? Tour.qualifyingNames[e]:Tour.rounds[e]
            let rival=idx<3 ? Tour.qualifiers[e]:Tour.world[e]
            let color=isCurrent ? Ink.gold : (won ? Ink.paper:Ink.muted)
            if isCurrent {card(row,Ink.gold.a(0.13),8)}
            let symbol=won ? "checkmark.circle.fill":(skipped ? "forward.end":"circle")
            if isCurrent {icon("arrow.right",V(x+18,ty),18,Ink.gold)}
            else {icon(symbol,V(x+18,ty),15,won ? Ink.green:Ink.dim)}
            label(stage,x+44,ty,16,color,.medium,width:121)
            label(rival.name,x+188,ty,16,color,.medium)
            label(rival.style.title,x+293,ty,14,color,.regular)
            label(skipped ? "直通":(idx<3 ? "单局":Tour.format(total[e])),x+rowWidth-11,ty,14,color,.medium,.right)
            offset+=55
        }
        let xx=x+rowWidth+87,width=span-rowWidth-87
        stroke(xx-43,y,0,535)
        label(champ ? "卫冕挑战":(inWorld ? "世锦赛 · \(Tour.rounds[i])":Tour.qualifyingNames[i]),
              xx,y+15,22,Ink.paper,.semibold)
        label(Tour.format(existing?.bestOf ?? (inWorld ? total[i]:1)),xx+width,y+15,15,Ink.muted,.medium,.right)
        rival(rivalNow,xx,y+90,width)
        if let m=existing {
            label("局分  \(m.frames[0]) – \(m.frames[1])     当前比分  \(m.frame.scores[0]) – \(m.frame.scores[1])",xx,y+269,17,Ink.gold,.semibold)
        } else {
            let msg=champ ? "再赢五轮，向下一个世界冠军发起冲击。":(inWorld ? "失利后可从本轮重试。局间和击球后自动保存。":"通过三场挑战，或在排名赛进入前 16 名。")
            label(msg,xx,y+269,15,Ink.muted,.regular,width:width)
        }
        let locked=career.joined && !champ
        label("正赛赛制",xx,y+336,15,Ink.paper,.semibold)
        if locked { label("本届已确定",xx+width,y+336,13,Ink.dim,.medium,.right) }
        for j in 0...1 {
            let box=rect(xx+Double(j)*(width+12)/2,y+362,(width-12)/2,44)
            let chosen=career.full == (j==1)
            button("format.\(j)",box,j==0 ? "快速赛制":"完整长局制",nil,
                   chosen ? .chosen:.secondary,size:15,enabled:!locked || chosen)
        }
        label(total.map(String.init).joined(separator:"  /  ")+"  局，过半获胜",xx,y+437,14,Ink.muted)
        button("journey",rect(xx,y+486,244,55),existing != nil ? "继续比赛":(champ ? "开启新一届":inWorld ? "进入正赛":"开始挑战"),
               "play.fill",.primary,size:18)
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
            label(r.mode.title+" · "+r.label,x+49,cy,16,Ink.muted)
            label(r.rival,x+410,cy,16,Ink.paper,.medium)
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
                let line=y+64+Double(i)*65
                label(item.0,left,line,16,Ink.paper,.medium)
                label(a.attempts>0 ? "\(a.made) / \(a.attempts)":"—",left+col-91,line,16,Ink.muted,.number,.right)
                label(fraction(a.made,a.attempts),left+col,line,17,a.attempts>0 ? Ink.paper:Ink.dim,.number,.right)
                card(rect(left,line+23,col,3),Ink.line,1.5)
                if a.made>0 {
                    card(rect(left,line+23,col*Double(a.made)/Double(a.attempts),3),Ink.gold,1.5)
                }
            }
        }
        stroke(xx-43,y-10,0,507)
        breakdown(x,"进攻",[("全部进攻得分",summary.attack),("中袋命中",summary.middle),("翻袋命中",summary.bank),
                           ("远台得分",summary.long),("清彩阶段进攻得分",summary.clearance)])
        breakdown(xx,"防守与解球",[("未留下简单球",summary.tight),("全部防守中做成斯诺克",summary.hidden),
                                  ("主动藏球中做成斯诺克",summary.cover),("解球未犯规",summary.escape)])
        lines("远台按白球到目标球相距半张台以上统计。中袋和翻袋要把选定的球打进预定袋口，翻袋还要先碰库。各项可能重合。",rect(x,y+382,col,105),15,Ink.muted,6)
        lines("前两项按全部防守计算。第三项只看出杆前决定藏球的防守。做成斯诺克时，至少一颗非目标球挡住了每颗合法目标球的至少一侧极限薄边。",rect(xx,y+317,col,121),15,Ink.muted,6)
        lines("简单球指距离较短、角度合适的直攻机会。防守犯规、进球或结束一局时，前两项均不记成功。",rect(xx,y+429,col,88),15,Ink.muted,6)
        stroke(x,y+535,span,0)
        label("本场电脑选手的实际出杆记录，含所有已打局。没有尝试的项目记为 —。",x,y+567,14,Ink.dim,.medium)
        button("back",rect(w-x-125,y+545,125,41),"返回","arrow.uturn.backward",.link,size:15)
    }
}
