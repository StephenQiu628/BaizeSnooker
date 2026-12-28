import AppKit

private func cuePrice(_ amount:Int)->String {
    "£"+amount.formatted(.number.locale(Locale(identifier:"en_GB")))
}

/// A single atlas drives both the cabinet and the 3D grip. Crop in pixel
/// coordinates once so a Retina display always gets the full-resolution row.
struct CueAlbum {
    private let rows:[NSImage]
    static let centers=[110,255,397,541,678,810,943]

    init(root:URL) {
        guard let source=NSImage(contentsOf:root.appendingPathComponent("CueAtelier.png")),
              let atlas=source.cgImage(forProposedRect:nil,context:nil,hints:nil),
              atlas.width==1536,atlas.height==1024 else {rows=[];return}
        rows=Self.centers.compactMap { y in
            guard let band=atlas.cropping(to:rect(0,Double(y-61),1536,122)) else {return nil}
            return NSImage(cgImage:band,size:NSSize(width:1536,height:122))
        }
    }

    subscript(id:Int)->NSImage? {
        rows.count==Self.centers.count && rows.indices.contains(id) ? rows[id]:nil
    }
}

private struct CabinetCue {
    let design:CueDesign
    let image:NSImage?
    let tone,trim:NSColor
    init(_ design:CueDesign,_ album:CueAlbum) {
        self.design=design
        image=album[design.id]
        let tones=[0x976b44,0x8e3343,0x3c599b,0x18735e,0x3c5878,0x724084,0x956326]
        tone = .rgb(tones[design.id])
        trim = .rgb(CueFinish(design.id).metal).blended(withFraction:0.38,of:.white) ?? Ink.gold
    }

    // All three views use the same image with uniform scaling. The end of
    // the handle is the anchor, so the view stays stable across designs.
    func draw(at end:V,width:Double,angle:Double=0) {
        guard let image,let ctx=NSGraphicsContext.current?.cgContext else {return}
        let height=width*image.size.height/image.size.width
        ctx.saveGState();defer{ctx.restoreGState()}
        ctx.translateBy(x:end.x,y:end.y)
        ctx.rotate(by:angle)
        ctx.setShadow(offset:CGSize(width:0,height:-height*0.19),blur:height*0.23,
                      color:NSColor.black.a(0.86).cgColor)
        ctx.interpolationQuality = .high
        image.draw(in:rect(-width,-height*0.5,width,height),from:.zero,operation:.sourceOver,
                   fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high.rawValue])
    }
    func swatch(_ box:NSRect) {
        guard let ctx=NSGraphicsContext.current?.cgContext else {return}
        ctx.saveGState();defer{ctx.restoreGState()}
        NSBezierPath(roundedRect:box,xRadius:3,yRadius:3).addClip()
        draw(at:V(box.maxX,box.midY),width:box.width*1.72)
    }

    func showcase(_ box:NSRect,detail:Bool,focus:Double,hot:Bool) {
        guard let ctx=NSGraphicsContext.current?.cgContext else {return}
        let x=box.minX,y=box.minY,w=box.width
        let corner=NSBezierPath(roundedRect:box,xRadius:16,yRadius:16)
        ctx.saveGState();defer{ctx.restoreGState()}
        corner.addClip()
        fade(box,[.rgb(0x12191e),.rgb(0x090f14),.rgb(0x04080c)],vertical:true)
        if let glow=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),
                               colors:[tone.a(0.67).cgColor,tone.a(0.23).cgColor,tone.a(0).cgColor] as CFArray,
                               locations:[0,0.52,1]) {
            let c=pt(x+w*0.61,y+117)
            ctx.drawRadialGradient(glow,startCenter:c,startRadius:0,endCenter:c,endRadius:w*0.67,options:[])
        }
        let tray=rect(x,y+304,w,box.height-304)
        let ratio=0.33
        let start=clamp(focus-ratio/2,0,1-ratio)
        if !detail {
            // Keep the dragon's head and the ferrules within the crop.
            let width=w*(design.id==6 ? 1.395:1.548)
            draw(at:V(box.maxX-15,y+113),width:width,angle:-0.177)
            label(design.name,x+34,y+55,41,Ink.paper,.serif,spacing:2)
            label(design.title,x+36,y+97,22,trim,.brand,spacing:1.2)
            label(String(format:"Nº  %02d",design.id+1),box.maxX-35,y+37,15,trim,.smallcaps,.right,spacing:1.4)
        } else {
            let wide=w/ratio
            draw(at:V(x+(1-start)*wide,y+152),width:wide)
            label(design.name,x+34,y+40,24,Ink.paper,.serif,spacing:2)
            label(design.title,x+105,y+40,18,trim,.brand,spacing:1)
            label("3 ×",box.maxX-35,y+40,16,trim,.smallcaps,.right,spacing:1.2)
        }
        let ink=hot ? Ink.lit:Ink.paper
        icon(detail ? "minus.magnifyingglass":"plus.magnifyingglass",V(x+45,y+270),17,ink)
        label(detail ? "收起特写":"放大细节",x+63,y+270,14,ink,.medium)
        label(design.materials,box.maxX-34,y+270,16,Ink.paper,.medium,.right,width:w-190)
        fade(tray,[.rgb(0x04080d),.rgb(0x111a21)],vertical:true)
        stroke(x,y+304,w,0,trim.a(0.29))
        let small=tray.insetBy(dx:32,dy:16)
        draw(at:V(small.maxX,small.midY),width:small.width)
        if detail {
            let crop=rect(small.minX+small.width*start,small.minY+3,small.width*ratio,small.height-6)
            card(crop,trim.a(0.06),6,trim.a(0.9),1.2)
            card(rect(small.minX,small.minY,crop.minX-small.minX,small.height),.black.a(0.50))
            card(rect(crop.maxX,small.minY,max(0,small.maxX-crop.maxX),small.height),.black.a(0.50))
        }
        card(box.insetBy(dx:0.7,dy:0.7),.clear,16,trim.a(0.44),1.1)
        card(box.insetBy(dx:7,dy:7),.clear,10,trim.a(0.13))
        if image==nil {label("未能加载球杆图集",box.midX,y+163,18,Ink.muted,.medium,.center)}
    }
}

