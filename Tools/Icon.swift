import AppKit

let space=CGColorSpace(name:CGColorSpace.sRGB)!
func ink(_ hex:Int,_ a:CGFloat=1)->CGColor {
    CGColor(colorSpace:space,components:[CGFloat((hex>>16)&255)/255,CGFloat((hex>>8)&255)/255,CGFloat(hex&255)/255,a])!
}
func gradient(_ colors:[CGColor],_ stops:[CGFloat])->CGGradient {
    CGGradient(colorsSpace:space,colors:colors as CFArray,locations:stops)!
}
func make(_ n:Int,_ path:String) throws {
    let c=CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:0,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
    func box(_ d:CGFloat,_ r:CGFloat)->CGPath {
        CGPath(roundedRect:CGRect(x:d,y:d,width:1024-2*d,height:1024-2*d),cornerWidth:r,cornerHeight:r,transform:nil)
    }
    c.setShadow(offset:CGSize(width:0,height:-14),blur:23,color:ink(0x000000,0.43))
    c.addPath(box(99,188));c.setFillColor(ink(0x032325));c.fillPath()
    c.setShadow(offset:.zero,blur:0,color:nil)
    c.addPath(box(99,188));c.clip()
    c.drawRadialGradient(gradient([ink(0x22ab78),ink(0x006455),ink(0x002b35),ink(0x071921)],[0,0.5,0.85,1]),
        startCenter:CGPoint(x:330,y:760),startRadius:0,endCenter:CGPoint(x:380,y:700),endRadius:850,options:.drawsAfterEndLocation)
    c.addPath(box(122,166));c.setLineWidth(7);c.setStrokeColor(ink(0xffdfa1,0.85));c.strokePath()
    c.saveGState()
    c.translateBy(x:294,y:408);c.rotate(by:CGFloat.pi*0.31)
    c.setShadow(offset:CGSize(width:8,height:-15),blur:10,color:ink(0x071116,0.65))
    c.move(to:CGPoint(x:-470,y:32));c.addLine(to:CGPoint(x:-470,y:-32));c.addLine(to:CGPoint(x:340,y:-16));c.addLine(to:CGPoint(x:340,y:16));c.closePath()
    c.setFillColor(ink(0xc18b49));c.fillPath()
    c.setShadow(offset:.zero,blur:0,color:nil)
    c.setFillColor(ink(0xffe3ae));c.fill(CGRect(x:-420,y:2,width:740,height:11))
    c.setFillColor(ink(0xf4b755));c.fill(CGRect(x:316,y:-16,width:24,height:32))
    c.setFillColor(ink(0x094358));c.fill(CGRect(x:340,y:-16,width:10,height:32))
    c.restoreGState()
    func ball(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ palette:[Int]) {
        c.saveGState()
        c.translateBy(x:x,y:y);c.scaleBy(x:r,y:r)
        c.drawRadialGradient(gradient([ink(0x001219,0.96),ink(0x02202a,0.60),ink(0x021820,0)],[0,0.54,1]),startCenter:CGPoint(x:0.1,y:-0.31),startRadius:0,endCenter:CGPoint(x:0.10,y:-0.31),endRadius:1.36,options:[])
        c.addEllipse(in:CGRect(x:-1,y:-1,width:2,height:2));c.clip()
        c.drawRadialGradient(gradient(palette.map{ink($0)},[0,0.48,0.82,1]),startCenter:CGPoint(x:-0.28,y:0.58),startRadius:0,endCenter:CGPoint(x:-0.11,y:0.24),endRadius:1.31,options:.drawsAfterEndLocation)
        c.rotate(by:0.36);c.setFillColor(ink(0xffffff,0.81))
        c.fillEllipse(in:CGRect(x:-0.33,y:0.55,width:0.38,height:0.17))
        c.setFillColor(ink(0xffffff,0.55))
        c.fillEllipse(in:CGRect(x:0.09,y:0.57,width:0.14,height:0.105))
        c.restoreGState()
    }
    ball(665,619,211,[0xff5242,0xe50723,0x8a0010,0xd62122])
    ball(411,335,158,[0xfffffa,0xf5f3dd,0xb1bbaf,0x6e9786])
    let data=NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!
    try data.write(to:URL(fileURLWithPath:path))
}
for i in [16,32,128,256,512] {
    let stem=CommandLine.arguments[1]+"/icon_\(i)x\(i)"
    try make(i,stem+".png")
    try make(2*i,stem+"@2x.png")
}
