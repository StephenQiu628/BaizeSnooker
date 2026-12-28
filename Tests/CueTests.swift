import Foundation
import simd

/// Compile with Table.swift, CueCollection.swift and Lens.swift. No GUI or GPU required.
@main struct CueTests {
    static func main() throws {
        try cabinet()
        railClearance()
        vibration()
        let checks=address()
        print("Cue room purchases, persistence and \(checks) camera/shaft combinations passed")
    }

    static func cabinet() throws {
        var cabinet=CueCollection()
        let original=cabinet
        var balance=0,paid=0
        func debit(_ cost:Int)->Bool {
            guard cost>0,balance>=cost else {return false}
            paid+=1;balance-=cost
            return true
        }
        precondition(cabinet.isValid && cabinet.equipped==0 && cabinet.owned==[0])
        precondition(!cabinet.equip(3) && !cabinet.purchase(1,spend:debit))
        precondition(!cabinet.purchase(-1,spend:debit) && !cabinet.purchase(0,spend:debit))
        precondition(cabinet==original && paid==0)
        balance=CueDesign.all.reduce(0) {$0+$1.price}
        var palettes=Set<F4>()
        for design in CueDesign.all {
            precondition(palettes.insert(CueFinish(design.id).packed).inserted)
            if design.price>0 {
                let before=balance
                precondition(cabinet.purchase(design.id,spend:debit))
                precondition(!cabinet.purchase(design.id,spend:debit))
                precondition(balance==before-design.price)
            }
            precondition(cabinet.current==design && cabinet.isValid)
            let data=try JSONEncoder().encode(cabinet)
            let saved=try JSONDecoder().decode(CueCollection.self,from:data)
            precondition(saved==cabinet && saved.isValid)
        }
        precondition(balance==0 && paid==CueDesign.all.count-1)
        precondition(cabinet.equip(0) && cabinet.current==original.current)
        for invalid in [#"{"owned":[0,1,1],"equipped":0}"#,#"{"owned":[0],"equipped":1}"#,
                        #"{"owned":[1],"equipped":1}"#,#"{"owned":[0,900],"equipped":0}"#] {
            let tampered=try JSONDecoder().decode(CueCollection.self,from:Data(invalid.utf8))
            precondition(!tampered.isValid)
        }
    }

