import AppKit

extension NSColor {
    static func rgb(_ n:Int,_ a:Double=1)->NSColor {
        NSColor(srgbRed:Double((n>>16)&255)/255,green:Double((n>>8)&255)/255,blue:Double(n&255)/255,alpha:a)
    }
    func a(_ alpha:Double)->NSColor {withAlphaComponent(alpha)}
}
enum Ink {
    static let paper=NSColor.rgb(0xf8f7ed), muted=NSColor.rgb(0xb8c7c9), dim=NSColor.rgb(0x9aaeb1)
    static let stage=NSColor.rgb(0x07131d), deep=NSColor.rgb(0x040e15), panel=NSColor.rgb(0x0c202b)
    static let gold=NSColor.rgb(0xeac78a), lit=NSColor.rgb(0xffe0a4), line=NSColor.rgb(0xc3d8df,0.16)
    static let green=NSColor.rgb(0x8de0ad),warn=NSColor.rgb(0xffad92)
    static let balls=[0xfffae8,0xe61c32,0xffce22,0x009558,0xa04d20,0x2477e5,0xff839e,0x10111b,0xffb631].map{NSColor.rgb($0)}
}
enum Letter {
    case regular,medium,semibold,bold,serif,brand,number,smallcaps
    func font(_ size:Double)->NSFont {
        switch self {
        case .regular:return .systemFont(ofSize:size)
        case .medium:return .systemFont(ofSize:size,weight:.medium)
        case .semibold:return .systemFont(ofSize:size,weight:.semibold)
        case .bold:return .systemFont(ofSize:size,weight:.bold)
        case .serif:return NSFont(name:"SongtiSC-Bold",size:size) ?? .systemFont(ofSize:size,weight:.bold)
        case .brand:return NSFont(name:"Baskerville-SemiBold",size:size) ?? .boldSystemFont(ofSize:size)
        case .number:return .monospacedDigitSystemFont(ofSize:size,weight:.semibold)
        case .smallcaps:return NSFont(name:"AvenirNext-DemiBold",size:size) ?? .boldSystemFont(ofSize:size)
        }
    }
}
enum Align {case left,center,right}
enum ButtonStyle {case primary,secondary,link,small,chosen,destructive}
struct Zone {
    var action:String
    var box:NSRect
    var title:String
    var focusable:Bool
}
func rect(_ x:Double,_ y:Double,_ w:Double,_ h:Double)->NSRect {NSRect(x:x,y:y,width:w,height:h)}
func pt(_ x:Double,_ y:Double)->NSPoint {NSPoint(x:x,y:y)}
func pt(_ v:V)->NSPoint {pt(v.x,v.y)}
func mid(_ b:NSRect) -> V {V(b.midX,b.midY)}
let allDirections=Double.pi*2
func pathLine(_ v:[V], width:Double=1,color:NSColor,dash:[Double]=[]) {
    guard v.count>1 else {return}
    let p=NSBezierPath()
    p.lineCapStyle = .round;p.lineJoinStyle = .round;p.lineWidth=width
    if !dash.isEmpty {p.setLineDash(dash.map{CGFloat($0)},count:dash.count,phase:0)}
    p.move(to:pt(v.first!))
    for q in v.dropFirst() {p.line(to:pt(q))}
    color.setStroke();p.stroke()
}
func stroke(_ x:Double,_ y:Double,_ dx:Double,_ dy:Double,_ color:NSColor=Ink.line,_ thickness:Double=1) {
    pathLine([V(x,y),V(x+dx,y+dy)],width:thickness,color:color)
}
func card(_ b:NSRect,_ fill:NSColor,_ radius:Double=0,_ border:NSColor?=nil,_ thickness:Double=1) {
    let path=NSBezierPath(roundedRect:b,xRadius:radius,yRadius:radius)
    fill.setFill();path.fill()
    if let border {border.setStroke();path.lineWidth=thickness;path.stroke()}
}
func dot(_ center:V,_ radius:Double,_ fill:NSColor,_ border:NSColor?=nil,_ width:Double=1) {
    let p=NSBezierPath(ovalIn:rect(center.x-radius,center.y-radius,2*radius,2*radius))
    fill.setFill();p.fill()
    if let border {border.setStroke();p.lineWidth=width;p.stroke()}
}
func fade(_ b:NSRect,_ c:[NSColor],vertical:Bool=false,stops:[CGFloat]?=nil) {
    guard let context=NSGraphicsContext.current?.cgContext,
          let gradient=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),
                                  colors:c.map{$0.cgColor} as CFArray,locations:stops) else {return}
    context.saveGState();context.clip(to:b)
    context.drawLinearGradient(gradient,start:pt(b.minX,b.minY),
                               end:vertical ? pt(b.minX,b.maxY):pt(b.maxX,b.minY),options:[])
    context.restoreGState()
}
func orb(_ c:V,_ r:Double,_ color:NSColor,_ outlined:Bool=true) {
    guard let ctx=NSGraphicsContext.current?.cgContext else {return}
    let space=CGColorSpace(name:CGColorSpace.sRGB)
    let h=color.blended(withFraction:0.55,of:.white) ?? color
    let d=color.blended(withFraction:0.55,of:.black) ?? color
    if let g=CGGradient(colorsSpace:space,colors:[h.cgColor,color.cgColor,d.cgColor] as CFArray,locations:[0,0.46,1]) {
        ctx.saveGState()
        ctx.addEllipse(in:rect(c.x-r,c.y-r,2*r,2*r));ctx.clip()
        ctx.drawRadialGradient(g,startCenter:pt(c.x-0.29*r,c.y-r*0.44),startRadius:0,
                               endCenter:pt(c),endRadius:r*1.12,options:[.drawsAfterEndLocation])
        ctx.restoreGState()
    }
    if outlined {dot(c,r,.clear,Ink.paper.a(0.32),0.8)}
    if r>3 {dot(c-V(0.29*r,0.51*r),r*0.115,Ink.paper.a(0.92))}
}

