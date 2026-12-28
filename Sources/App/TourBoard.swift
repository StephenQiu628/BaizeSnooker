import AppKit

func sterling(_ pounds:Int)->String {
    "£"+pounds.formatted(.number.locale(Locale(identifier:"en_GB")))
}

extension Overlay {
    func tourName(_ id:Int,short:Bool=false)->String {
        if id==0 {return game.playerName}
        guard let pro=Pro.byID(id) else {return "待定"}
        return short ? pro.short:pro.name
    }
    func tourHub() {
        guard let c=game.season.circuit else {return}
        let v=game.tour,x=leading,y=head-7
        let right=w-x
        shadeMenu()
        fade(area,[Ink.deep.a(0.10),Ink.deep.a(0.23),Ink.deep.a(0.58)])
        button("tour.back",rect(x,y+3,38,38),"","chevron.left",.small)
        label("职业赛季",x+56,y+18,34,Ink.paper,.serif)
        let year="\(v.year) / \(String(format:"%02d",(v.year+1)%100))"
        button("tour.year.\(v.year-1)",rect(x+219,y+5,31,33),"","chevron.left",.link,size:14,enabled:v.year>c.firstYear)
        label(year,x+306,y+20,18,Ink.gold,.number,.center)
        button("tour.year.\(v.year+1)",rect(x+361,y+5,31,33),"","chevron.right",.link,size:14,enabled:v.year<c.year)
        if v.observing {
            button("tour.back.end",rect(right-143,y,143,44),"返回比赛","arrow.uturn.left",.secondary)
        } else {
            label("可用奖金",right-189,y+6,13,Ink.dim,.medium,.right)
            label(sterling(c.wallet),right-189,y+31,19,Ink.lit,.number,.right,width:170)
            button("tour.room",rect(right-161,y,161,44),"私人球杆室","cabinet",.chosen)
        }
        let list=c.rankings(year:v.year)
        let me=list.firstIndex(where:{$0.id==0}) ?? 0
        let player=list[me]
        let bar=y+94
        for tab in TourTab.allCases {
            let box=rect(x+Double(tab.rawValue)*132,bar-25,120,48)
            let key="tour.tab.\(tab.rawValue)",selected=v.tab==tab
            if hover==key {card(box,Ink.paper.a(0.055),7)}
            label(tab.title,box.midX,bar-2,17,selected ? Ink.lit:Ink.muted,selected ? .semibold:.medium,.center)
            if selected {card(rect(box.minX,bar+24,box.width,2.6),Ink.gold,1.2)}
            tag(key,box,tab.title)
        }
        stroke(x,bar+25,span,0)
        let stats=[("单季排名","#\(me+1)"),("破百","\(player.centuries)"),("最高","\(player.high)"),("冠军","\(player.titles)")]
        for (idx,s) in stats.enumerated() {
            let edge=right-Double(3-idx)*119
            label(s.0,edge-45,bar-1,14,Ink.muted,.medium,.right)
            label(s.1,edge,bar-2,18,Ink.paper,.number,.right,width:44)
        }
        let base=y+143
        switch v.tab {
        case .calendar:tourCalendar(c,x,base)
        case .draw:tourDraw(c,x,base)
        case .leaders:tourLeaders(c,x,base)
        case .honours:tourHonours(c,x,base)
        }
        if let id=v.profile {tourProfile(c,id)}
        if v.confirming {confirmPass(c)}
    }

    private func confirmPass(_ c:CareerCircuit) {
        zones.removeAll(keepingCapacity:true)
        let x=centerX,y=centerY
        card(area,Ink.deep.a(0.77))
        card(rect(x-265,y-144,530,288),Ink.stage,17,Ink.gold.a(0.36))
        label("退出"+c.event.title+"？",x,y-85,25,Ink.paper,.semibold,.center,width:470)
        let payout=c.stage==0 ? "首轮退赛没有名次奖金。":"按已晋级的轮次结算名次奖金。"
        label(payout,x,y-27,16,Ink.gold,.semibold,.center)
        label("对手将直接晋级，其余场次自动打完。本站无法重赛。",x,y+9,15,Ink.muted,.medium,.center)
        button("tour.back",rect(x-222,y+55,211,50),"保留资格",nil,.primary)
        button("tour.pass",rect(x+11,y+55,211,50),"确认退赛",nil,.destructive)
    }

