import Foundation

struct Grade:Codable {
    let passed:Bool
    let reason:String
    init(_ pass:Bool, _ reason:String) {self.passed=pass;self.reason=reason}
}

enum Drill:String,CaseIterable,Codable {
    case straight, middle, long, draw, bank, safety, colours, lineup, solo
    var title:String {
        switch self {
        case .straight:return "直线入门"
        case .middle:return "中袋薄切"
        case .long:return "远台进攻"
        case .draw:return "低杆回拉"
        case .bank:return "一库翻袋"
        case .safety:return "开球防守"
        case .colours:return "清彩挑战"
        case .lineup:return "围黑练习"
        case .solo:return "自由练球"
        }
    }
    var objective:String {
        switch self {
        case .straight:return "把正前方的红球送进底袋，避免白球跟进。"
        case .middle:return "从侧面切红球，把它送进右侧中袋。"
        case .long:return "从开球区打进底袋。用 Shift 微调方向。"
        case .draw:return "打进红球，让白球退到起点后方至少 10 厘米。"
        case .bank:return "让红球先碰库，再进入任意一个袋口。"
        case .safety:return "薄碰外侧红球，让白球停在开球线后，不进球。"
        case .colours:return "一杆从黄球清到黑球，连续拿下 27 分。"
        case .lineup:return "红黑交替，尝试打出 40 分以上的单杆。"
        case .solo:return "完整 15 红练习。随时重打，或在俯视图自由摆球。"
        }
    }
    var tip:String {
        switch self {
        case .straight:return "按空格试打已对准的第一杆。拖动力度条，观察白球能跟多远。"
        case .middle:return "瞄准红球背离中袋的一侧。金线表示目标球路线。"
        case .long:return "按住 Z 放大，按住 Shift 用方向键小幅修正。"
        case .draw:return "点白球控件下半部，加大力度，让倒旋保持到碰撞时。"
        case .bank:return "按 H 查看翻袋路线。改变力度，观察库边反弹角度的变化。"
        case .safety:return "按 C 看全台。注意白球吃库后的方向和速度。"
        case .colours:return "黄、绿、棕、蓝、粉、黑。进球前先看下一颗球的角度。"
        case .lineup:return "红球后可打任一彩球。把白球留在黑球附近有利于连续得分。"
        case .solo:return "按 B 摆球，拖动任意一颗球。按 H 尝试推荐线路。"
        }
    }
    var single:Bool { ![.colours,.lineup,.solo].contains(self) }
    var focus:Int {self == .colours ? 16 : (self == .safety || self == .solo ? 15:1)}
    var index:Int { Self.allCases.firstIndex(of:self)! }
    func layout(seed:UInt64=147)->Frame {
        var f=Frame(seed:seed)
        if self == .solo || self == .safety {return f}
        f.inHand=false
        for i in 1..<22 {f.balls[i].on=false}
        func put(_ i:Int, _ p:V){ f.balls[i] = Ball(i,p) }
        func straight(_ p:V,_ length:Double) {
            put(1,p);put(0,p-(Table.pockets[5]-p).unit*length)
        }
        switch self {
        case .straight:straight(V(0.45,1.02),0.53)
        case .middle:put(0,V(-0.37,-0.42));put(1,V(0.31,0))
        case .long:straight(V(0.51,1.06),2.51)
        case .draw:straight(V(0.45,1.02),0.245)
        case .bank:put(0,V(-0.11,-0.72));put(1,V(0.318,0.16))
        case .colours:
            f.target=2
            for i in 16...21 {f.balls[i].on=true}
            put(0,Table.spot(2)-(Table.pockets[1]-Table.spot(2)).unit*0.47)
        case .lineup:
            for i in 16...21 {f.balls[i].on=true}
            for i in 1...7 {put(i,V(0,1.38-0.062*Double(i-1)))}
            for i in 8...15 {put(i,V(0,0.802-0.092*Double(i-8)))}
            put(0,V(-0.295,1.243))
        default:break
        }
        return f
    }
    func evaluate(history h:History,after f:Frame,count:Int)->Grade? {
        let p=h.report.potted.contains(1)
        let r=h.ruling
        if self == .solo {
            guard f.winner != nil else {return nil}
            let cleared = !f.balls.dropFirst().contains(where:{$0.on}) && r.penalty==0
            return Grade(cleared,(cleared ? "清台完成" : "本局结束") + " · 最高单杆 \(f.high[0]) 分")
        }
        if r.penalty>0 {return Grade(false,r.message)}
        if self == .safety {
            guard !p && h.report.potted.isEmpty else {return Grade(false,"有球落袋，再试一次薄碰。")}
            let ok=f.balls[0].p.y<=Table.baulk
            return Grade(ok, ok ? "白球回到开球区":"白球没回到开球区")
        }
        if self == .colours || self == .lineup {
            let goal=self == .colours ? 27:40
            if f.high[0]>=goal {return Grade(true,"单杆 \(f.high[0]) 分，完成目标")}
            if r.points==0 || f.winner != nil {return Grade(false,"本次单杆 \(h.frame.run) 分，目标 \(goal) 分")}
            return nil
        }
        guard p else {return Grade(false,"红球未进，按 R 重打这一杆")}
        if self == .draw {
            let back = (h.frame.balls[0].p-f.balls[0].p).dot(h.stroke.shot.direction)
            let cm = Int((back*100).rounded())
            return Grade(back >= 0.10, cm>0 ? "白球回拉 \(cm) 厘米" : "红球已进，白球没有退回起点")
        }
        if self == .bank && !h.report.rails.contains(1) {return Grade(false,"红球直进了，试试先碰库")}
        if self == .middle && h.report.pockets.first != 3 {return Grade(false,"进球了，目标是右侧中袋")}
        if (self == .straight || self == .long) && h.report.pockets.first != 5 {return Grade(false,"进球了，目标是右侧底袋")}
        return Grade(true,self == .bank ? "翻袋成功":"红球入袋")
    }
}
enum Coach {
    static func opener(_ balls:[Ball]) ->Shot {
        let d=balls[15].p-balls[0].p
        var shot=Shot(yaw:d.yaw+asin(Table.d*0.65/d.len),power:Shot.power(forSpeed:3.85),spin:V(0.65,0))
        shot.yaw+=0.012*shot.spin.x
        return shot
    }
    static func plan(in f:Frame, drill:Drill?, index:Int=0) -> Shot? {
        if drill == .safety || (drill == .solo && f.balls==Table.rack()) {return opener(f.balls)}
        let shots = drill == .bank ? Opponent.banks(balls:f.balls,target:f.target):Opponent.pots(balls:f.balls,target:f.target)
        if drill == .draw {
            var s=Shot(yaw:(f.balls[1].p-f.balls[0].p).yaw)
            s.spin = V(0,-0.88)
            for j in 31...75 {
                s.power=Double(j)/100.0
                var p=Physics(balls:f.balls,shot:s);p.finish()
                if p.report.potted == [1] && (f.balls[0].p-p.balls[0].p).dot(s.direction) > 0.18 {return s}
            }
        }
        if drill == .straight || drill == .long {return shots.first(where:{$0.pocket==5})?.shot}
        if drill == .middle {return shots.first(where:{$0.pocket==3})?.shot}
        if shots.isEmpty {return nil}
        return shots[index % shots.count].shot
    }
    static func aim(_ match:Match) -> Shot {
        if let s=match.draft {return s}
        let f=match.frame
        if match.drill == .straight {return plan(in:f,drill:.straight) ?? Shot()}
        if match.drill == .safety {return opener(f.balls)}
        if f.inHand && f.target==1 && f.balls[15].on && f.balls[15].p.y>0.93 {
            let delta = f.balls[15].p-f.balls[0].p
            return Shot(yaw:delta.yaw + asin(0.43*Table.d/delta.len),power:0.56)
        }
        let id=targets(f).first ?? 1
        let p=f.balls[id].p-f.balls[0].p
        let angle=p.yaw
        return Shot(yaw:angle,power:clamp(0.29+0.052*p.len,0.28,0.49))
    }
    static func targets(_ f:Frame, free:Int?=nil)->[Int] {
        if let free {return [free]}
        let origin=f.balls[0].p
        var sorted:[(Int,Double)]=[]
        for ball in f.balls where ball.on && ball.id != 0 &&
            (f.target==0 ? ball.value>1 : ball.value==f.target) {
            let dir = ball.p-origin
            var score=dir.len-Double(ball.value)*0.045
            for other in f.balls where other.on && other.id>0 && other.id != ball.id {
                let v=other.p-origin
                if v.dot(dir)>0 && v.dot(dir)<dir.len2 &&
                    abs(v.dot(dir.unit.perp)) < Table.d-0.00002 {score+=4;break}
            }
            sorted.append((ball.id,score))
        }
        return sorted.sorted{$0.1<$1.1}.map{$0.0}
    }
}

