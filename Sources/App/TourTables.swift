import AppKit

private extension CircuitMetric {
    var heading:String {
        switch self {
        case .money:return "单季奖金"
        case .world:return "世界排名"
        case .prize:return "总收入"
        case .titles:return "冠军"
        case .centuries:return "破百"
        case .high:return "最高杆"
        case .maximums:return "147"
        case .golds:return "167"
        }
    }
    var caption:String {
        switch self {
        case .money:return "单季榜只计本赛季的排名赛名次奖金。总额相同，依次比较最近几站的成绩。"
        case .world:return "世界榜滚动统计最近 24 站中的排名赛奖金。往季显示该赛季结束时的名次。"
        case .prize:return "总收入包括邀请赛和金球特别奖。球杆消费只会改变可用余额。"
        case .titles:return "计入本赛季全部赛事的冠军，包括大师赛和金球娱乐赛。"
        case .centuries:return "每次单杆首次达到 100 分记一次。147 和 167 都只计一杆破百。"
        case .high:return "本赛季最高单杆，平分按单季奖金排序。"
        case .maximums:return "连续 15 组红黑并完成清彩。延续到 167 的一杆也计入 147。"
        case .golds:return "娱乐赛单杆 167 纪录，不影响排名或参赛资格。每杆额外奖励 "+sterling(CircuitEvent.goldBonus)+"。"
        }
    }
}

extension Overlay {
    func tourDraw(_ c:CareerCircuit,_ x:Double,_ y:Double) {
        let v=game.tour
        let rounds=v.rounds(c)
        guard rounds.indices.contains(v.round) else {
            label("本站尚未开赛",centerX,y+200,20,Ink.muted,.medium,.center)
            button("tour.here",rect(centerX-90,y+256,180,43),"查看赛季日历","calendar",.secondary)
            return
        }
        let e=CareerCircuit.calendar[v.event]
        let row=rounds[v.round],end=x+span
        let spacing=132.0
        for i in rounds.indices {
            let key="tour.round.\(i)"
            button(key,rect(x+Double(i)*spacing,y,spacing-8,37),e.roundName(i),nil,i==v.round ? .chosen:.link,size:15)
        }
        label(e.title+"   ·   "+Tour.format(row[0].bestOf),end,y+18,16,Ink.paper,.semibold,.right,width:394)
        let columns=row.count>8 ? 2:1
        let width=columns==2 ? (span-18)/2:span
        let count=row.count/columns
        let gap=min(96.0,412/Double(count))
        let start=y+57+(412-Double(count)*gap)*0.5
        let compact=columns==2
        if count<=2 {
            let cup=V(centerX,y+97)
            tourCup(cup,0.61)
            let text=row.count==1 ? "决赛":e.roundName(v.round)
            label(text+"   ·   "+e.venue,centerX,y+154,14,Ink.gold,.medium,.center)
        }
        for (i,t) in row.enumerated() {
            let pos=V(x+Double(i/count)*(width+18),start+Double(i%count)*gap)
            let box=rect(pos.x,pos.y,width,gap-5)
            let cy=box.midY,cx=box.midX
            let big=count<=4
            let pending=t.ids.contains(-1)
            let active=game.season.campaign?.seed==t.matchKey && !t.done
            let playing=t.started || active
            let fill=t.hasPlayer ? Ink.gold.a(0.105):Ink.panel.a((i%count)%2==0 ? 0.87:0.52)
            card(box,fill,7,t.hasPlayer ? Ink.gold.a(0.54):nil)
            let score=t.walkover ? "退赛":playing ? "\(t.frames[0])  –  \(t.frames[1])":pending ? "—":"VS"
            let tint=playing && !t.done ? Ink.green:t.walkover ? Ink.warn:Ink.paper
            label(score,cx,cy,big ? 23:16,tint,.number,.center)
            let keyColor=playing && !t.done ? Ink.green:Ink.muted
            let status=t.done ? "完场":playing ? "进行中":pending ? "待定":"未开赛"
            if !compact {
                label(String(format:"%02d",i+1),pos.x+31,cy,14,Ink.dim,.number,.center)
                label(status,box.maxX-25,cy,13,keyColor,.medium,.right)
            }
            for side in 0...1 {
                let id=t.ids[side]
                let sign=side==0 ? -1.0:1.0
                let good=t.winner==id, name=tourName(id,short:compact)
                let ink=id==0 ? Ink.lit:good ? Ink.green:id<0 || t.done ? Ink.dim:Ink.paper
                let offset=compact ? 219.0:big ? 319:297
                let diameter=compact ? 30.0:big ? 54:34
                let head=V(cx+sign*offset,cy)
                if id>=0 {
                    headshot(id,head,diameter,ring:good ? Ink.green:id==0 ? Ink.gold:Ink.line)
                    let key="tour.profile.\(id)"
                    let b=rect(side==0 ? head.x-diameter/2-9:cx+47,box.minY+2,
                               offset+diameter/2-38,box.height-4)
                    if hover==key {card(b,Ink.paper.a(0.07),6)}
                    tag(key,b,name)
                } else {dot(head,diameter/2,Ink.deep.a(0.57),Ink.line)}
                let px=cx+sign*(big ? 91:61)
                label(name,px,cy,big ? 22:compact ? 15:16,ink,good ? .semibold:.medium,side==0 ? .right:.left,width:compact ? 128:185)
                if good {
                    icon("checkmark",V(head.x+sign*(diameter/2+14),cy),13,Ink.green)
                }
            }
        }
        let text=v.observing ? "查看签表时比赛暂停，返回后继续。":"其他球桌在每局结束时更新。点击球手查看本赛季表现。"
        label(text,x,y+501,14,Ink.muted,.medium,width:682)
        if v.observing {
            button("tour.back.draw",rect(end-162,y+480,162,43),"返回比赛","arrow.uturn.left",.primary,size:15)
        } else if v.isCurrent(c) && !c.finished {
            let busy=game.season.campaign?.done==false
            button("tour.play",rect(end-181,y+480,181,43),busy ? "继续对局":"参加本站","play.fill",.primary,size:15)
        } else {
            button("tour.here",rect(end-173,y+480,173,43),"回到当前站","arrow.uturn.left",.secondary,size:15)
        }
    }