    private func tourCalendar(_ c:CareerCircuit,_ x:Double,_ y:Double) {
        let v=game.tour,calendar=CareerCircuit.calendar
        let left=372.0
        let list=c.results.filter{$0.year==v.year}
        label("全年赛程",x+12,y+12,15,Ink.paper,.semibold)
        label("\(list.count) / \(calendar.count) 站结束",x+left-9,y+12,14,Ink.dim,.medium,.right)
        let step=490/Double(calendar.count)
        for (i,e) in calendar.enumerated() {
            let key="tour.event.\(i)",selected=i==v.event
            let box=rect(x,y+35+Double(i)*step,left,step-2.5)
            let current=v.year==c.year && i==c.eventIndex && !c.finished
            let result=list.first{$0.eventIndex==i}
            let color=selected ? Ink.lit:current ? Ink.green:result != nil ? Ink.muted:Ink.paper
            if selected || hover==key {
                card(box,selected ? Ink.gold.a(0.13):Ink.paper.a(0.065),7,selected ? Ink.gold.a(0.38):nil)
            }
            let cy=box.midY
            label("\(e.month) 月",x+51,cy,14,selected ? Ink.gold:Ink.dim,.number,.right)
            if e.rule == .golden {orb(V(x+74,cy),6.5,Ink.balls[8])}
            else if e.rule == .shootOut {icon("timer",V(x+74,cy),15,Ink.green)}
            else if ["uk","masters","world"].contains(e.id) {icon("trophy.fill",V(x+74,cy),14,Ink.gold)}
            else {dot(V(x+74,cy),3,current ? Ink.green:Ink.dim.a(0.44))}
            label(e.title,x+94,cy,16,color,selected ? .semibold:.medium,width:157)
            let text=result?.place ?? (current ? (game.season.campaign?.done==false ? "进行中":"本站"):e.ranking ? "排名赛":e.rule == .golden ? "娱乐赛":"邀请赛")
            label(text,x+left-14,cy,13,current ? Ink.green:result?.champion==0 ? Ink.gold:Ink.dim,.medium,.right,width:91)
            tag(key,box,e.title)
        }
        let bx=x+left+28, bw=span-left-28
        let index=v.event,current=v.isCurrent(c),e=calendar[index]
        let result=v.result(c)
        let bounds=rect(bx,y,bw,524)
        card(bounds,Ink.deep.a(0.78),13,Ink.line)
        let title=rect(bx,y,bw,160)
        drawEventMarquee(e,index,title)
        let a=bx+27,end=bx+bw-27
        let style=e.ranking ? "排名赛":e.rule == .golden ? "娱乐赛 · 不计排名":"邀请赛"
        label(String(format:"第 %02d 站",index+1)+"    /    "+style+"    /    \(e.field) 人",a,y+33,14,Ink.lit,.semibold)
        label(e.title,a-2,y+81,38,Ink.paper,.serif,width:bw-216)
        label("\(e.month) 月  ·  "+e.venue+"    ·    "+e.entry,a,y+129,15,Ink.paper.a(0.89),.medium,width:bw-210)
        let row=y+211
        if let r=result {
            headshot(r.champion,V(a+30,row),58,ring:Ink.gold)
            label("本站冠军",a+77,row-15,13,Ink.gold,.semibold)
            label(tourName(r.champion),a+77,row+11,20,Ink.paper,.semibold,width:210)
            label("你的成绩    "+r.place,end,row-15,15,Ink.muted,.medium,.right,width:234)
            label("已到账  "+sterling(r.prize),end,row+11,19,Ink.lit,.number,.right,width:250)
        } else if current,let pair=c.playerMatch {
            let p=pair.opponent
            headshot(p.id,V(a+30,row),58,ring:Ink.gold.a(0.61))
            label(e.roundName(pair.stage)+"对手    ·    "+p.signature,a+77,row-15,13,Ink.gold,.medium,width:292)
            label(p.name,a+77,row+11,21,Ink.paper,.semibold,width:283)
            label(Tour.format(pair.bestOf),end,row-14,16,Ink.paper,.semibold,.right)
            var status="尚未开赛"
            if let m=game.season.campaign,m.seed==pair.matchKey {
                status="局分 \(m.frames[0]) – \(m.frames[1])  ·  台分 \(m.frame.scores[0]) – \(m.frame.scores[1])"
            } else if pair.stage>0 {status="已晋级"}
            label(status,end,row+13,14,Ink.muted,.medium,.right,width:224)
        } else {
            label("参赛资格",a,row-14,14,Ink.dim,.medium)
            label(e.entry,a,row+13,19,Ink.paper,.semibold)
            label("本站尚未抽签",end,row,16,Ink.muted,.medium,.right)
        }
        stroke(a,y+259,bw-54,0)
        let currentLength=result?.full ?? c.full
        let formats=e.bestOf(full:currentLength)
        let y1=y+285
        for i in formats.indices {
            let cell=(bw-54)/Double(formats.count+1)
            let mid=a+cell*(Double(i)+0.5)
            let hot=current && c.stage==i && !c.finished
            let stage=e.roundName(i)=="四分之一决赛" ? "八强":e.roundName(i)
            label(stage+" · \(formats[i])局",mid,y1,12.5,hot ? Ink.lit:Ink.muted,.medium,.center,width:cell-6)
            label(sterling(e.prizes[i]),mid,y1+24,14,hot ? Ink.lit:Ink.paper,.number,.center,width:cell-6)
        }
        let championX=end-(bw-54)/Double(formats.count+1)*0.5
        label("冠军",championX,y1,13,Ink.gold,.medium,.center)
        label(sterling(e.prizes.last ?? 0),championX,y1+24,14,Ink.lit,.number,.center)
        let accessible=current && result==nil && game.season.campaign==nil && !v.observing && e.rule != .shootOut
        if accessible {
            for i in 0...1 {
                let selected=currentLength==(i==1)
                button("tour.length.\(i)",rect(a+Double(i)*101,y+338,96,32),i==0 ? "精简赛制":"完整赛制",nil,selected ? .chosen:.link,size:13)
            }
            label("名次奖金按最终轮次发放",end,y+354,13,Ink.dim,.medium,.right)
        } else {
            let format=e.rule == .shootOut ? "每轮单局":currentLength ? "完整赛制":"精简赛制"
            label(format+"    ·    "+(e.ranking ? "名次奖金计入排名":"奖金不计入排名")+"    ·    按最终轮次发放",a,y+354,14,Ink.gold,.medium,width:bw-54)
        }
        let description:String
        if e.rule == .standard, current, let opponent=c.playerMatch?.opponent,
           !["uk","masters","world","players","grandPrix"].contains(e.id) {
            description=opponent.summary
        } else {description=eventStory(e,result)}
        lines(description,rect(a,y+383,bw-54,60),15,Ink.muted,5)
        let bottom=y+450
        if !v.observing && current {
            if c.finished {
                let next=index+1<calendar.count ? "下一站  ·  "+calendar[index+1].title:"开启 \(c.year+1) / \(String((c.year+2)%100)) 赛季"
                button("tour.next",rect(a,bottom,278,50),next,"arrow.right",.primary,size:16)
            } else {
                let busy=game.season.campaign?.done==false
                let play=busy ? "继续对局":c.stage>0 ? "开始下一轮":"参加本站"
                button("tour.play",rect(a,bottom,234,50),play,"play.fill",.primary,size:17)
                button("tour.skip",rect(a+252,bottom,114,50),"退出本站",nil,.link,size:14)
            }
        } else if v.observing {
            button("tour.back.continue",rect(a,bottom,208,50),"返回比赛","arrow.uturn.left",.primary)
        } else {button("tour.here",rect(a,bottom,234,50),"回到当前站","arrow.uturn.left",.primary)}
        if result != nil || current {
            button("tour.draw",rect(end-161,bottom,161,50),"查看签表","list.bullet",.secondary,size:15)
        }
    }

