import Foundation
import simd

// Original profile meshes in metres. The green nose uses the very same rounded
// polylines used by the contact solver, including the narrower centre jaw.
struct Vertex {
    var p: F4
    var n: F4
    var uv: F4
    init(_ p:P3,_ n:P3,_ m:Double, _ uv:V = .zero, _ aux:Double = 0) {
        self.p = F4(F3(p), Float(m))
        self.n = F4(F3(n),Float(aux))
        self.uv = F4(Float(uv.x),Float(uv.y),0,0)
    }
}
struct Mesh {
    var vertices:[Vertex] = []
    var indices:[UInt32] = []
    mutating func quad(_ a:Vertex, _ b:Vertex, _ c:Vertex, _ d:Vertex) {
        let k = UInt32(vertices.count)
        vertices.append(contentsOf:[a,b,c,d])
        indices.append(contentsOf:[k,k+1,k+2,k,k+2,k+3])
    }
    mutating func grid(_ cols:Int,_ rows:Int,_ point:(Int,Int)->Vertex) {
        let start = vertices.count
        for j in 0...rows {
            for i in 0...cols {
                vertices.append(point(i,j))
                if i>0 && j>0 {
                    let k = UInt32(start + j*(cols+1) + i)
                    let a = k-UInt32(cols+2)
                    indices.append(contentsOf:[a,a+1,k,a,k,k-1])
                }
            }
        }
    }
    static func sphere() -> Mesh {
        var m = Mesh()
        m.grid(64,40) { i,j in
            let theta = Double(i)*2*Double.pi/64
            let lat = (Double(j)/40-0.5)*Double.pi
            let n = xyz(V.dir(theta)*cos(lat),sin(lat))
            return Vertex(n*Table.r,n,8)
        }
        return m
    }
    static func scene() -> Mesh {
        var m = Mesh()
        let up = P3(0,0,1)
        let w = Table.w+0.052, l = Table.l+0.052
        m.quad(Vertex(P3(-w,-l,0),up,1),Vertex(P3(w,-l,0),up,1),
               Vertex(P3(w,l,0),up,1),Vertex(P3(-w,l,0),up,1))
        for rail in Table.rails { m.cushion(rail) }
        for i in 0..<6 { m.pocket(i) }
        return m
    }
    mutating func cushion(_ r:Rail) {
        let path = Array(Table.jaw(r,end:false).reversed())+Table.jaw(r,end:true)
        let dirs = path.indices.map { i -> V in
            let a = path[max(0,i-1)], b = path[i], c = path[min(path.count-1,i+1)]
            return ((b-a).unit+(c-b).unit).unit.perp
        }
        let profile = [V(0.014,-0.004),V(0.006,0.020),V(0.001,0.030),V(0,0.034),V(0.0015,0.0365),V(0.005,0.0388),V(0.032,0.0435),V(0.037,0.0438),V(0.041,0.041)]
        let slope = profile.indices.map { j -> V in
            let a = profile[max(0,j-1)], b = profile[j], c = profile[min(profile.count-1,j+1)]
            return ((b-a).unit+(c-b).unit).unit
        }
        grid(path.count-1,profile.count-1) { i,j in
            let p = profile[j]
            let n = dirs[i]
            return Vertex(xyz(path[i]-n*p.x,p.y),xyz(n*slope[j].y,slope[j].x),2,V(p.x,Double(i)))
        }
        let extA = abs(r.a.y) < 0.1 ? 0.009 : 0.005
        let extB = abs(r.b.y) < 0.1 ? 0.009 : 0.005
        let a = r.a-r.tangent*extA, b = r.b+r.tangent*extB
        let band:[[Double]]=[
            [0.031,0.003,3],[0.031,0.037,3],[0.038,0.0425,3],[0.041,0.0448,4],
            [0.044,0.0448,3],[0.046,0.044,3],[0.107,0.044,3],[0.1085,0.044,4],
            [0.110,0.044,3],[0.119,0.0435,3],[0.124,0.042,3],[0.128,0.0395,3],
            [0.130,0.035,3],[0.130,0.018,3],[0.130,0.015,4],[0.130,0.008,3],
            [0.126,0.003,3],[0.118,0.000,3],[0.112,-0.012,3],[0.112,-0.126,3],
            [0.105,-0.135,3],[0.101,-0.136,4],[0.096,-0.137,3],[0.03,-0.137,3]]
        for i in 1..<band.count {
            let x = band[i-1], y = band[i]
            let n = simd_normalize(xyz(r.inward*(y[1]-x[1]),y[0]-x[0]))
            func edge(_ p:V,_ h:[Double]) -> Vertex {
                Vertex(xyz(p-r.inward*h[0],h[1]),n,y[2],V(p.dot(r.tangent),h[0]),h[1])
            }
            quad(edge(a,x),edge(b,x),edge(b,y),edge(a,y))
        }
        // Polished brass caps bookend each wooden rail.
        for (p,n) in [(a,-r.tangent),(b,r.tangent)] {
            for i in 1..<band.count {
                func cap(_ h:[Double]) -> Vertex { Vertex(xyz(p-r.inward*h[0],h[1]),xyz(n),4) }
                let o = Vertex(xyz(p-r.inward*0.083,-0.04),xyz(n),4)
                quad(o,cap(band[i-1]),cap(band[i]),o)
            }
        }
    }

