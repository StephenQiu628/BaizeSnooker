import AppKit

extension Overlay {
    func championshipDraw() {
        guard let draw=game.season.draw else {return}
        let r=game.drawRound
        let x=leading,y=head+98,col=(span-54)*0.5
        let ties=draw.rounds[r]
        let labelFormat=Tour.format(ties[0].bestOf)
        let completed=ties.filter(\.done).count
        heading("世锦赛签表",trailing:"第 \(career.entries) 届   ·   \(draw.full ? "完整长局制":"快速赛制")   ·   2026 阵容")
        for t in 0...4 {
            let box=rect(x+Double(t)*162,y,152,41)
            button("drawRound.\(t)",box,Tour.rounds[t],nil,t==r ? .chosen:.secondary,size:15)
        }
        label(labelFormat+"   ·   已完赛 \(completed) / \(ties.count)",x+span,y+20,14,Ink.muted,.medium,.right)
        let top=y+95,step=50.0
        if r==4 {
            finalDraw(draw,x,top-23,col)
        } else {
            // Adjacent pairs feed the same match on the right.
            label("点选球员查看资料",centerX-49,head+31,14,Ink.muted,.medium,.right)
            icon("arrow.up.right",V(centerX-18,head+31),15,Ink.green)
            label("状态好",centerX-3,head+31,13,Ink.muted,.medium)
            icon("arrow.down.right",V(centerX+62,head+31),15,Ink.warn)
            label("状态差",centerX+77,head+31,13,Ink.muted,.medium)
            let captions=r==0 ? ["上半区","下半区"]:[Tour.rounds[r],"胜者晋级  ·  "+Tour.rounds[r+1]]
            let spacing=r<=1 ? step:r==2 ? 92:158
            let origin=r<=1 ? top:top+(8*step-spacing*Double(ties.count))/2+(spacing-step)/2
            for j in 0...1 {
                let left=x+Double(j)*(col+54)
                label(captions[j],left,y+69,15,Ink.gold,.semibold)
                label((r==0 ? "种子  /  资格席位":j==0 ? "本轮":"下一轮"),left+col,y+69,13,Ink.dim,.medium,.right)
            }
            for (i,tie) in ties.enumerated() {
                let left=r==0 && i>=8 ? x+col+54:x
                let dy=origin+Double(i%8)*spacing
                drawTie(tie,i,r,rect(left,dy,col,45))
                if r>0 && i.isMultiple(of:2) {
                    let center=dy+22.5+spacing/2
                    let pathColor=ties[i].hasPlayer || ties[i+1].hasPlayer ? Ink.gold.a(0.50):Ink.line
                    let elbow=left+col+27
                    stroke(left+col+5,dy+22.5,22,0,pathColor)
                    stroke(left+col+5,dy+spacing+22.5,22,0,pathColor)
                    stroke(elbow,dy+22.5,0,spacing,pathColor)
                    stroke(elbow,center,22,0,pathColor)
                    drawTie(draw.rounds[r+1][i/2],i/2,r+1,rect(x+col+54,center-22.5,col,45))
                }
            }
        }
        let bottom=y+517
        stroke(x,bottom-17,span,0)
        var text="点击球员查看资料   ·   其他球桌随你的比赛逐局模拟"
        if let id=draw.champion {text="本届冠军    "+(Pro.byID(id)?.name ?? game.playerName)}
        else if let opponent=draw.opponent(career.round) {
            text="你的对手    \(opponent.short)    ·    \(opponent.signature)"
            if let i=draw.playerIndex(career.round),career.round<4 {
                let neighbor=draw.rounds[career.round][i ^ 1]
                let next=neighbor.winner.map{[$0]} ?? neighbor.ids
                let candidates=next.compactMap{Pro.byID($0)?.short}.joined(separator:" / ")
                if !candidates.isEmpty {text+="       下一轮    "+candidates}
            }
        }
        label(text,x,bottom+24,15,Ink.paper,.medium,width:span-271)
        let locked=game.active != nil || career.round==5
        let start=draw.eliminated ? "重试本轮":(game.season.journey?.done == false ? "继续比赛":"开始比赛")
        let back=game.bracketSource == .table ? "返回球桌":game.bracketSource == .paused ? "返回暂停菜单":game.bracketSource == .frameEnd ? "返回赛果":"返回大师之路"
        button(locked ? "returnDraw":"journey",rect(x+span-236,bottom,236,49),locked ? back:start,locked ? "chevron.left":"play.fill",.primary,size:17)
    }