extension Overlay {
    var cueStrip:NSRect {rect(leading+32,head+419,span-438,74)}
    func focusCue(_ p:V) {
        guard game.page == .cueRoom,game.roomConfirm==nil else {return}
        game.cueFocus=clamp((p.x-cueStrip.minX)/cueStrip.width,0,1)
        game.cueDetail=true;game.refresh(false)
    }
    func cueRoom() {
        if let trial=game.onTrial {fittingPanel(trial);return}
        let g=game
        let cue=CueDesign.find(g.roomSelection) ?? g.collection.current
        let equipped=g.collection.equipped==cue.id
        let owned=g.collection.owns(cue.id)
        let confirm=g.roomConfirm==cue.id
        let affordable=g.wallet>=cue.price
        let x=leading,y=head+99,left=span-374
        let right=x+left+34
        heading("私人球杆室",back:"cueRoom.back")
        let value=label(cuePrice(g.wallet),x+span,head+31,25,Ink.gold,.number,.right,width:240)
        label("可用奖金",x+span-value-15,head+32,16,Ink.muted,.medium,.right)
        let showcase=rect(x,y,left,410)
        CabinetCue(cue,g.cueAlbum).showcase(showcase,detail:g.cueDetail,focus:g.cueFocus,
                                             hot:hover=="cueRoom.detail" || keyboard=="cueRoom.detail")
        if !confirm {
            tag("cueRoom.detail",rect(x,y,left,304),g.cueDetail ? "收起特写":"放大细节")
            tag("cueRoom.strip",cueStrip,"拖动查看细节",false)
        }

        label("球杆架",right,y+13,23,Ink.paper,.semibold)
        label("已收藏  \(g.collection.owned.count) / \(CueDesign.all.count)",x+span,y+13,15,
              Ink.muted,.medium,.right)
        for (index,item) in CueDesign.all.enumerated() {
            let box=rect(right,y+43+Double(index)*70,340,62)
            let action="cueRoom.pick.\(item.id)"
            let selected=cue.id==item.id
            let hot = !confirm && (hover==action || keyboard==action)
            let active=g.collection.equipped==item.id
            let have=g.collection.owns(item.id)
            let price=active ? "已装备":(have ? "已收藏":cuePrice(item.price))
            let tint=active ? Ink.green:(have ? Ink.muted:Ink.gold)
            let bg=selected ? Ink.gold.a(0.11):Ink.paper.a(hot ? 0.11:0.037)
            card(box,bg,9,selected ? Ink.gold.a(0.64):Ink.line)
            label(item.name,right+19,box.midY,18,selected ? Ink.lit:Ink.paper,.semibold)
            CabinetCue(item,g.cueAlbum).swatch(rect(right+76,box.midY-14,148,28))
            label(price,box.maxX-18,box.midY,15,tint,have ? .medium:.number,.right,width:100)
            if !confirm {tag(action,box,item.name+"  "+price)}
        }

        let row=y+471
        if confirm {
            label("确认购买「\(cue.name)」并装备？",x,row-17,20,Ink.paper,.semibold,width:left-372)
            label("扣除 \(cuePrice(cue.price)) 后剩余 \(cuePrice(g.wallet-cue.price))",x,row+16,15,Ink.gold,.number,width:left-372)
            // Keep confirmation outside the previous buy button. A double
            // click must never authorize a purchase.
            button("cueRoom.cancel",rect(x+left-185,row-24,185,48),"取消")
            button("cueRoom.confirm",rect(x+left-350,row-24,148,48),"确认购买",nil,.primary)
        } else {
            let title=equipped ? "已装备「\(cue.name)」":(owned ? "已收藏「\(cue.name)」":"\(cue.name)    \(cuePrice(cue.price))")
            label(title,x,row-17,21,Ink.paper,.semibold)
            let hint = (!owned && !affordable) ? "还差 \(cuePrice(cue.price-g.wallet))，参加赛季比赛可赚取奖金。" :
                "球杆只改变外观。消费不扣除排名奖金。"
            label(hint,x,row+16,15,Ink.muted,.medium,width:left-360)
            button("fit.enter",rect(x+left-347,row-25,140,50),"免费试杆","scope",.secondary)
            let buttonTitle=equipped ? "使用中":(owned ? "装备球杆":"购买并装备")
            button(owned ? "cueRoom.equip":"cueRoom.buy",rect(x+left-192,row-25,192,50),
                   buttonTitle,equipped ? "checkmark":nil,.primary,enabled:!equipped && (owned || affordable))
        }
        stroke(x,y+536,left,0)
        label(confirm ? "Esc    取消购买":(g.cueDetail ? "拖动下方杆身查看细节    ·    空格收起":"←  →    切换球杆     ·     空格放大"),x,y+562,14,Ink.dim,.medium)
        label("当前球杆    "+g.collection.current.name,x+left,y+562,14,Ink.muted,.medium,.right)
    }