    mutating func pocket(_ index:Int) {
        let c = Table.pockets[index]
        let middle = index == 2 || index == 3
        let heading = middle ? copysign(Double.pi/2,c.x) : V(copysign(1,c.x),copysign(1,c.y)).yaw
        let half = (middle ? 85.0 : 113.0)*Double.pi/180
        let inner = Table.pocketRadius(index)
        // Recessed leather liner. Stitched double piping above a dark cotton net.
        let liner = [V(inner+0.001,-0.001),V(inner-0.002,-0.008),V(inner-0.006,-0.040),V(inner-0.008,-0.106),V(0.005,-0.136)]
        grid(52,liner.count-1) { i,j in
            let theta = Double(i)*2*Double.pi/52
            let n = V.dir(theta), p = liner[j]
            return Vertex(xyz(c+n*p.x,p.y),xyz(-n,0),6,V(theta,p.y))
        }
        let outer = middle ? 0.097 : 0.118
        let rim:[V] = [V(inner+0.003,-0.08),V(inner-0.003,0.006),V(inner-0.002,0.032),
                       V(inner+0.0008,0.039),V(inner+0.004,0.042),V(inner+0.009,0.044),
                       V(outer-0.009,0.0445),V(outer-0.003,0.042),V(outer+0.001,0.037),
                       V(outer+0.004,0.026),V(outer+0.004,0.005),V(outer+0.001,-0.006),V(outer-0.007,-0.017),V(outer-0.007,-0.069)]
        grid(52,rim.count-1) { i,j in
            let t = Double(i)/52
            let angle = heading + (t*2-1)*half
            let n = V.dir(angle)
            let slope = (rim[min(j+1,rim.count-1)] - rim[max(j-1,0)]).unit
            let v = rim[j]
            let point = c+n*v.x
            return Vertex(xyz(point,v.y),xyz(-n*slope.y,slope.x),5,V(angle,v.x-inner),outer-v.x)
        }
        for t in [-1.0,1.0] {
            let n = V.dir(heading+t*half)
            let center = Vertex(xyz(c+n*((inner+outer)*0.5),0.013),xyz(-n.perp*t),5)
            for j in 1..<rim.count {
                func v(_ p:V) -> Vertex { Vertex(xyz(c+n*p.x,p.y),xyz(-n.perp*t),5) }
                quad(center,v(rim[j-1]),v(rim[j]),center)
            }
        }
    }
    static func shaft() -> Mesh {
        var m = Mesh()
        let sections:[[Double]] = [
            [0,0.0002,11],[0.00035,0.002,11],[0.0013,0.00425,11],[0.002,0.00465,11],
            [0.004,0.0047,11],[0.0043,0.00472,10],[0.013,0.0048,10],[0.014,0.0048,9],
            [0.068,0.0051,9],[0.28,0.0057,9],[0.70,0.0083,9],[1.02,0.0115,9],
            [1.09,0.0121,12],[1.095,0.0121,10],[1.12,0.0121,12],
            [1.38,0.0147,12],[1.395,0.0147,10],[1.43,0.015,12],[1.443,0.012,12],[1.444,0,12]]
        for j in 1..<sections.count {
            let a=sections[j-1],b=sections[j]
            let length=b[0]-a[0],radiusChange=b[1]-a[1]
            // Sample the taper densely enough to carry a bending wave
            // through the whole shaft, including the long ash sections.
            let steps=max(1,Int(ceil(length/0.020)))
            m.grid(36,steps) { i,k in
                let theta=Double(i)*2*Double.pi/36
                let d=V.dir(theta),t=Double(k)/Double(steps)
                let radius=a[1]+t*radiusChange
                let z=a[0]+t*length
                let normal=simd_normalize(xyz(d*length,-radiusChange))
                return Vertex(xyz(d*radius,z),normal,b[2],V(theta,z))
            }
        }
        return m
    }
}
