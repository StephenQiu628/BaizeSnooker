import AppKit
import simd

/// Match and fitting share the exact same pullback and follow-through curves.
extension CuePose {
    static func backswing(_ shot:Shot,time:Double,duration:Double)->Double {
        let distance=0.034+0.204*shot.power
        let draw=duration-0.119
        if time<draw {return 0.021+distance*(0.5-0.5*cos(.pi*time/draw))}
        let k=clamp((time-draw)/0.119,0,1)
        return (distance+0.021)*(1-k*k)
    }
    static func follow(_ shot:Shot,time:Double)->Double {
        let distance=min(0.13,shot.speed*0.050)
        let finish=min(1,time/0.095)
        return -distance*finish*(2-finish) + pow(max(0,time-0.23)*1.68,2)
    }
}

/// A short view of contact on an isolated table. No Match is created and no
/// frame can be posted to the player's journal, even if the app quits mid-shot.
final class CueTrial {
    let layout:Frame = {
        var f=Frame(seed:147)
        for i in 1..<f.balls.count {f.balls[i].on=false}
        f.inHand=false
        f.balls[0].p=V(-0.16,0.62)
        f.balls[1]=Ball(1,V(-0.16,1.39))
        return f
    }()
    var orientation=simd_quatd(angle:0.45,axis:simd_normalize(P3(1,1,1)))
    var camera=0
    var preset=2
    var slow=true
    private(set) var time:Double?
    private(set) var physics:Physics?
    var balls:[Ball] {physics?.balls ?? layout.balls}
    var stroke:Shot {
        switch preset {
        case 0:return Shot(power:0.34)
        case 1:return Shot(power:1)
        default:return Shot(power:1,spin:V(0.87,-0.29))
        }
    }
    private var windup:Double {0.39+0.16*stroke.power}
    var pose:CuePose {
        if let t=physics?.report.time {
            return CuePose(shot:stroke,withdrawal:CuePose.follow(stroke,time:t),impactTime:t)
        }
        let offset=time.map {CuePose.backswing(stroke,time:$0,duration:windup)} ?? 0.021
        return CuePose(shot:stroke,withdrawal:offset)
    }

    func reset(play:Bool=false) {
        orientation=simd_quatd(angle:0.45,axis:simd_normalize(P3(1,1,1)))
        time=play ? 0:nil;physics=nil
    }
    func step(_ dt:Double,audio:MatchAudio) {
        guard let previous=time else {return}
        let now=previous+dt
        time=now
        guard now>=windup else {return}
        if physics==nil {
            physics=Physics(balls:layout.balls,shot:stroke)
            audio.listenerYaw=0
            audio.strike(stroke)
        }
        // Slow only the contact phase. Let the solver advance at its own
        // fixed step, so all three lenses see exactly the same path.
        let t=(now-windup)*(slow ? 0.20:1)
        if t>=0.38 {reset();return}
        while let sim=physics,!sim.settled,sim.report.time+Physics.step<=t {
            Play.rollMarker(&orientation,ball:sim.balls[0])
            physics?.tick()
            if let sound=physics?.events.max(by:{$0.speed<$1.speed}) {audio.impact(sound)}
        }
    }
    func lens(_ aspect:Double,finish:Int)->Lens {
        if camera==2 {
            var view=pose.address(layout.balls,elevation:0.265,zoom:1,aspect:aspect)
            view.cueStyle=finish
            return view
        }
        let grip=camera==0
        let basis=pose.basis(layout.balls)
        func vector(_ line:F4)->P3 {P3(Double(line.x),Double(line.y),Double(line.z))}
        let target=grip ? vector(basis[0])+vector(basis[1])*1.206:xyz(layout.balls[0].p-V(0,0.094),Table.r)
        let yaw=grip ? 1.815:-1.14
        let dip=grip ? 1.425:0.49
        let angle=29.0
        let distance=max(grip ? 0.43:0.32,(grip ? 0.539:0.465)/(2*aspect*tan(angle * .pi/360)))
        let ray=xyz(V.dir(yaw)*cos(dip),-sin(dip))
        var view=Lens(eye:target-ray*distance,heading:yaw,dip:dip,angle:angle,aspect:aspect)
        view.focus=distance;view.cueStyle=finish
        return view
    }
}