    private func eventStory(_ e:CircuitEvent,_ result:CircuitResult?)->String {
        if let result,!result.qualified {
            return "未达本站入围条件（"+e.entry+"）。其余球手已打完本届比赛，签表内可查看每轮结果。"
        }
        switch e.rule {
        case .golden:
            if let result,result.bonus>0 {return "完成金球满分！到账金额含额外奖金 "+sterling(result.bonus)+"。"}
            return "名次奖金和特别奖都不计入排名。失去 147 机会时撤下金球，打出 147 后再进金球得 20 分，另奖 "+sterling(CircuitEvent.goldBonus)+"。"
        case .shootOut:
            return "10 分钟决胜。前半每杆 15 秒，后半 10 秒。每杆须碰库或入袋，超时或未达要求至少罚 5 分。犯规后全台手中球，平分直进蓝球决胜。"
        case .standard:
            switch e.id {
            case "uk":return "三大赛首站。本站结束后按世界奖金榜截取前 16 名，决定大师赛名单。"
            case "masters":return "三大赛第二站。以英锦赛结束时的世界排名确定 16 个席位，奖金归球手所有。"
            case "world":return "赛季收官战。精简制从单局打到决赛 9 局 5 胜，完整制决赛 35 局 18 胜。赛季结算后保留全部签表、奖金和奖杯。"
            case "players","grandPrix":return "根据本站开赛前的单季排名奖金确定参赛席位。冠军与名次奖金会计入单季榜和世界榜。"
            default:return "每局结束后，其他球桌会更新比分。点开签表查看晋级路线，也可以到排行榜查看球手的分站成绩。"
            }
        }
    }
}