    func tourLeaders(_ c:CareerCircuit,_ x:Double,_ y:Double) {
        let v=game.tour,end=x+span
        let rows=c.rankings(year:v.year,by:v.metric)
        let columns:[CircuitMetric]=[.money,.world,.prize,.titles,.centuries,.high,.maximums,.golds]
        let offsets:[Double]=[365,496,631,716,794,872,960,1053]
        label("名次",x+13,y+26,13,Ink.dim,.medium)
        label("球手",x+72,y+26,13,Ink.dim,.medium)
        for (index,m) in columns.enumerated() {
            let selected=m==v.metric,key="tour.metric."+m.rawValue
            let edge=x+offsets[index],left=edge-(index<3 ? 113.0:68)
            let box=rect(left,y+6,edge-left+10,40)
            if selected || hover==key {card(box,selected ? Ink.gold.a(0.14):Ink.paper.a(0.06),7)}
            let text=(selected ? "↓ ":"")+m.heading
            label(text,edge,y+26,14,selected ? Ink.lit:Ink.muted,.semibold,.right,width:box.width-9)
            tag(key,box,m.heading)
        }
        stroke(x,y+53,span,0)
        let size=TourBrowser.pageSize,start=v.page*size,limit=min(start+size,rows.count)
        let me=rows.firstIndex(where:{$0.id==0}) ?? 0
        let pages=(rows.count+size-1)/size
        for i in start..<limit {
            let row=rows[i],mine=row.id==0
            let box=rect(x,y+57+Double(i-start)*46,span,45)
            let cy=box.midY,key="tour.profile.\(row.id)"
            if mine || hover==key || i%2==0 {
                let bg=mine ? Ink.gold.a(0.112):hover==key ? Ink.paper.a(0.093):Ink.panel.a(0.66)
                card(box,bg,6,mine ? Ink.gold.a(0.34):nil)
            }
            let tint=mine ? Ink.lit:i<3 ? Ink.gold:Ink.muted
            label("\(i+1)",x+27,cy,17,tint,.number,.center)
            headshot(row.id,V(x+75,cy),32,ring:mine ? Ink.gold:Ink.line)
            label(tourName(row.id),x+104,cy,16,mine ? Ink.lit:Ink.paper,.medium,width:134)
            let values=[sterling(row.money),sterling(row.world),sterling(row.prize),
                        "\(row.titles)","\(row.centuries)","\(row.high)","\(row.maximums)","\(row.golds)"]
            for j in columns.indices {
                let color=columns[j]==v.metric || mine ? Ink.lit:Ink.muted
                label(values[j],x+offsets[j],cy,15.5,color,.number,.right,width:j<3 ? 118:66)
            }
            tag(key,box,tourName(row.id))
        }
        stroke(x,y+433,span,0)
        label(v.metric.caption,x+4,y+454,14,Ink.muted,.medium,width:span-12)
        button("tour.page.me.\(me/size)",rect(x,y+481,169,40),"我的位置   #\(me+1)","person.fill",.chosen,size:14)
        label("点列名排序，点球手查看分站成绩",x+193,y+503,14,Ink.dim,.medium)
        button("tour.page.\(v.page-1)",rect(end-203,y+481,46,40),"","chevron.left",.secondary,enabled:v.page>0)
        label("\(v.page+1)  /  \(pages)",end-102,y+502,16,Ink.paper,.number,.center)
        button("tour.page.\(v.page+1)",rect(end-46,y+481,46,40),"","chevron.right",.secondary,enabled:v.page+1<pages)
    }

