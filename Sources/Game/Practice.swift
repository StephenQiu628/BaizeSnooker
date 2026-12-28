import Foundation

struct Grade:Codable {
    let passed:Bool
    let reason:String
    init(_ pass:Bool, _ reason:String) {self.passed=pass;self.reason=reason}
}

enum Drill:String,CaseIterable,Codable {
    case straight, middle, long, draw, bank, safety, kick, multiRail, colours, lineup, rail, golden, solo
    var title:String {
        switch self {
        case .straight:return "直线入门"
        case .middle:return "中袋薄切"
        case .long:return "远台进攻"
        case .draw:return "低杆回拉"
        case .bank:return "一库翻袋"
        case .safety:return "开球防守"
        case .kick:return "一库解球"
        case .multiRail:return "多库解球"
        case .colours:return "清彩挑战"
        case .lineup:return "围黑练习"
        case .rail:return "贴库瞄准"
        case .golden:return "金球收尾"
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
        case .kick:return "绕开蓝球，白球碰一次库后先碰红球，不犯规。"
        case .multiRail:return "白球至少碰两次库后先碰红球，不犯规。"
        case .colours:return "一杆从黄球清到黑球，连续拿下 27 分。"
        case .lineup:return "红黑交替，尝试打出 40 分以上的单杆。"
        case .rail:return "白球紧贴长库，把红球切进右侧中袋。"
        case .golden:return "从单杆 140 分起，连续打进最后的黑球和 20 分金球。"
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
        case .kick:return "先按 C 看俯视图，试着找长库上的反弹点。按 G 隐藏引导线，按 H 对照参考路线。"
        case .multiRail:return "蓝球紧贴出杆线路，先往身后的短库打。留足力量让白球绕回红球，按 H 比较路线。"
        case .colours:return "黄、绿、棕、蓝、粉、黑。进球前先看下一颗球的角度。"
        case .lineup:return "红球后可打任一彩球。把白球留在黑球附近有利于连续得分。"
        case .rail:return "上下拖动调整视线。贴库时杆尾会抬高，挡住视线的杆身会淡出。按住 Shift 微调。"
        case .golden:return "注意给底库中央的金球留角度。按 H 参考走位，按 R 重打。本练习不计赛季成绩或奖金。"
        case .solo:return "按 B 摆球，拖动任意一颗球。按 H 尝试推荐线路。"
        }
    }
    var isEscape:Bool {self == .kick || self == .multiRail}
    var single:Bool { ![.colours,.lineup,.golden,.solo].contains(self) }
    var focus:Int {self == .golden ? 21:self == .colours ? 16 : (self == .safety || self == .solo ? 15:1)}
    var index:Int { Self.allCases.firstIndex(of:self)! }
    func layout(seed:UInt64=147)->Frame {
        var f=Frame(seed:seed,special:self == .golden ? .gold:nil)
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
        case .rail:
            for i in 16...21 {f.balls[i].on=true}
            put(0,V(-Table.w+Table.r,0.79));put(1,V(0.03,0.59))
            put(20,V(0.39,1.13));put(21,V(-0.17,1.20))
        case .golden:
            f.target=7;f.run=140;f.scores[0]=140;f.high[0]=140
            put(0,V(0.32,-0.9));put(21,V(0.69,-1.52))
        case .long:straight(V(0.51,1.06),2.51)
        case .draw:straight(V(0.45,1.02),0.245)
        case .bank:put(0,V(-0.11,-0.72));put(1,V(0.318,0.16))
        case .kick:
            put(0,V(0,-0.45));put(1,V(0,1.05));put(19,V(0,0.30))
        case .multiRail:
            put(0,V(0.25,-1.36));put(1,V(0.21,1.34));put(19,V(0.25,-1.303))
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
        if self == .golden {
            if f.run==167 {return Grade(true,"黑球接金球，完成 167 分收尾")}
            if f.target==8 && f.winner==nil {return nil}
            return Grade(false,h.frame.target==8 ? "金球未进，按 R 再试":"最后的黑球未进，按 R 再试")
        }
        if isEscape {
            let n=h.report.railsBeforeContact ?? 0
            guard h.report.first==[1],self == .kick ? n==1:n>=2 else {
                return Grade(false,"首碰前吃库 \(n) 次 · "+(self == .kick ? "只用一库试试":"试试两库以上"))
            }
            if r.points>0 {return Grade(true,"\(n) 库解到，红球入袋")}
            let leave=Opponent.simplePot(f) ? "留了进攻机会，再试试控制白球":"没留简单球"
            return Grade(true,"\(n) 库解到 · "+leave)
        }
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
        if (self == .middle || self == .rail) && h.report.pockets.first != 3 {return Grade(false,"进球了，目标是右侧中袋")}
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
        if let drill,drill.isEscape {
            // Only an explicit practice hint can supply a solved escape.
            // Keep alternate cushion lines for subsequent presses of H.
            var options:[Shot]=[]
            for route in CushionSearch(balls:f.balls,target:f.target).routes() {
                guard (drill == .kick ? route.rails==1:route.rails>=2),
                      !options.contains(where:{cos($0.yaw-route.shot.yaw)>0.998}) else {continue}
                var sim=Physics(balls:f.balls,shot:route.shot)
                sim.finish()
                guard sim.report.first==[1],sim.report.railsBeforeContact==route.rails,
                      sim.report.potted.allSatisfy({$0==1}) else {continue}
                options.append(route.shot)
                if options.count==4 {break}
            }
            return options.isEmpty ? nil:options[index % options.count]
        }
        let shots = drill == .bank ? Opponent.banks(balls:f.balls,target:f.target):Opponent.pots(balls:f.balls,target:f.target)
        if drill == .rail {return shots.first(where:{$0.pocket==3})?.shot}
        if drill == .golden && f.target==8 && shots.isEmpty {
            return Opponent.banks(balls:f.balls,target:8).first?.shot
        }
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
    static func aim(_ match:Match, preferred:Int?=nil) -> Shot {
        if let s=match.draft {return s}
        let f=match.frame
        if match.drill == .straight {return plan(in:f,drill:.straight) ?? Shot()}
        if match.drill == .safety {return opener(f.balls)}
        if breakOff(f) {
            let delta = f.balls[15].p-f.balls[0].p
            return Shot(yaw:delta.yaw + asin(0.43*Table.d/delta.len),power:0.56)
        }
        guard let id=preferred ?? targets(f).first, f.balls.indices.contains(id) else {return Shot()}
        let p=f.balls[id].p-f.balls[0].p
        // Only orient the camera towards the ball. The player still chooses
        // the cut, speed and spin. A touching ball must be played away from.
        let direction=f.touching.contains(id) ? -p:p
        return Shot(yaw:direction.yaw,power:clamp(0.29+0.052*p.len,0.28,0.49))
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
    init(balls:[Ball],shot:Shot,stopAtFirstRail:Bool=false,extendedKick:Bool=false) {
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
                    if !tracking && stopAtFirstRail {
                        incoming.append(event.position)
                        return
                    }
                    if tracking {outgoing.append(event.position)}
                    else {incoming.append(event.position)}
                    if whiteRails>=(extendedKick && !tracking ? 5:2) {whiteDone=true}
                }
                if event.kind == .ball && (event.id==0 || event.other==0) {
                    if !tracking, let hit=sim.report.first.first {
                        let objectBall=balls[hit]
                        // Impact records the midpoint at the instant of contact.
                        // A high-speed cue can move several mm before the tick ends.
                        let contact=event.position*2-objectBall.p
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
