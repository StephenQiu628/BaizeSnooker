import Foundation
import simd

typealias F3 = SIMD3<Float>
typealias F4 = SIMD4<Float>
typealias P3 = SIMD3<Double>
func xyz(_ p:V, _ z:Double = 0) -> P3 { P3(p.x,p.y,z) }
func v2(_ p:P3) -> V { V(p.x,p.y) }

/// One sRGB palette for both the cabinet illustration and the in-play Metal cue.
/// A 24-bit colour is represented exactly by one Float in the shader constants.
struct CueFinish {
    let wood, butt, veneer, metal:Int
    init(_ id:Int) {
        switch id {
        case 1: (wood,butt,veneer,metal)=(0xc27749,0x75182b,0xec9873,0xe49c7d)
        case 2: (wood,butt,veneer,metal)=(0xffebc6,0x2d5482,0xb3e3ff,0xcbe0ef)
        case 3: (wood,butt,veneer,metal)=(0xf4bb6c,0x112f2b,0x27c59f,0xf3bd70)
        case 4: (wood,butt,veneer,metal)=(0x354359,0x0f1f40,0x55a3dc,0x9dbed1)
        case 5: (wood,butt,veneer,metal)=(0x8f5473,0x321735,0xe9ccff,0xe6c6a2)
        case 6: (wood,butt,veneer,metal)=(0x895227,0x201718,0xffc13c,0xffd262)
        default:(wood,butt,veneer,metal)=(0xd8a564,0x40251a,0xa15c34,0xd8a550)
        }
    }
    var packed:F4 {F4(Float(wood),Float(butt),Float(veneer),Float(metal))}
}

struct Lens {
    var eye: P3
    var forward: P3
    var right: P3
    var up: P3
    var scale: Double
    var aspect: Double
    var shift: V
    var focus: Double = 0.5
    var blur: Double = 0
    var ortho: Bool = false
    var style: Float = 0
    var cueStyle = 0
    private(set) var addressElevation:Double?

    init(eye:P3, heading:Double, dip:Double, angle:Double, aspect:Double, shift:V = .zero) {
        self.eye = eye
        self.right = xyz(-V.dir(heading).perp)
        self.forward = xyz(V.dir(heading)*cos(dip),-sin(dip))
        self.up = simd_cross(right,forward)
        scale = tan(angle * .pi / 360)
        self.aspect = aspect
        self.shift = shift
    }
    // Screen coordinates [0, 1] with origin at upper left. Rendering & picking share this lens.
    func project(_ p:P3) -> V? {
        let d = p - eye
        let z = simd_dot(forward,d)
        guard z > 0.009 else { return nil }
        let q = scale * (ortho ? 1 : z)
        let ndc = V(simd_dot(d,right)/(aspect*q),simd_dot(d,up)/q) + shift
        return V(0.5 + ndc.x*0.5,0.5 - ndc.y*0.5)
    }
    func unproject(_ unit:V,z:Double = Table.r) -> V? {
        let ndc = V(unit.x*2-1,1-unit.y*2)-shift
        let d = (right*(ndc.x*aspect)+up*ndc.y)*scale
        let origin = ortho ? eye+d : eye
        let ray = ortho ? forward : forward+d
        guard ray.z < -0.001 else { return nil }
        return v2(origin+ray*((z-origin.z)/ray.z))
    }

    static let whiteOffset=0.259
    static func address(_ p:V, yaw:Double, elevation:Double, zoom:Double, aspect:Double) -> Lens {
        let down = clamp(elevation,0.185,1.18)
        let arm = 0.702 + 0.98 * pow(down,1.8)
        let eye = xyz(p - V.dir(yaw)*(arm*cos(down)), Table.r+arm*sin(down))
        let angle = 43.5 / zoom
        let tilt = down - atan(tan(angle * .pi / 360)*whiteOffset)
        var lens = Lens(eye:eye,heading:yaw,dip:tilt,angle:angle,aspect:aspect)
        lens.focus = arm + 0.1
        lens.addressElevation = down
        return lens
    }
    static func overhead(aspect:Double, padding:Double = 0.74) -> Lens {
        var lens = Lens(eye:P3(0,0,4.5),heading:-.pi/2,dip:.pi/2,angle:45,aspect:aspect,shift:V(0,0.026))
        lens.ortho = true
        lens.scale = max((Table.l+0.205)/(aspect*0.95),(Table.w+0.17)/padding)
        return lens
    }
    static func broadcast(aspect:Double) -> Lens {
        let angle = 38.0
        let dip = 1.106
        let distance = max(2.38/aspect,1.26) / tan(angle * .pi / 360) + 0.55
        var lens = Lens(eye:P3(cos(dip)*distance,0,sin(dip)*distance),heading:-.pi/2,dip:dip,angle:angle,aspect:aspect,shift:V(0,0.10))
        lens.focus = distance
        return lens
    }
    static func portrait(aspect:Double, phase:Double = 0) -> Lens {
        let yaw = 0.395 + phase * 0.08
        let target = V(-0.01,0.947)
        let dip = 0.235 + phase*0.04
        let distance = max(0.244,0.366/aspect)
        var lens = Lens(eye:xyz(target-V.dir(yaw)*(distance*cos(dip)),Table.r+distance*sin(dip)),
                        heading:yaw, dip:dip,angle:41,aspect:aspect,shift:V(0.427, -0.11))
        lens.focus = distance - 0.036
        lens.blur = 1
        return lens
    }
    var uniforms: [F4] {
        [F4(F3(eye),Float(scale)),F4(F3(forward),Float(aspect)), F4(F3(right),Float(shift.x)),
         F4(F3(up),Float(shift.y)), F4(Float(focus),Float(blur),ortho ? 1:0,style),
         F4(Float(Table.w),Float(Table.l),Float(Table.r),Float(Table.baulk)),CueFinish(cueStyle).packed]
    }
}