    func cueAction(_ action:String) {
        let g=game
        guard g.page == .cueRoom else {return}
        if g.fitting != nil {
            if action=="cueRoom.back" {fittingAction("fit.back")}
            return
        }
        defer {g.refresh()}
        if action=="cueRoom.back" {
            if g.roomConfirm != nil {g.roomConfirm=nil;keyboard=""}
            else {g.leaveRoom()}
            return
        }
        var collection=g.collection
        if let pending=g.roomConfirm {
            guard action=="cueRoom.cancel" || action=="cueRoom.confirm" else {return}
            g.roomConfirm=nil;keyboard=""
            guard action=="cueRoom.confirm",pending==g.roomSelection,
                  collection.purchase(pending,spend:{g.spend($0)}) else {return}
            g.collection=collection
            g.journal.save()
            return
        }
        guard let selected=CueDesign.find(g.roomSelection) else {return}
        switch action {
        case "cueRoom.detail":
            g.cueDetail.toggle()
            if g.cueDetail {g.cueFocus=selected.id==6 ? 0.49:0.73}
        case "cueRoom.left","cueRoom.right":
            let list=CueDesign.all
            let index=list.firstIndex(of:selected) ?? 0
            g.roomSelection=list[(index+(action=="cueRoom.right" ? 1:list.count-1))%list.count].id
        case "cueRoom.buy":
            guard !collection.owns(selected.id),g.wallet>=selected.price else {return}
            g.roomConfirm=selected.id
            keyboard=""
        case "cueRoom.equip":
            guard collection.equipped != selected.id,collection.equip(selected.id) else {return}
            g.collection=collection
            g.journal.save();keyboard=""
        default:
            let prefix="cueRoom.pick."
            guard action.hasPrefix(prefix),let id=Int(action.dropFirst(prefix.count)),
                  CueDesign.find(id) != nil else {return}
            g.roomSelection=id
        }
    }
}