    private func drawTie(_ tie:WorldTie,_ index:Int,_ round:Int,_ box:NSRect) {
        let center=box.midX,y=box.midY
        let tint=tie.hasPlayer ? Ink.gold:Ink.paper
        card(box,tie.hasPlayer ? Ink.gold.a(0.11):Ink.paper.a(0.042),7,tie.hasPlayer ? Ink.gold.a(0.5):nil)
        label("\(index+1)",box.minX+16,y,12,Ink.dim,.number,.center)
        let score=tie.started ? "\(tie.frames[0])  –  \(tie.frames[1])":"VS"
        label(score,center,y,tie.started ? 17:13,tie.started ? tint:Ink.dim,.number,.center,width:82)
        for side in 0...1 {
            let id=tie.ids[side]
            let left=side==0
            let winner=tie.winner==id
            let color=id==0 ? Ink.gold:winner ? Ink.green:(tie.done || id<0 ? Ink.dim:Ink.paper)
            let p=Pro.byID(id)
            let name=id==0 ? game.playerName:p?.short ?? "第 \(index*2+side+1) 场胜者"
            let x=left ? box.minX+51:box.maxX-51
            if id>=0 {headshot(id,V(x,y),33,ring:id==0 ? Ink.gold:Ink.line)}
            let hot="profile.\(id)"
            let point=left ? x+29:x-29
            let align:Align=left ? .left:.right
            let title=(p?.seed.map{"\($0)  "} ?? "")+name
            label(title,point,y,16,hover==hot ? Ink.gold:color,winner ? .semibold:.medium,align,width:104)
            if id>0,let p {
                if let draw=game.season.draw,tie.ids.allSatisfy({$0>=0}) {
                    let change=draw.form(id,round:round)
                    if abs(change)>=0.016 {
                        let (_,arrow,ink)=formText(change)
                        icon(arrow,V(center+(left ? -66:66),y),13,ink)
                    }
                }
                let zone=rect(left ? box.minX+30:center+45,box.minY,box.width/2-72,box.height)
                tag(hot,zone,p.name)
            }
            if winner {icon("checkmark",V(left ? center-45:center+45,y),13,Ink.green)}
        }
    }
}

extension Overlay {
    // The two columns retrace the finalists' routes, even after elimination.
    func finalDraw(_ draw:WorldDraw,_ x:Double,_ y:Double,_ col:Double) {
        let final=draw.rounds[4][0]
        let title=final.done ? "本届冠军":final.started ? "决赛局分":"决赛"
        icon("trophy.fill",V(centerX,y+24),32,Ink.gold)
        label(title,centerX,y+69,18,Ink.gold,.semibold,.center)
        label(final.started ? "\(final.frames[0])  –  \(final.frames[1])":"VS",centerX,y+114,29,Ink.paper,.number,.center)
        for side in 0...1 {
            let id=final.ids[side]
            let winner=final.winner==id
            let left=x+Double(side)*(col+54),cx=left+col/2
            let p=Pro.byID(id)
            let color=winner ? Ink.gold:Ink.paper
            let name=p?.name ?? (id==0 ? game.playerName:(side==0 ? "上半区胜者":"下半区胜者"))
            headshot(id,V(cx,y+52),103,ring:winner ? Ink.gold:Ink.line)
            label(name,cx,y+137,26,color,.serif,.center,width:col-40)
            let subtitle=winner ? "冠军":(final.done ? "亚军":(p?.signature ?? (id==0 ? "本地球手":"待定")))
            label(subtitle,cx,y+172,15,winner ? Ink.gold:Ink.muted,.semibold,.center)
            if id>0 {tag("profile.\(id)",rect(left+30,y-5,col-60,196),name)}
            stroke(left,y+208,col,0)
            label("晋级之路",left,y+236,15,Ink.gold,.semibold)
            for r in 0...3 {
                let cy=y+275+Double(r)*40
                label(Tour.rounds[r],left,cy,15,Ink.muted,.medium)
                if id>=0,let t=draw.rounds[r].first(where:{$0.ids.contains(id)}),
                   let j=t.ids.firstIndex(of:id) {
                    let other=t.ids[1-j]
                    headshot(other,V(left+171,cy),30)
                    label(Pro.byID(other)?.short ?? game.playerName,left+200,cy,16,Ink.paper,.medium,width:col-294)
                    label("\(t.frames[j]) – \(t.frames[1-j])",left+col-3,cy,17,Ink.green,.number,.right)
                } else {
                    label("待定",left+158,cy,15,Ink.dim)
                    label("—",left+col-3,cy,16,Ink.dim,.number,.right)
                }
            }
        }
    }
}
