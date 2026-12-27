import Foundation
import simd

typealias F3 = SIMD3<Float>
typealias F4 = SIMD4<Float>
typealias P3 = SIMD3<Double>
func xyz(_ p:V, _ z:Double = 0) -> P3 { P3(p.x,p.y,z) }
func v2(_ p:P3) -> V { V(p.x,p.y) }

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

    static func address(_ p:V, yaw:Double, elevation:Double, zoom:Double, aspect:Double) -> Lens {
        let down = clamp(elevation,0.185,1.18)
        let arm = 0.702 + 0.98 * pow(down,1.8)
        let eye = xyz(p - V.dir(yaw)*(arm*cos(down)), Table.r+arm*sin(down))
        let angle = 43.5 / zoom
        let tilt = down - atan(tan(angle * .pi / 360)*0.259)
        var lens = Lens(eye:eye,heading:yaw,dip:tilt,angle:angle,aspect:aspect)
        lens.focus = arm + 0.1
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
         F4(Float(Table.w),Float(Table.l),Float(Table.r),Float(Table.baulk))]
    }
}

struct CuePose {
    var shot: Shot
    var withdrawal = 0.0
    var alpha: Double = 1

    /// When a rail or a ball forces the cue butt up, the eye still needs
    /// to be above the shaft. Keep the player's preferred height for open
    /// shots. Picking, guides and the 3D scene all share this same camera.
    func address(_ balls:[Ball],elevation:Double,zoom:Double,aspect:Double) -> Lens {
        let axis=shaft(balls).axis
        let clearance=atan2(axis.z,hypot(axis.x,axis.y))+0.085
        return Lens.address(balls[0].p,yaw:shot.yaw,elevation:max(elevation,clearance),
                            zoom:zoom,aspect:aspect)
    }
    private func shaft(_ balls:[Ball]) -> (tip:P3,axis:P3,right:P3) {
        let b = balls[0].p
        let along = V.dir(shot.yaw)
        let u = -along.perp
        let offset = shot.spin*0.48
        let contact = b + Table.r*(u*offset.x - along*sqrt(1-offset.len2))
        let tip = xyz(contact,Table.r*(1+offset.y))
        var slope = 0.048
        // Lift the butt to clear rail and any ball behind the white.
        for i in 1..<balls.count where balls[i].on {
            let v = contact - balls[i].p
            let back = v.dot(along)
            let lateral = v.dot(u)
            let margin = 0.034
            if abs(lateral)<margin && back > 0 && back<1.43 {
                slope = max(slope, (Table.r + sqrt(margin*margin-lateral*lateral) - tip.z) / max(0.018,back))
            }
        }
        let ray = -along
        let dx = (copysign(Table.w,ray.x) - contact.x) / ray.x
        let dy = (copysign(Table.l,ray.y) - contact.y) / ray.y
        let rail = max(0.02,min(dx,dy))
        if rail < 1.45 { slope = max(slope, (0.059-tip.z)/rail) }
        let axis = simd_normalize(xyz(-along,min(1.1,slope)))
        return (tip,axis,xyz(u))
    }

    func basis(_ balls:[Ball]) -> [F4] {
        let (tip,axis,right)=shaft(balls)
        let up = simd_cross(axis,right)
        let base = tip + axis*withdrawal
        return [F4(F3(base),Float(alpha)),F4(F3(axis),0),F4(F3(right),0),F4(F3(up),0)]
    }
}