// Guides run an unmodified copy of the stroke solver; never snap a competitive
// attempt to a pocket and never inject corrective impulses after contact.
struct Prediction {
    var incoming:[V]=[]
    var outgoing:[V]=[]
    var object:[V]=[]
    var first:Int?
    var ghost:V?
    var pot:Int?
    var stop:V?
    var hitsRail=false
    init(balls:[Ball],shot:Shot) {
        var sim=Physics(balls:balls,shot:shot)
        incoming=[balls[0].p]
        var tracking=false,whiteRails=0, objectRails=0
        var whiteDone=false,objectDone=false
        var i=0
        while !sim.settled && i<3700 {
            sim.tick();i+=1
            let p=sim.balls[0].p
            for event in sim.events {
                if event.kind == .rail && event.id==0 {
                    whiteRails+=1;hitsRail=true
                    if tracking {outgoing.append(event.position)}
                    else {incoming.append(event.position)}
                    if whiteRails>=2 {whiteDone=true}
                }
                if event.kind == .ball && (event.id==0 || event.other==0) {
                    if !tracking, let hit=sim.report.first.first {
                        let objectBall=balls[hit]
                        let contact=objectBall.p+(p-objectBall.p).unit*Table.d
                        first=hit; ghost=contact
                        incoming.append(contact);outgoing=[contact];object=[objectBall.p]
                        tracking=true
                    } else {whiteDone=true}
                } else if let id=first, event.kind == .ball && (event.id==id || event.other==id) {objectDone=true}
                if let id=first,event.kind == .rail && event.id==id {
                    objectRails+=1;object.append(event.position)
                    if objectRails>1 {objectDone=true}
                }
                if event.kind == .pocket {
                    if event.id==first && !objectDone {pot=event.other;object.append(event.position);objectDone=true}
                    if event.id==0 {
                        if tracking {outgoing.append(event.position)}
                        else {incoming.append(event.position)}
                        whiteDone=true
                    }
                }
            }
            if !tracking {
                if whiteDone {break}
            } else {
                if !whiteDone && (p-outgoing.last!).len>0.037 {outgoing.append(p)}
                if let id=first,!objectDone {
                    let next=sim.balls[id].p
                    if (next-object.last!).len>0.043 {object.append(next)}
                    if sim.balls[id].v == .zero && sim.balls[id].roll == .zero {object.append(next);objectDone=true}
                }
                if objectDone && whiteDone {break}
            }
        }
        if sim.balls[0].on && !whiteDone {
            stop=sim.balls[0].p
            if tracking {outgoing.append(sim.balls[0].p)}
            else {incoming.append(sim.balls[0].p)}
        }
    }
}
