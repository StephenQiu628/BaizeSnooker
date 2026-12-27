import AppKit
import MetalKit

func photo(_ arena:Arena, _ w:Int, _ h:Int, _ lens:Lens, _ balls:[Ball], _ pose:CuePose?, n:Int=1,drops:[Int:P3]=[:],orientation:simd_quatd?=nil,cueBalls:[Ball]?=nil)throws -> NSBitmapImageRep {
    let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
    desc.usage = [.renderTarget,.shaderRead]
    desc.storageMode = .shared
    let target=arena.device.makeTexture(descriptor:desc)!
    var total=0.0
    for _ in 0..<n {
        guard let buffer=arena.draw(target,lens:lens,balls:balls,pose:pose,drops:drops,orientation:orientation,cueBalls:cueBalls) else {throw GameError("Rendering failed.")}
        buffer.waitUntilCompleted()
        if let error=buffer.error {throw error}
        total += (buffer.gpuEndTime-buffer.gpuStartTime)*1000
    }
    if n>1 {print(w,h,"ms/frame",total/Double(n))}
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bitmapFormat:[],bytesPerRow:w*4,bitsPerPixel:32)!
    target.getBytes(rep.bitmapData!,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)
    let pixels = rep.bitmapData!
    for i in stride(from:0,to:w*h*4,by:4) {
        let blue = pixels[i]
        pixels[i] = pixels[i+2]
        pixels[i+2] = blue
    }
    return rep
}