/// Two damped transverse modes plus a small longitudinal recoil, in cue-local
/// metres. This is a post-impact rendering model. The sub-millisecond pressure
/// wave is not sampled as a 60 Hz animation; the visible ring-down is band-limited.
/// Physical basis: Rod Cross, "Cue and ball deflection (or 'squirt') in billiards",
/// and D. Alciatore's high-speed footage at drdavepoolinfo.com/faq/cue/vibration/.
struct CueFlex {
    static let length=1.444
    static let grip=1.215
    static let intervals=48       // 49 stations shared with Uniforms.flex in Arena.metal
    static let resting=[F4](repeating:.zero,count:intervals+1)
    let bridge:Double
    private let first,second:V
    private let recoil:Double

    init?(_ pose:CuePose,basis:[F4]) {
        guard let t=pose.impactTime,t>0,t<0.245,pose.shot.power>0.50 else {return nil}
        let shaftZ=Double(basis[1].z),upZ=Double(basis[3].z)
        let follow=clamp(-pose.withdrawal,0,0.13)
        // The shaft slides through the front hand. The back hand follows
        // the grip. A raised cue leaves a shorter, stiffer free overhang.
        bridge=0.243+follow-0.064*shaftZ
        func ease(_ x:Double)->Double {
            let u=clamp(x,0,1)
            return u*u*(3-2*u)
        }
        let speed=pose.shot.speed/Shot(power:1).speed
        let drive=ease((pose.shot.power-0.50)*2)*(0.65+0.35*speed)
        let impulse=drive*(1-0.44*shaftZ)*ease((0.245-t)/0.055)
        let spin=pose.shot.spin
        let centred=1-ease(spin.len/0.27)
        // Off-centre hits push the tip away from the rotating white. For
        // a straight power stroke the bridge absorbs a small vertical kick.
        let kick=spin*0.0071+V(0,0.0038*centred)
        let phase=t*2*Double.pi*(1+0.11*shaftZ)
        var a=kick*(impulse*exp(-14*t)*sin(12.15*phase))
        var b=(kick*0.22+V(0.0012*centred,0))*(impulse*exp(-26*t)*sin(20.75*phase))
        recoil=0.0024*impulse*exp(-32*t)*sin(16.25*phase)
        // A low draw stroke may follow through close to the cloth. Limit
        // bending at the cloth without lifting the camera or the whole cue.
        let downward = -(a.y+b.y)*upZ
        let room=max(0,Double(basis[0].z)+shaftZ*recoil-0.0053)
        if downward>room {
            let scale=room/downward
            a.y*=scale
            b.y*=scale
        }
        first=a;second=b
    }

    /// The free tip has zero bending moment and shear. Each mode passes
    /// through both hands with continuous slope; the tapered, heavy butt
    /// receives a small opposite displacement beyond the grip.
    func offset(_ z:Double)->P3 {
        let d=clamp(z,0,Self.length)
        let modes:V
        if d<bridge {
            let u=d/bridge
            let quartic=u*u*u*u
            modes=V(1-1.20*u+0.20*quartic,1-1.52*u+0.52*quartic)
        } else if d<Self.grip {
            let span=Self.grip-bridge
            let u=(d-bridge)/span
            let slopes=V(-0.40,0.56)*(1-u)-V(0.115,0.24)*u
            modes=slopes*(u*(1-u)*span/bridge)
        } else {
            let x=d-Self.grip
            modes=V(0.115,0.24)*(x/bridge)
        }
        let transverse=first*modes.x+second*modes.y
        let free=max(0,1-d/Self.grip)
        return xyz(transverse,recoil*free*free)
    }

    var stations:[F4] {
        (0...Self.intervals).map {i in
            F4(F3(offset(Double(i)*Self.length/Double(Self.intervals))),1)
        }
    }
}

