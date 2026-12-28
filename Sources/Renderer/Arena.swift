import AppKit
import MetalKit
import simd

private final class ObjectBuffer {
    let vertices, indices:MTLBuffer
    let count:Int
    init(_ mesh:Mesh,_ device:MTLDevice) throws {
        guard let vertex = device.makeBuffer(bytes:mesh.vertices,length:mesh.vertices.count*MemoryLayout<Vertex>.stride),
              let index = device.makeBuffer(bytes:mesh.indices,length:mesh.indices.count*4) else { throw GameError("显存不足，球桌暂时无法载入。") }
        self.vertices=vertex;self.indices=index;count=mesh.indices.count
    }
    func draw(_ encoder:MTLRenderCommandEncoder,instances:Int=1) {
        encoder.setVertexBuffer(vertices,offset:0,index:0)
        encoder.drawIndexedPrimitives(type:.triangle,indexCount:count,indexType:.uint32,indexBuffer:indices,indexBufferOffset:0,instanceCount:instances)
    }
}
final class Arena {
    let device:MTLDevice
    let queue:MTLCommandQueue
    private let mesh, background, resolve, lacquer, whiteReveal: MTLRenderPipelineState
    private let depthTest, behindSurface: MTLDepthStencilState
    private let seats, branding:MTLTexture
    private let atelier:MTLTexture?
    private let table, ball, cue:ObjectBuffer
    private var depth, multi, scene:MTLTexture?
    private let samples:Int
    static func brand() throws -> CGImage {
        let w=1536, h=256
        guard let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { throw GameError("无法绘制场馆标志。") }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
        func label(_ s:String,_ center:Double,_ font:NSFont,_ color:NSColor,_ spacing:Double){
            let attr: [NSAttributedString.Key:Any] = [.font:font,.foregroundColor:color,.kern:spacing]
            let n=s as NSString, size = n.size(withAttributes:attr)
            n.draw(at:NSPoint(x:center-size.width*0.5,y:0.5*(Double(h)-size.height)),withAttributes:attr)
        }
        let gold=NSColor(srgbRed:1,green:0.83,blue:0.48,alpha:1)
        label("BAIZE",405,NSFont(name:"Baskerville-SemiBold",size:99) ?? .boldSystemFont(ofSize:92),gold,18)
        gold.setFill()
        CGRect(x:683,y:88,width:3,height:80).fill()
        label("SNOOKER",1059,.systemFont(ofSize:64,weight:.medium),.white,15)
        guard let image=ctx.makeImage() else { throw GameError("无法创建场馆贴图。") }
        return image
    }
    init(root:URL,device:MTLDevice) throws {
        self.device=device
        guard let queue=device.makeCommandQueue() else {throw GameError("无法建立 Metal 绘制队列。")}
        self.queue=queue
        let loader = MTKTextureLoader(device:device)
        let options: [MTKTextureLoader.Option:Any]=[.SRGB:false,.generateMipmaps:true,.origin:MTKTextureLoader.Origin.topLeft]
        let source=try String(contentsOf:root.appendingPathComponent("Arena.metal"),encoding:.utf8)
        let graphic=try? loader.newTexture(URL:root.appendingPathComponent("CueAtelier.png"),options:options)
        self.atelier=graphic
        let flags=graphic==nil ? "":"#define BAIZE_ATELIER 1\n"
        let lib=try device.makeLibrary(source:flags+source,options:nil)
        let samples = device.supportsTextureSampleCount(4) ? 4:1
        self.samples=samples
        func render(_ v:String,_ f:String,_ msaa:Bool=true,blend:Bool=false)throws->MTLRenderPipelineState {
            let desc=MTLRenderPipelineDescriptor()
            desc.label=f;desc.vertexFunction=lib.makeFunction(name:v);desc.fragmentFunction=lib.makeFunction(name:f)
            desc.colorAttachments[0].pixelFormat = .bgra8Unorm
            if blend,let colour=desc.colorAttachments[0] {
                colour.isBlendingEnabled=true
                colour.sourceRGBBlendFactor = .sourceAlpha
                colour.destinationRGBBlendFactor = .oneMinusSourceAlpha
                // Scene alpha retains the lens blur mask for the resolve pass.
                colour.sourceAlphaBlendFactor = .zero
                colour.destinationAlphaBlendFactor = .one
            }
            desc.rasterSampleCount=msaa ? samples:1
            if msaa {desc.depthAttachmentPixelFormat = .depth32Float}
            return try device.makeRenderPipelineState(descriptor:desc)
        }
        self.mesh=try render("meshVS","shade")
        self.lacquer=try render("meshVS","cueShade",blend:true)
        self.whiteReveal=try render("meshVS","hiddenWhite",blend:true)
        self.background=try render("flatVS","backdrop")
        self.resolve=try render("flatVS","resolve",false)
        let depth=MTLDepthStencilDescriptor()
        depth.isDepthWriteEnabled=true;depth.depthCompareFunction = .less
        guard let test=device.makeDepthStencilState(descriptor:depth) else {throw GameError("无法建立深度缓冲。")}
        self.depthTest=test
        depth.isDepthWriteEnabled=false;depth.depthCompareFunction = .greater
        guard let behind=device.makeDepthStencilState(descriptor:depth) else {throw GameError("无法建立白球遮挡缓冲。")}
        self.behindSurface=behind
        self.seats=try loader.newTexture(URL:root.appendingPathComponent("Arena.png"),options:options)
        self.branding=try loader.newTexture(cgImage:Arena.brand(),options:options)
        self.table=try ObjectBuffer(.scene(),device)
        self.ball=try ObjectBuffer(.sphere(),device)
        self.cue=try ObjectBuffer(.shaft(),device)
    }
    private func attachments(_ w:Int,_ h:Int)->Bool {
        if scene?.width == w && scene?.height == h && depth != nil && (samples==1 || multi != nil) {return true}
        func target(_ format:MTLPixelFormat,_ count:Int)->MTLTexture? {
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:w,height:h,mipmapped:false)
            d.textureType = count>1 ? .type2DMultisample:.type2D
            d.sampleCount=count
            d.storageMode = .private
            d.usage = count>1 || format == .depth32Float ? [.renderTarget] : [.renderTarget,.shaderRead]
            return device.makeTexture(descriptor:d)
        }
        depth=target(.depth32Float,samples)
        multi=samples>1 ? target(.bgra8Unorm,samples) : nil
        scene=target(.bgra8Unorm,1)
        return depth != nil && scene != nil && (samples==1 || multi != nil)
    }
    @discardableResult
    func draw(_ target:MTLTexture, lens:Lens, balls:[Ball], pose:CuePose?, drops:[Int:P3] = [:], orientation:simd_quatd? = nil, cueBalls:[Ball]? = nil, drawable:CAMetalDrawable? = nil, completion:(() -> Void)? = nil)->MTLCommandBuffer? {
        guard attachments(target.width,target.height),let depth,let scene,
              let cmd=queue.makeCommandBuffer(), (22...23).contains(balls.count) else {return nil}
        var data=lens.uniforms
        let basis=pose?.basis(cueBalls ?? balls,lens:lens) ?? Array(repeating:.zero,count:4)
        data += basis
        data += pose.flatMap{CueFlex($0,basis:basis)}?.stations ?? CueFlex.resting
        for (i,p) in Table.pockets.enumerated() {data.append(F4(Float(p.x),Float(p.y),Float(Table.pocketRadius(i)),0))}
        for b in balls {
            let p = drops[b.id] ?? xyz(b.p,Table.r)
            data.append(F4(F3(p),(b.on || drops[b.id] != nil) ? 1:0))
        }
        // Metal has a fixed 23-slot layout. Pad the unused gold-ball slot
        // before the spin basis so the marked white works in every discipline.
        for _ in balls.count..<23 {data.append(.zero)}
        let q=orientation ?? simd_quatd(angle:0,axis:P3(0,0,1))
        for axis in [P3(1,0,0),P3(0,1,0),P3(0,0,1)] {
            data.append(F4(F3(q.act(axis)),orientation != nil ? 1:0))
        }
        let size=data.count*MemoryLayout<F4>.stride
        let pass=MTLRenderPassDescriptor()
        let color=pass.colorAttachments[0]!
        color.texture=multi ?? scene
        color.loadAction = .dontCare
        color.storeAction=samples>1 ? .multisampleResolve:.store
        if samples>1 {color.resolveTexture=scene}
        pass.depthAttachment.texture=depth;pass.depthAttachment.loadAction = .clear;pass.depthAttachment.storeAction = .dontCare
        guard let encoder=cmd.makeRenderCommandEncoder(descriptor:pass) else {return nil}
        encoder.setFrontFacing(.counterClockwise)
        encoder.setVertexBytes(data,length:size,index:1);encoder.setFragmentBytes(data,length:size,index:1)
        encoder.setFragmentTexture(seats,index:0)
        encoder.setFragmentTexture(branding,index:1)
        encoder.setRenderPipelineState(background)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        encoder.setRenderPipelineState(mesh)
        encoder.setDepthStencilState(depthTest)
        table.draw(encoder)
        ball.draw(encoder,instances:balls.count)
        if lens.addressElevation != nil,let pose,pose.impactTime==nil,balls[0].on,drops[0] == nil {
            // Only pixels of the white hidden by a rear rail or ball. All
            // object balls in front keep their normal depth ordering.
            encoder.setRenderPipelineState(whiteReveal)
            encoder.setDepthStencilState(behindSurface)
            ball.draw(encoder)
            encoder.setDepthStencilState(depthTest)
        }
        if pose != nil {
            if let atelier {encoder.setFragmentTexture(atelier,index:3)}
            encoder.setRenderPipelineState(lacquer)
            cue.draw(encoder)
        }
        encoder.endEncoding()
        let out=MTLRenderPassDescriptor()
        out.colorAttachments[0].texture=target
        out.colorAttachments[0].loadAction = .dontCare
        out.colorAttachments[0].storeAction = .store
        guard let fin=cmd.makeRenderCommandEncoder(descriptor:out) else {return nil}
        fin.setRenderPipelineState(resolve)
        fin.setFragmentBytes(data,length:size,index:1)
        fin.setFragmentTexture(scene,index:0)
        fin.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        fin.endEncoding()
        if let drawable {cmd.present(drawable)}
        if let completion {cmd.addCompletedHandler { _ in completion() }}
        cmd.commit()
        return cmd
    }
}