    func tourProfile(_ c:CareerCircuit,_ id:Int) {
        let v=game.tour
        let list=c.rankings(year:v.year)
        guard let i=list.firstIndex(where:{$0.id==id}) else {return}
        let s=list[i]
        zones.removeAll(keepingCapacity:true)
        let x=centerX-386,y=centerY-340,width=772.0
        card(area,Ink.deep.a(0.84))
        card(rect(x,y,width,680),Ink.stage,16,Ink.gold.a(0.39))
        headshot(id,V(x+64,y+61),70,ring:Ink.gold)
        label(tourName(id),x+121,y+44,25,Ink.paper,.semibold,width:395)
        label("\(v.year) / \((v.year+1)%100)  ·  单季第 \(i+1) 名   ·   \(s.wins) 胜 \(s.played-s.wins) 负",x+121,y+79,15,Ink.muted,.medium)
        button("tour.back",rect(x+698,y+29,43,41),"","xmark",.small)
        let facts=[("总收入",sterling(s.prize)),("冠军","\(s.titles)"),("最高","\(s.high)"),("破百","\(s.centuries)"),("147","\(s.maximums)"),("167","\(s.golds)")]
        for (j,fact) in facts.enumerated() {
            let a=x+34+(j==0 ? 0:Double(j)*98+102)
            label(fact.0,a,y+127,14,Ink.dim,.medium)
            label(fact.1,a,y+157,20,Ink.lit,.number,width:j==0 ? 170:88)
        }
        stroke(x+32,y+187,width-64,0)
        label("分站赛",x+38,y+210,13,Ink.dim,.medium)
        label("成绩",x+277,y+210,13,Ink.dim,.medium)
        label("最高杆",x+444,y+210,13,Ink.dim,.medium,.right)
        label("破百",x+540,y+210,13,Ink.dim,.medium,.right)
        label("收入",x+691,y+210,13,Ink.dim,.medium,.right)
        for (index,event) in CareerCircuit.calendar.enumerated() {
            let box=rect(x+25,y+229+Double(index)*34,width-50,33)
            let cy=box.midY,key="tour.review.\(index)"
            let r=c.results.last{$0.year==v.year && $0.eventIndex==index}
            if hover==key || index%2==0 {card(box,hover==key ? Ink.gold.a(0.12):Ink.panel.a(0.75),5)}
            label(event.title,x+38,cy,14.5,r != nil ? Ink.paper:Ink.dim,.medium)
            guard let r else {
                label(v.year==c.year && c.eventIndex==index ? "未结算":"—",x+277,cy,14,Ink.dim,.medium)
                continue
            }
            var stage:Int?,high=0,hundreds=0,golds=0
            for (num,row) in r.rounds.enumerated() {
                for t in row {
                    guard let side=t.ids.firstIndex(of:id) else {continue}
                    stage=num;high=max(high,t.high[side]);hundreds+=t.centuries[side];golds+=t.golds[side]
                }
            }
            let finish=stage.map{["亚军","四强","八强","16 强","32 强"][r.rounds.count-1-$0]} ?? "未参赛"
            let place=id==0 ? r.place:id==r.champion ? "冠军":finish
            label(place,x+277,cy,14.5,r.champion==id ? Ink.lit:Ink.muted,.medium)
            label(stage==nil ? "—":"\(high)",x+444,cy,14,Ink.muted,.number,.right)
            label(stage==nil ? "—":"\(hundreds)",x+540,cy,14,Ink.muted,.number,.right)
            label(sterling(r.payouts[id]+golds*CircuitEvent.goldBonus),x+691,cy,14,Ink.paper,.number,.right)
            icon("chevron.right",V(x+721,cy),12,Ink.gold)
            tag(key,box,event.title+"签表")
        }
        label("选择已结算的分站查看签表",centerX,y+654,13,Ink.dim,.medium,.center)
    }
}
