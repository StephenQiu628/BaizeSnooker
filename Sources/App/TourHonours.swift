import AppKit

extension Overlay {
    private func medal(_ pos:V,_ index:Int,_ unlocked:Bool) {
        let tint=unlocked ? Ink.lit:Ink.dim
        let metal=unlocked ? NSColor.rgb(0xb18244):NSColor.rgb(0x3b5157)
        let ribbon=unlocked ? NSColor.rgb(0x9b303d):NSColor.rgb(0x2c444b)
        for sign in [-1.0,1] {
            let p=NSBezierPath()
            let x=pos.x+sign*9,y=pos.y+31
            p.move(to:pt(x-8,y-18));p.line(to:pt(x+8,y-18))
            p.line(to:pt(x+sign*5+8,y+9));p.line(to:pt(x+sign*5,y+4));p.line(to:pt(x+sign*5-8,y+9));p.close()
            ribbon.setFill();p.fill()
        }
        dot(pos,29,metal,tint.a(0.75),1.3)
        dot(pos,25,unlocked ? Ink.deep:Ink.stage,tint.a(0.67),1)
        for i in 0..<28 {
            let a=Double(i)*Double.pi/14
            dot(pos+V(cos(a),sin(a))*27,0.8,tint)
        }
        if index<=3 {
            let text=["100","×5","147","167"][index]
            label(text,pos.x,pos.y,19,tint,.brand,.center)
        } else {
            icon(["trophy","trophy.fill","crown.fill","star.fill"][index-4],pos,23,tint)
        }
    }

    func tourHonours(_ c:CareerCircuit,_ x:Double,_ y:Double) {
        let v=game.tour
        let badges=c.achievements(year:v.year)
        let wins=c.results.filter{$0.year==v.year && $0.champion==0}
        let count=badges.filter{$0.unlocked}.count
        let width=(span-3*12)/4
        label("赛季成就    \(count) / \(badges.count)",x,y+13,19,Ink.paper,.semibold)
        label("仅统计职业赛季，局末更新单杆记录",x+span,y+13,14,Ink.dim,.medium,.right)
        for (i,b) in badges.enumerated() {
            let box=rect(x+Double(i%4)*(width+12),y+43+Double(i/4)*141,width,129)
            let tint=b.unlocked ? Ink.gold:Ink.muted
            let fill=b.unlocked ? NSColor.rgb(0x26423d,0.9):Ink.panel.a(0.73)
            card(box,fill,10,b.unlocked ? Ink.gold.a(0.6):Ink.line)
            medal(V(box.minX+49,box.minY+52),i,b.unlocked)
            label(b.title,box.minX+94,box.minY+34,17,tint,.semibold,width:width-106)
            label(b.progress,box.minX+94,box.minY+66,16,b.unlocked ? Ink.lit:Ink.dim,.number,width:95)
            if b.unlocked {icon("checkmark.seal.fill",V(box.maxX-27,box.minY+33),19,Ink.gold)}
            label(b.detail,box.midX,box.maxY-23,13,Ink.muted,.medium,.center,width:width-17)
        }
        stroke(x,y+337,span,0)
        let all=c.results.filter{$0.champion==0}.count
        label("奖杯陈列室",x,y+369,20,Ink.paper,.semibold)
        label("本季 \(wins.count) 冠     ·     职业生涯 \(all) 冠",x+span,y+369,15,Ink.gold,.medium,.right)
        if wins.isEmpty {
            tourCup(V(x+68,y+459),0.78)
            label("等待第一座奖杯",x+141,y+440,19,Ink.paper,.semibold)
            label("夺冠后可以在这里查看奖杯，重温每一轮的比分。",x+141,y+476,15,Ink.muted,.medium)
            if !v.observing {
                button("tour.here",rect(x+span-187,y+435,187,46),"回到当前站","arrow.right",.secondary,size:15)
            }
        } else {
            let step=min(166,span/Double(wins.count))
            for (i,winner) in wins.enumerated() {
                let box=rect(x+step*Double(i),y+395,step-3,129)
                let key="tour.trophy.\(winner.eventIndex)"
                if key==hover {card(box,Ink.paper.a(0.08),7)}
                let major=["uk","masters","world"].contains(winner.event.id)
                tourCup(V(box.midX,box.midY-9),min(0.71,step/145),major:major)
                label(winner.event.title,box.midX,box.maxY-13,14,Ink.lit,.medium,.center,width:box.width-5)
                tag(key,box,winner.event.title)
            }
        }
    }
}