    static func vibration() {
        let flat=[Ball(0,.zero)]
        let camera=Lens.address(.zero,yaw:0,elevation:0.293,zoom:1,aspect:1.6)
        let screens=[camera,Lens.broadcast(aspect:1.6),Lens.overhead(aspect:1.6)]
        let dt=1.0/60
        func travel(_ shot:Shot,_ t:Double)->Double {
            let fraction=min(1,t/0.095)
            return -min(0.13,shot.speed*0.050)*fraction*(2-fraction)+pow(max(0,t-0.23)*1.68,2)
        }
        func vec(_ b:F4)->P3 { P3(Double(b.x),Double(b.y),Double(b.z)) }
        func response(_ power:Double,_ spin:V,_ t:Double?)->CueFlex? {
            let pose=CuePose(shot:Shot(power:power,spin:spin),impactTime:t)
            return CueFlex(pose,basis:pose.basis(flat,lens:camera))
        }
        precondition(CueFlex.resting.count==49 && CueFlex.resting.allSatisfy{$0 == .zero})
        for t in [nil,-dt,0,0.245,1.5] as [Double?] {precondition(response(1,.zero,t)==nil)}
        for power in [0,0.34,0.5] {precondition(response(power,V(1,0),dt)==nil)}
        var previous=0.0
        for i in 51...100 {
            let size=v2(response(Double(i)/100,.zero,dt)!.offset(0)).len
            precondition(size>previous)
            previous=size
        }
        let right=response(1,V(1,0),dt)!
        let left=response(1,V(-1,0),dt)!
        let top=response(1,V(0,1),dt)!
        let bottom=response(1,V(0,-1),dt)!
        precondition(right.offset(0).x>0.005 && right.offset(0).x == -left.offset(0).x)
        precondition(top.offset(0).y>0.005 && top.offset(0).y == -bottom.offset(0).y)
        precondition(right.offset(0.60).x<0 && right.offset(0).z>0)
        precondition(response(1,V(1,0),3*dt)!.offset(0).x < -0.0015)
        precondition(response(1,V(1,0),6*dt)!.offset(0).x > 0.001)
        let raised=[Ball(0,V(0,-Table.l+Table.r))]
        for spin in [V.zero,V(1,0),V(0,-1),V(0,1),V(0.6,-0.8)] {
            let shot=Shot(power:1,spin:spin)
            for balls in [flat,raised] {
                for step in 1...58 {
                    let time=Double(step)/240
                    let pose=CuePose(shot:shot,withdrawal:travel(shot,time),impactTime:time)
                    let basis=pose.basis(balls,lens:camera)
                    let wave=CueFlex(pose,basis:basis)!
                    let tip=wave.offset(0)
                    let z=Double(basis[0].z)+tip.y*Double(basis[3].z)+tip.z*Double(basis[1].z)
                    precondition(z>0.0052 && v2(tip).len<0.0070)
                    precondition(v2(wave.offset(wave.bridge)).len<1e-9)
                    precondition(simd_length(wave.offset(CueFlex.grip))<1e-9)
                    precondition(simd_length(wave.offset(CueFlex.length))<0.0013)
                    if time>0.18 {precondition(simd_length(tip)<0.00065)}
                    // Metal interpolates neighbouring stations; sample the
                    // midpoint of each segment against the analytic shape.
                    let table=wave.stations
                    precondition(table.count==49 && table[0].w==1)
                    for i in 0..<CueFlex.intervals {
                        let middle=vec(table[i]+table[i+1])*0.5
                        let exact=wave.offset((Double(i)+0.5)*CueFlex.length/Double(CueFlex.intervals))
                        precondition(simd_distance(middle,exact)<0.00010)
                    }
                    precondition(pose.shot==shot)
                    let view=pose.address(balls,elevation:0.293,zoom:1,aspect:1.6)
                    precondition(view.eye==Lens.address(balls[0].p,yaw:0,elevation:0.293,zoom:1,aspect:1.6).eye)
                }
            }
        }
        // Check the front edge of the rail at full power, after the flex
        // has actually deformed the cue. A static clearance test misses this.
        for gap in [0.0,0.005,0.03,0.1] {
            let white=Ball(0,V(0,-Table.l+Table.r+gap))
            for yaw in [-1.3,-0.9,-0.3,0,0.6,1.2] {
                for spin in [V.zero,V(0,-1),V(-0.6,-0.8),V(0.7,-0.7),V(1,0)] {
                    let shot=Shot(yaw:yaw,power:1,spin:spin)
                    for k in 1...14 {
                        let t=Double(k)*dt
                        let pose=CuePose(shot:shot,withdrawal:travel(shot,t),impactTime:t)
                        let basis=pose.basis([white])
                        let wave=CueFlex(pose,basis:basis)!
                        let origin=vec(basis[0]),axis=vec(basis[1])
                        for p in [V(0.0015,0.0365),V(0.005,0.0388),V(0.041,0.0448)] {
                            let along=(-Table.l-p.x-origin.y)/axis.y
                            let d=wave.offset(along)
                            let point=origin+axis*(along+d.z)+vec(basis[2])*d.x+vec(basis[3])*d.y
                            let above=(point.z-p.y)*(-axis.y)+(point.y+Table.l+p.x)*axis.z
                            precondition(above/hypot(axis.y,axis.z)>=max(0.0048,0.0047+along*0.0061))
                        }
                    }
                }
            }
        }
        for (power,spin) in [(0.34,V.zero),(0.65,V.zero),(1.0,V.zero),(1.0,V(1,0))] {
            var peak=0.0, projected=[0.0,0.0,0.0]
            for frame in 1...15 {
                let time=Double(frame)*dt
                let shot=Shot(power:power,spin:spin)
                let distance = travel(shot,time)
                let pose=CuePose(shot:shot,withdrawal:distance,impactTime:time)
                let basis=pose.basis(flat)
                guard let wave=CueFlex(pose,basis:basis) else {continue}
                let delta=wave.offset(0),p=vec(basis[0])
                let moved=p+delta.x*vec(basis[2])+delta.y*vec(basis[3])+delta.z*vec(basis[1])
                peak=max(peak,1000*v2(delta).len)
                for (index,lens) in screens.enumerated() {
                    let pixels=(lens.project(moved)!-lens.project(p)!)*V(1280,800)
                    projected[index]=max(projected[index],pixels.len)
                }
            }
            if power==1 && spin.x>0 {precondition(projected.allSatisfy{$0>1.0})}
            print(String(format:"60 Hz, power %.0f%%, side %.1f, peak %.2f mm, 1280x800 cue/TV/top %.2f / %.2f / %.2f px",
                         power*100,spin.x,peak,projected[0],projected[1],projected[2]))
        }
    }

