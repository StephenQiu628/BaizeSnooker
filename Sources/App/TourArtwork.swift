import AppKit

/// A small original enamel-and-brass tournament crest, drawn at display scale.
private func metal(_ p:NSBezierPath,_ tints:[NSColor],vertical:Bool=false) {
    NSGraphicsContext.saveGraphicsState()
    p.addClip()
    fade(p.bounds,tints,vertical:vertical)
    NSGraphicsContext.restoreGraphicsState()
    NSColor.rgb(0xfff4c9,0.52).setStroke()
    p.lineWidth=0.7;p.stroke()
}

func tourCup(_ c:V,_ scale:Double,major:Bool=true) {
    guard let ctx=NSGraphicsContext.current?.cgContext else {return}
    ctx.saveGState();defer {ctx.restoreGState()}
    ctx.translateBy(x:c.x,y:c.y)
    ctx.scaleBy(x:scale,y:scale)
    let highlight=NSColor.rgb(0xfff6cd),gold=Ink.gold,deep=NSColor.rgb(0x8e4e21)
    let alloy=major ? [deep,gold,highlight,NSColor.rgb(0xc89644),deep,Ink.lit,gold,deep]:
        [0x657d86,0xffffff,0xbbccd6,0x81909f,0xe9e7d9,0xffffff,0x708792].map{.rgb($0)}
    let trim=[deep,gold,highlight,NSColor.rgb(0xab6c25)]
    func band(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ r:Double=1.2) {
        metal(NSBezierPath(roundedRect:rect(x,y,w,h),xRadius:r,yRadius:r),trim)
    }
    let base=NSBezierPath()
    base.move(to:pt(-24,33));base.line(to:pt(24,33));base.line(to:pt(31,54));base.line(to:pt(-31,54));base.close()
    metal(base,[.rgb(0x190f11),.rgb(0x65462e),.rgb(0x221313),.rgb(0x412515),.rgb(0x1e1112)])
    band(-16,38,32,11)
    for i in 0...2 {stroke(-10,41+2.3*Double(i),20,0,Ink.deep.a(0.38),0.8)}
    band(-32,52,64,3);band(-27,31,54,3)
    let stem=NSBezierPath()
    stem.move(to:pt(-22,31))
    stem.curve(to:pt(-10,8),controlPoint1:pt(-4,27),controlPoint2:pt(-4,18))
    stem.line(to:pt(10,8))
    stem.curve(to:pt(22,31),controlPoint1:pt(4,18),controlPoint2:pt(4,27))
    stem.close();metal(stem,alloy)
    band(-10,20,20,3)
    for sign in [-1.0,1.0] {
        let handle=NSBezierPath()
        handle.move(to:pt(30*sign,-36))
        handle.curve(to:pt(48*sign,-42),controlPoint1:pt(42*sign,-32),controlPoint2:pt(34*sign,-47))
        handle.curve(to:pt(23*sign,-3),controlPoint1:pt(63*sign,-38),controlPoint2:pt(46*sign,-13))
        for (color,width) in [(deep,7.2),(gold,5.5),(highlight,1.7)] {
            color.setStroke();handle.lineWidth=width;handle.stroke()
        }
    }
    let p=NSBezierPath()
    p.move(to:pt(-37,-41))
    p.curve(to:pt(-8,13),controlPoint1:pt(-31,-20),controlPoint2:pt(-35,1))
    p.line(to:pt(8,13))
    p.curve(to:pt(37,-41),controlPoint1:pt(35,1),controlPoint2:pt(31,-20))
    p.close()
    metal(p,alloy)
    for dy in [-31.0,-28.5,-4,-2] {
        let width=dy < -10 ? 33.5:26
        let line=NSBezierPath();line.move(to:pt(-width,dy))
        line.curve(to:pt(width,dy),controlPoint1:pt(-16,dy+4),controlPoint2:pt(16,dy+4))
        Ink.deep.a(0.34).setStroke();line.lineWidth=1;line.stroke()
    }
    band(-40,-45,80,6,2.7);band(-12,12,24,4)
    dot(V(0,-14),9,Ink.deep.a(0.58),highlight,1.1)
    emblem(V(0,-14),0.39)
    if major {
        let lid=NSBezierPath()
        lid.move(to:pt(-35,-46))
        lid.curve(to:pt(35,-46),controlPoint1:pt(-21,-63),controlPoint2:pt(21,-63))
        lid.close();metal(lid,alloy)
        orb(V(0,-61),5.3,Ink.gold)
    }
}

func drawEventMarquee(_ e:CircuitEvent,_ index:Int,_ box:NSRect) {
    let colors=[0x126052,0x713239,0x1d6046,0x856031,0x7c3032,0x135869,
                0x285082,0x704369,0x8d4435,0x33624e,0x454678,0x185443]
    let tint=NSColor.rgb(colors[index%colors.count])
    let cx=box.maxX-111,cy=box.midY
    let clip=NSBezierPath(roundedRect:box,xRadius:13,yRadius:13)
    clip.appendRect(rect(box.minX,box.midY,box.width,box.height/2))
    NSGraphicsContext.saveGraphicsState()
    defer {NSGraphicsContext.restoreGraphicsState()}
    clip.addClip()
    fade(box,[Ink.panel,tint,Ink.panel])
    fade(box,[.clear,Ink.deep.a(0.41)],vertical:true)
    // A shallow fan of engraved arcs, centred well behind the crest.
    for i in 0..<19 {
        let arc=NSBezierPath()
        let dy=Double(i)*5
        arc.move(to:pt(box.minX+126,box.maxY+100))
        arc.curve(to:pt(box.maxX+52,box.minY-34+dy),controlPoint1:pt(cx-124,cy+37+dy),
                  controlPoint2:pt(cx-193,cy-114+dy))
        Ink.lit.a(i%5==0 ? 0.16:0.067).setStroke()
        arc.lineWidth=0.95;arc.stroke()
    }
    dot(V(cx,cy),100,Ink.deep.a(0.14),Ink.lit.a(0.20),0.9)
    dot(V(cx,cy),93,.clear,Ink.lit.a(0.17),0.8)
    dot(V(cx,cy),71,Ink.deep.a(0.23),Ink.lit.a(0.35),1)
    let shadow=NSShadow()
    shadow.shadowOffset=NSSize(width:2,height:-8)
    shadow.shadowBlurRadius=10;shadow.shadowColor=Ink.deep.a(0.85);shadow.set()
    switch e.rule {
    case .standard:
        tourCup(V(cx,cy+5),0.93,major:["uk","masters","world"].contains(e.id))
    case .golden:
        orb(V(cx,cy),52,.rgb(0xeca623))
        dot(V(cx,cy),32,Ink.deep.a(0.77),Ink.lit,1.3)
        label("167",cx,cy-1,33,Ink.lit,.brand,.center)
    case .shootOut:
        orb(V(cx,cy-53),7,Ink.gold)
        dot(V(cx,cy),52,Ink.stage,Ink.gold,4)
        for i in 0..<60 {
            let a=Double(i)*Double.pi/30
            let v=V(sin(a),-cos(a))
            let l=i%5==0 ? 8.0:3.0
            pathLine([V(cx,cy)+v*(46-l),V(cx,cy)+v*46],width:l/4,color:Ink.gold)
        }
        pathLine([V(cx-23,cy-20),V(cx,cy),V(cx+16,cy-32)],width:4,color:Ink.paper)
        dot(V(cx,cy),4,Ink.gold)
        label("10",cx,cy+18,20,Ink.lit,.number,.center)
    }
}