extension Overlay {
    func fittingAction(_ id:String) {
        let g=game
        guard g.page == .cueRoom,g.roomConfirm==nil else {return}
        if id=="fit.enter" {
            g.fitting=CueTrial()
            g.audio.volume=g.settings.soundLevel
        } else if let trial=g.fitting {
            switch id {
            case "fit.back":g.fitting=nil;g.audio.stop()
            case "fit.shoot":
                if trial.camera==0 {trial.camera=1}
                trial.reset(play:true)
            case "fit.speed":trial.slow.toggle();trial.reset()
            case "fit.left","fit.right":
                let n=CueDesign.all.count
                g.roomSelection=(g.roomSelection+(id=="fit.left" ? n-1:1))%n
            case "fit.next":trial.camera=(trial.camera+1)%3
            default:
                guard let n=Int(id.suffix(1)),(0...2).contains(n) else {return}
                if id.hasPrefix("fit.camera.") {trial.camera=n}
                if id.hasPrefix("fit.shot.") {trial.preset=n;trial.reset()}
            }
        }
        g.switchPage(.cueRoom)
    }
    func fittingPanel(_ trial:CueTrial) {
        guard let cue=CueDesign.find(game.roomSelection) else {return}
        let cx=centerX
        fade(rect(0,0,w,170),[Ink.deep.a(0.94),Ink.deep.a(0)],vertical:true)
        fade(rect(0,h-204,w,204),[Ink.deep.a(0),Ink.deep.a(0.92)],vertical:true)
        button("fit.back",rect(35,35,161,44),"返回球杆室","chevron.left",.small)
        card(rect(cx-207,22,414,76),Ink.deep.a(0.89),15,Ink.gold.a(0.35))
        button("fit.left",rect(cx-196,33,48,54),"","chevron.left",.link)
        button("fit.right",rect(cx+148,33,48,54),"","chevron.right",.link)
        label(cue.name,cx,46,25,Ink.paper,.serif,.center,spacing:2)
        label(cue.title,cx,77,16,Ink.gold,.brand,.center,spacing:1)
        label("免费试杆   ·   不计成绩",w-36,57,15,Ink.paper,.medium,.right)
        let y=h-81
        // In the player's lens the shaft runs down the centre of the
        // screen. Keep the timing readout and key hints clear of the cue.
        let caption=trial.camera==2 ? cx+307:cx
        if trial.time==nil {
            let line=trial.camera==0 ? cue.materials:"←  →   换杆      ·      C   切换机位      ·      空格   试打"
            label(line,caption,y-68,16,Ink.paper,.medium,.center,width:480)
        } else {
            let ms=Int(((trial.physics?.report.time ?? 0)*1000).rounded())
            let status=trial.physics==nil ? "运杆":"触球后  \(ms) ms"
            label(status,caption,y-68,17,Ink.paper,.number,.center)
        }
        card(rect(cx-557,y-39,1114,78),Ink.deep.a(0.94),15,Ink.line)
        for (i,title) in ["后把","杆头","击球"].enumerated() {
            button("fit.camera.\(i)",rect(cx-541+87*Double(i),y-23,81,46),title,nil,
                   trial.camera==i ? .chosen:.link)
        }
        stroke(cx-266,y-14,0,28)
        for (i,title) in ["轻推","重杆","重杆加塞"].enumerated() {
            button("fit.shot.\(i)",rect(cx-249+103*Double(i),y-23,98,46),title,nil,
                   trial.preset==i ? .chosen:.link)
        }
        stroke(cx+78,y-14,0,28)
        button("fit.speed",rect(cx+101,y-23,160,46),trial.slow ? "慢放  0.2×":"原速  1×","speedometer",.secondary)
        button("fit.shoot",rect(cx+279,y-23,260,46),trial.time==nil ? "试打    空格":"重新试打    空格",
               "arrow.up.right",.primary)
    }
}