    static func railClearance() {
        // Compare against the physical profile, including the rounded
        // cushion lip where a high bridge can graze the cloth from below.
        let profile=[V(0,0.034),V(0.0015,0.0365),V(0.005,0.0388),
                     V(0.032,0.0435),V(0.037,0.0438),V(0.041,0.0448),V(0.11,0.044)]
        for gap in [0.0,0.0001,0.001,0.01,0.09,0.31,0.80] {
            let white=Ball(0,V(0,-Table.l+Table.r+gap))
            for yaw in stride(from:-1.31,to:1.31,by:0.061) {
                for spin in [V.zero,V(0,1),V(0,-1),V(1,0),V(-1,0),V(0.6,0.8),V(-0.6,-0.8)] {
                    let pose=CuePose(shot:Shot(yaw:yaw,spin:spin))
                    let basis=pose.basis([white])
                    let start=V(Double(basis[0].y),Double(basis[0].z))
                    let axis=V(Double(basis[1].y),Double(basis[1].z))
                    for p in profile {
                        let t=(-Table.l-p.x-start.x)/axis.x
                        if t<0 || t>1.44 {continue}
                        let height=start.y+axis.y*t-p.y
                        let separation=height*(-axis.x)/axis.len
                        precondition(separation>=max(0.0048,0.0047+t*0.0061))
                    }
                }
            }
        }
    }

    /// Sweep all four cushions, both zoom levels, spin and a ball behind the
    /// white. Aim must be invariant under cosmetic changes and elevation drags.
    static func address()->Int {
        var count=0
        for rail in Table.rails {
            for distance in [0.0,0.005,0.02,0.05,0.09,0.16,0.31,0.52] {
                let white=(rail.a+rail.b)*0.5+rail.inward*(Table.r+distance)
                for cut in [-0.85,-0.19,0.0,0.23,0.72] {
                    let yaw=rail.inward.yaw+cut
                    let axis=V.dir(yaw)
                    var balls=[Ball(0,white),Ball(1,white+axis*0.6)]
                    if distance>0.5 {balls.append(Ball(2,white-axis*(Table.d+0.006)))}
                    for spin in [V.zero,V(0,1),V(0,-1),V(1,0),V(-0.6,0.8)] {
                        let shot=Shot(yaw:yaw,spin:spin)
                        let pose=CuePose(shot:shot,withdrawal:0)
                        let parts=pose.basis(balls)
                        let tip=P3(Double(parts[0].x),Double(parts[0].y),Double(parts[0].z))
                        precondition(abs(simd_distance(tip,xyz(white,Table.r))-Table.r)<1e-6)
                        if distance==0 || distance>0.5 {precondition(parts[1].z>0.05)}
                        for zoom in [1.0,1.7] {
                            var previousHeight=0.0
                            for pitch in [0.185,0.190,0.209,0.4,0.56,0.82,1.18] {
                                var lens=pose.address(balls,elevation:pitch,zoom:zoom,aspect:2.04)
                                let eye=lens.eye
                                precondition(eye.z>previousHeight)
                                previousHeight=eye.z
                                let ui=lens.project(xyz(white,Table.r))!
                                let target=lens.project(xyz(balls[1].p,Table.r))!
                                precondition(abs(ui.x-0.5)<1e-9 && abs(target.x-0.5)<1e-9 && ui.y>target.y)
                                precondition((lens.unproject(ui)!-white).len<1e-8)
                                precondition((lens.unproject(target)!-balls[1].p).len<1e-8)
                                lens.cueStyle=count % CueDesign.all.count
                                let shaft=pose.basis(balls,lens:lens)
                                let clearance=pitch-asin(Double(shaft[1].z))
                                if clearance<0.019 {precondition(shaft[1].w==0)}
                                if clearance>0.096 {precondition(shaft[1].w==1)}
                                precondition(shaft[0]==parts[0] && shaft[1].z==parts[1].z && lens.eye==eye)
                                precondition(pose.shot==shot && lens.uniforms.last==CueFinish(lens.cueStyle).packed)
                                count+=1
                            }
                        }
                    }
                }
            }
        }
        return count
    }
}