struct CuePose {
    var shot: Shot
    var withdrawal = 0.0
    var alpha: Double = 1
    var impactTime:Double? = nil

    // Keep the camera under the player's control. The physical clearance of
    // the cue is solved independently, without modifying yaw, spin or power.
    func address(_ balls:[Ball],elevation:Double,zoom:Double,aspect:Double) -> Lens {
        Lens.address(balls[0].p,yaw:shot.yaw,elevation:elevation,zoom:zoom,aspect:aspect)
    }

    // Cross-section of the cushion nose and wood surround in Mesh.cushion.
    private static let railTop=[V(0,0.034),V(0.0015,0.0365),V(0.005,0.0388),
                                V(0.032,0.0435),V(0.037,0.0438),V(0.041,0.0448),V(0.110,0.0448)]
    // Reserve room for the taper sliding over the support on follow-through,
    // and for the free end bending after a hard shot. Reserve this at address
    // so changing power never makes the cue jump as it reaches the ball.
    private static func clearance(_ depth:Double)->Double {
        let d=max(0,depth)
        return 0.0058+0.0072*d+0.0044*max(0,1-d/0.25)
    }
    private func shaft(_ balls:[Ball]) -> (tip:P3,axis:P3,right:P3) {
        let centre = xyz(balls[0].p,Table.r)
        let along = V.dir(shot.yaw), right = xyz(-along.perp)
        let offset = shot.spin*0.48
        let reach = sqrt(max(0,1-offset.len2))
        // Rotate the contact patch with the cue so the tip still touches the
        // sphere when bridging high over a cushion or another ball.
        func pose(_ pitch:Double)->(tip:P3,axis:P3,right:P3) {
            let axis = xyz(-along*cos(pitch),sin(pitch))
            let up = simd_cross(axis,right)
            let tip = centre + Table.r*(axis*reach + right*offset.x + up*offset.y)
            return (tip,axis,right)
        }
        func clears(_ pitch:Double)->Bool {
            let (tip,axis,_) = pose(pitch)
            // A vertical height check misses the underside of a steeply
            // raised cue. Use perpendicular distance in the rail cross-section.
            func clearsRail(_ coordinate:Double,_ direction:Double,_ boundary:Double)->Bool {
                let toward=abs(direction)
                let gap=boundary-copysign(1,direction)*coordinate
                guard toward>1e-10,gap<1.445*toward else {return true}
                let length=hypot(toward,axis.z)
                for p in Self.railTop {
                    let distance=gap+p.x
                    let height=tip.z-p.y
                    let depth=(toward*distance-axis.z*height)/(length*length)
                    guard depth<1.445 else {continue}
                    let separation=(distance*axis.z+height*toward)/length
                    let radius=Self.clearance(depth)
                    if separation<radius {return false}
                }
                return true
            }
            guard clearsRail(tip.x,axis.x,Table.w),clearsRail(tip.y,axis.y,Table.l) else {return false}
            for ball in balls.dropFirst() where ball.on {
                let delta = xyz(ball.p,Table.r)-tip
                let depth = simd_dot(delta,axis)
                let margin=Table.r+Self.clearance(depth)
                if depth > 0,depth < 1.445,simd_length_squared(delta-axis*depth) < margin*margin {
                    return false
                }
            }
            return true
        }
        var low=0.048, high=1.23
        if clears(low) {return pose(low)}
        for _ in 0..<10 {
            let mid=0.5*(low+high)
            if clears(mid) {high=mid} else {low=mid}
        }
        return pose(high)
    }

    func basis(_ balls:[Ball],lens:Lens?=nil) -> [F4] {
        let (tip,axis,right)=shaft(balls)
        let up = simd_cross(axis,right)
        // A steep bridge leaves less follow-through before the ferrule
        // reaches the cloth. This affects only the rendered shaft.
        let limit=(0.0065-tip.z)/max(0.001,axis.z)
        let travel=(impactTime ?? 0)>0 ? max(withdrawal,limit):withdrawal
        let base = tip + axis*travel
        // At a low eye angle a raised shaft can cross the target or even
        // intersect the camera. Feather it out, preserving a translucent tip.
        var opacity=1.0, centreSlope=0.0
        if let lens,let elevation=lens.addressElevation {
            let release=clamp((impactTime ?? 0)/0.035,0,1)
            centreSlope=lens.scale*Lens.whiteOffset*(1-release)
            let gap = elevation - asin(axis.z)
            let u = clamp((gap-0.020)/0.075,0,1)
            opacity = u*u*(3-2*u)
        }
        return [F4(F3(base),Float(alpha)),F4(F3(axis),Float(opacity)),
                F4(F3(right),Float(lens?.cueStyle ?? 0)),F4(F3(up),Float(centreSlope))]
    }
}
