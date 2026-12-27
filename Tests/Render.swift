import AppKit
import MetalKit
#if RENDER_TEST
@main struct Test {
    static func main()throws {
        guard let dev=MTLCreateSystemDefaultDevice() else {throw GameError("No Metal device")}
        let arena=try Arena(root:URL(fileURLWithPath:"Resources"),device:dev)
        let balls=Table.rack()
        let yaw=(balls[15].p-balls[0].p).yaw
        let pose=CuePose(shot:Shot(yaw:yaw),withdrawal:0.020)
        for (name,lens,cue) in [
            ("title",Lens.portrait(aspect:1.6),nil),
            ("play",Lens.address(Table.cue,yaw:yaw,elevation:0.29,zoom:1,aspect:1.6),pose),
            ("broadcast",Lens.broadcast(aspect:1.6),nil),
            ("above",Lens.overhead(aspect:1.6),pose)
        ] {
            let image=try photo(arena,1280,800,lens,balls,cue,n:4)
            try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"/private/tmp/baize-view-"+name+".png"))
        }
        _ = try photo(arena,2304,1440,.address(Table.cue,yaw:yaw,elevation:0.29,zoom:1,aspect:1.6),balls,pose,n:20)
    }
}
#endif