@discardableResult func label(_ s:String,_ x:Double,_ y:Double,_ size:Double=16,_ ink:NSColor=Ink.paper,
                              _ face:Letter = .regular,_ align:Align = .left,
                              spacing:Double=0,width:Double=10000)->Double {
    let text=s as NSString
    var at:[NSAttributedString.Key:Any]=[.font:face.font(size),.foregroundColor:ink,.kern:spacing]
    var extent=text.size(withAttributes:at)
    if extent.width>width && width>0 {
        at[.font]=face.font(max(9.5,size*width/extent.width-0.04))
        extent=text.size(withAttributes:at)
    }
    let l=x-(align == .left ? 0:align == .center ? extent.width*0.5:extent.width)
    text.draw(at:pt(l,y-extent.height/2),withAttributes:at)
    return extent.width
}
func lines(_ s:String,_ box:NSRect,_ size:Double=16,_ color:NSColor=Ink.muted,_ leading:Double=6) {
    let style=NSMutableParagraphStyle()
    style.lineSpacing=leading;style.lineBreakMode = .byWordWrapping
    let a:NSAttributedString=NSAttributedString(string:s,attributes:[.font:Letter.regular.font(size),.foregroundColor:color,.paragraphStyle:style])
    a.draw(with:box,options:[.usesLineFragmentOrigin,.usesFontLeading])
}
func signed(_ x:Int)->String { x>0 ? "+\(x)":"\(x)" }
func fraction(_ a:Int,_ b:Int)->String {b>0 ? "\(Int((100.0*Double(a)/Double(b)).rounded()))%":"—"}
func powerText(_ power:Double)->String {"\(Int((power*100).rounded()))%"}
func circledIcon(_ center:V,_ radius:Double,_ name:String,_ color:NSColor) {
    dot(center,radius,color.a(0.13))
    icon(name,center,radius,color)
}
final class SymbolBank {
    static let cache=NSCache<NSString,NSImage>()
}
func icon(_ name:String,_ c:V,_ size:Double=18,_ color:NSColor=Ink.paper) {
    let key="\(name)|\(size)|\(color)" as NSString
    var image=SymbolBank.cache.object(forKey:key)
    if image==nil {
        let font=NSImage.SymbolConfiguration(pointSize:size*0.89,weight:.medium)
        let config=font.applying(.init(paletteColors:[color]))
        image=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(config)
        if let image {SymbolBank.cache.setObject(image,forKey:key)}
    }
    if let image {
        let b=image.size
        image.draw(in:rect(c.x-b.width/2,c.y-b.height/2,b.width,b.height),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
    }
}
func emblem(_ c:V,_ scale:Double=1) {
    let r=5.3*scale
    for d in [V(0,-1.16),V(-1.06,0.72),V(1.06,0.72)] {dot(c+d*r,r,Ink.gold)}
    pathLine([c+V(-3.8,1.9)*r,c+V(-0.95,-2.9)*r],width:2.5*scale,color:Ink.gold)
}

final class Overlay:NSView {
    let game:Play
    var unit:Double {max(0.1,min(bounds.width/1240,bounds.height/800))}
    var w:Double {bounds.width/unit}
    var h:Double {bounds.height/unit}
    var centerX:Double {w/2}
    var centerY:Double {h/2}
    var area:NSRect {rect(0,0,w,h)}
    var leading:Double {max(72,(w-1090)*0.5)}
    var span:Double {w-2*leading}
    var head:Double {centerY-335}
    var hover=""
    var keyboard=""
    var zones:[Zone]=[]
    var down=""
    var dragged=false
    var pressedBall:Int?
    var start=V.zero
    var prev=V.zero
    var original=Shot()
    var activeKey:UInt16?
    var keyElapsed=0.0
    var holdFine=false
    var heldZoom=false
    var revision = -1
    var track:NSTrackingArea?
    var trialCache:[Drill:Prediction]=[:]
    override var isFlipped:Bool {true}
    override var acceptsFirstResponder:Bool {true}
    override var isOpaque:Bool {false}
    init(game:Play) {
        self.game=game
        super.init(frame:.zero)
        wantsLayer=true
        layer?.isOpaque=false
        layer?.backgroundColor=NSColor.clear.cgColor
        layerContentsRedrawPolicy = .duringViewResize
    }
    required init?(coder:NSCoder) {fatalError("Use init(game:)")}
    override func draw(_ dirtyRect:NSRect) {
        guard let ctx=NSGraphicsContext.current?.cgContext else {return}
        ctx.clear(bounds);ctx.saveGState()
        ctx.scaleBy(x:unit,y:unit)
        if revision != game.revision {
            hover="";keyboard="";down="";dragged=false;activeKey=nil
            revision=game.revision
        }
        zones.removeAll(keepingCapacity:true)
        switch game.page {
        case .home:home()
        case .circuit:tourHub()
        case .cueRoom:cueRoom()
        case .lag:lagPanel()
        case .practice:lessons()
        case .ranking:rankLobby()
        case .road:journey()
        case .players:playerLibrary()
        case .bracket:championshipDraw()
        case .newWorld,.newChallenge:confirmTournamentAction()
        case .standings:standings()
        case .history:history()
        case .report:matchReport()
        case .settings:preferences()
        case .help:instructions()
        case .table:matchHUD()
        case .study:studyPanel()
        case .paused,.warning,.decision,.frameEnd,.drillEnd:intermission()
        }
        if let error=game.journal.error {
            card(rect(centerX-330,h-60,660,36),Ink.deep.a(0.96),10)
            label(error,centerX,h-42,14,Ink.warn,.medium,.center,width:628)
        }
        if let zone=zones.first(where:{$0.action==keyboard && $0.focusable}) {
            card(zone.box.insetBy(dx:-3,dy:-3),.clear,9,Ink.lit,2)
        }
        ctx.restoreGState()
    }
    func tag(_ action:String,_ box:NSRect,_ title:String,_ focusable:Bool=true) {
        zones.append(Zone(action:action,box:box,title:title,focusable:focusable))
    }
    func button(_ action:String,_ box:NSRect,_ title:String,_ symbol:String?=nil,
                _ style:ButtonStyle = .secondary, size:Double=16, enabled:Bool=true) {
        let hot=(hover==action || keyboard==action) && enabled
        let pressed=down==action
        let tint:NSColor
        let base:NSColor
        let edge:NSColor?
        switch style {
        case .primary:
            base=pressed ? Ink.gold.a(0.76) : (hot ? Ink.lit:Ink.gold)
            tint=Ink.deep;edge=nil
        case .link:
            base=hot ? Ink.paper.a(0.08):.clear
            tint=hot ? Ink.lit:Ink.muted;edge=nil
        case .small:
            base=hot ? Ink.panel:Ink.deep.a(0.78)
            tint=hot ? Ink.lit:Ink.paper;edge=Ink.line
        case .chosen:
            base=hot ? Ink.lit.a(0.24):Ink.gold.a(0.14)
            tint=Ink.lit;edge=Ink.gold.a(0.45)
        case .destructive:
            base=hot ? Ink.warn.a(0.2):Ink.deep.a(0.77)
            tint=Ink.warn;edge=Ink.warn.a(0.36)
        case .secondary:
            base=hot ? Ink.paper.a(0.15):Ink.paper.a(0.064)
            tint=hot ? Ink.lit:Ink.paper;edge=hot ? Ink.gold.a(0.39):Ink.line
        }
        let c=enabled ? tint:Ink.dim.a(0.46)
        card(box, enabled ? base:Ink.paper.a(0.044),min(9,box.height/5),enabled ? edge:nil)
        let textWidth=(title as NSString).size(withAttributes:[.font:Letter.semibold.font(size)]).width
        let offset=title.isEmpty || symbol==nil ? 0.0:size*0.80
        if let symbol {
            icon(symbol,V(box.midX-(title.isEmpty ? 0:min(box.width-size*1.8,textWidth)*0.5+4),box.midY),size+1,c)
        }
        label(title,box.midX+offset,box.midY,size,c,.semibold,.center,width:Double(box.width)-2*offset-12)
        if enabled {tag(action,box,title)}
    }
    func shadeMenu() {
        card(area,Ink.deep.a(0.76))
        fade(area,[Ink.stage.a(0.995),Ink.stage.a(0.91),Ink.stage.a(0.45)],stops:[0,0.43,1])
        fade(area,[Ink.deep.a(0.14),Ink.deep.a(0),Ink.deep.a(0.64)],vertical:true)
    }
    func heading(_ name:String,back:String="back",trailing:String="") {
        shadeMenu()
        let x=leading,y=head+32
        button(back,rect(x-5,y-19,38,38),"","chevron.left",.small)
        label(name,x+56,y-2,36,Ink.paper,.serif)
        if !trailing.isEmpty {label(trailing,w-x,y,15,Ink.muted,.medium,.right)}
        stroke(x,y+43,span,0)
    }
    var career:Career {game.season.career}
    var match:Match {game.active!}
}
