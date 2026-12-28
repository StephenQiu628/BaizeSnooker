import Foundation

enum StudyView: Int, CaseIterable {
    case plan, next, alternative, played, ordinary
    var title: String { ["原计划","接下一杆","备选打法","实际结果","同线对照"][rawValue] }
}

extension Plan {
    /// Same pot and line, choosing a standard stroke solely to make the ball
    /// and avoid a scratch. This baseline never feeds the actual opponent.
    func ordinaryPot(_ frame:Frame) -> Plan? {
        guard pocket != nil, tactic != .bank, freeBall == nil else {return nil}
        return Opponent.pots(balls:frame.balls,target:frame.target).first {
            $0.ball == ball && $0.pocket == pocket && $0.tactic == tactic &&
            abs($0.shot.yaw - shot.yaw) < 1e-10 && $0.shot.spin.x == shot.spin.x
        }
    }
    var colour: String { Table.names[Table.value(ball)] }
    var aimLabel: String {
        if let pocket {
            let name = ["开球端左角袋","开球端右角袋","左中袋","右中袋","黑球端左角袋","黑球端右角袋"][pocket]
            return colour + (tactic == .bank ? "翻进" : "进") + name
        }
        return tactic == .escape ? "借库解" + colour : "碰" + colour + "防守"
    }
    var tip: String {
        let y = shot.spin.y
        return y < -0.57 ? "强低杆" : y < -0.16 ? "低杆" : y > 0.57 ? "强高杆" : y > 0.16 ? "高杆" : "中杆"
    }
}

extension MasterPlan {
    var shortTitle: String {
        switch reason {
        case .opening: return "开球回防"
        case .touching: return "贴球打离"
        case .freeBall: return "指定自由球"
        case .escape: return "借库解球"
        case .penalties: return "留球追分"
        case .protect: return "守住优势"
        case .cover: return "藏白球"
        case .risk: return "放弃强攻"
        case .noRoute: return "控制距离"
        case .warning: return "避免三次未中"
        default:
            if goal == .maximum { return "冲击 147" }
            if goal == .century { return "争取破百" }
            if reason == .win { return "争取超分" }
            if reason == .points { return "保留追分机会" }
            if opensReds { return "打散红球堆" }
            if twoWay { return "连攻带守" }
            if intended.tactic == .bank { return "翻袋抢攻" }
            if reason == .counter { return "拼球抢先手" }
            return next != nil ? "连续得分" : "进攻得分"
        }
    }
    var headline: String {
        if reason == .touching { return "打离" + intended.colour }
        if reason == .opening { return "薄碰外侧红球" }
        if let next { return intended.aimLabel + "，接" + next.colour }
        if intended.pocket == nil, let p = alternative, p.pocket != nil {
            return p.ball==intended.ball ? "放弃强攻，碰" + intended.colour + "回防" :
                "放弃进攻" + p.colour + "，碰" + intended.colour + "回防"
        }
        return intended.aimLabel
    }
}

private extension Prediction {
    /// Trace the white all the way to rest, including secondary contacts and
    /// multi-rail kicks. This is a separate solver copy, never a live guide.
    init(tracing sim: inout Physics) {
        let balls = sim.balls
        incoming = [balls[0].p]
        while !sim.settled {
            sim.tick()
            for e in sim.events {
                if e.kind == .ball, first == nil, let id = sim.report.first.first {
                    first = id
                    let contact = 2 * e.position - balls[id].p
                    ghost = contact
                    incoming.append(contact)
                    outgoing = [contact]
                    object = [balls[id].p]
                }
                if e.kind == .rail || e.kind == .pocket {
                    if e.id == 0 {
                        if first == nil { incoming.append(e.position) } else { outgoing.append(e.position) }
                        if e.kind == .rail { hitsRail = true }
                    } else if e.id == first {
                        object.append(e.position)
                        if e.kind == .pocket { pot = e.other }
                    }
                }
            }
            let cue = sim.balls[0]
            if let id = first {
                let b = sim.balls[id]
                if b.on && (b.p-object.last!).len > 0.024 { object.append(b.p) }
                if cue.on && (cue.p-outgoing.last!).len > 0.024 { outgoing.append(cue.p) }
            } else if cue.on && (cue.p-incoming.last!).len > 0.024 { incoming.append(cue.p) }
        }
        if sim.balls[0].on {
            let p = sim.balls[0].p
            stop = p
            if first == nil { incoming.append(p) } else { outgoing.append(p) }
        }
        if let id = first, sim.balls[id].on { object.append(sim.balls[id].p) }
    }
}

struct StudyStroke {
    let before: Frame
    let plan: Plan
    let paths: Prediction
    let after: Frame
    let ruling: Ruling
    let report: StrokeReport
    let direct: [Plan]
    let leavesSimple: Bool
    func stillOn(_ p:Plan) -> Bool {
        direct.contains { $0.ball==p.ball && $0.pocket==p.pocket }
    }
    init(_ before: Frame, _ plan: Plan) {
        self.before = before
        self.plan = plan
        var sim = Physics(balls:before.balls,shot:plan.shot)
        paths = Prediction(tracing:&sim)
        var board = before
        report = sim.report
        ruling = board.apply(sim.report,balls:sim.balls,nominated:before.target == 0 ? plan.ball : nil,
                             freeBall:plan.freeBall,direction:plan.shot.direction)
        after = board
        if ruling.points>0,board.winner==nil,!board.tieBreak {
            direct=Opponent.pots(balls:board.balls,target:board.target)
            leavesSimple=direct.contains { Opponent.isSimple($0,in:board) }
        } else {
            direct=[];leavesSimple=false
        }
    }
    var stopArea: String {
        guard let p = paths.stop else { return "袋内" }
        let end = p.y < Table.baulk ? "开球区" : p.y < -0.48 ? "棕球与蓝球之间" :
            p.y < 0.49 ? "蓝球区" : p.y < 1.13 ? "粉球区" : "黑球区"
        let side = abs(p.x) < 0.19 ? "中线附近" : (p.x < 0 ? "左侧" : "右侧")
        return end + side
    }
    var finish: String {
        if ruling.penalty > 0 { return ruling.message }
        if ruling.points > 0 {
            let run = before.run + ruling.points
            let lead = after.scores[before.turn] - after.scores[1-before.turn]
            var text = "得 \(ruling.points) 分，单杆 \(run) 分"
            if after.winner == before.turn { text += "，赢下本局" }
            else if after.tieBreak { text += "，重摆黑球" }
            else if lead > 0 && after.snookersNeeded(by:1-before.turn) > 0 { text += "，已超分" }
            return text
        }
        let prefix = plan.tactic == .escape ? "合法解到" : plan.pocket == nil ? "防守完成" : "进攻未得分"
        if after.isSnookered() { return prefix + "，做成斯诺克" }
        return prefix + (Opponent.simplePot(after) ? "，留下简单球" : "，没留简单球")
    }
    var leave: String {
        guard paths.stop != nil else { return "白球落袋，下一杆从开球区手中球开始。" }
        if after.winner != nil || after.tieBreak { return finish + "。" }
        if ruling.penalty > 0 { return finish + "。先确保合法接触，再考虑落点。" }
        if ruling.points > 0 { return "白球停在" + stopArea + "。" }
        let cue = after.balls[0].p
        let nearest = after.balls.filter { $0.on && $0.value == after.target }
            .map { ($0.p - cue).len }.min() ?? 0
        let whereTo = "白球留在" + stopArea + "。"
        if after.fullyBlocked { return whereTo + "对手看不到直线，需要借库解球。" }
        if after.isSnookered() { return whereTo + "挡住了目标球的一边，对手仍能擦到薄边。" }
        if Opponent.simplePot(after) { return whereTo + "仍给对手留下了简单进攻机会。" }
        return whereTo + String(format:"最近的目标球距白球 %.2f 米。",nearest)
    }
}

/// The views share one immutable pre-shot board. Never infer the primary
/// target (or an alternative) from what happened to fall in a pocket.
struct MasterStudy {
    let note: MasterPlan
    let planned: StudyStroke
    let next: StudyStroke?
    let alternative: StudyStroke?
    let played: StudyStroke?
    let ordinary: StudyStroke?
    var response: Plan?

    init(_ before: Frame, _ note: MasterPlan, actual: Shot? = nil) {
        self.note = note
        let intended = StudyStroke(before,note.intended)
        planned = intended
        ordinary = note.intended.ordinaryPot(before).map { StudyStroke(before,$0) }
        alternative = note.alternative.map { StudyStroke(before,$0) }
        next = intended.ruling.points > 0 && intended.after.winner == nil && !intended.after.tieBreak ?
            note.next.map { StudyStroke(intended.after,$0) } : nil
        played = actual.map { shot in
            var p = note.intended
            p.shot = shot
            return StudyStroke(before,p)
        }
    }
    func stroke(_ view: StudyView) -> StudyStroke? {
        switch view {
        case .plan: return planned
        case .next: return next
        case .alternative: return alternative
        case .played: return played
        case .ordinary: return ordinary
        }
    }
    var rationale: String {
        let p = note.intended
        let f = planned.before
        let d = (f.balls[p.ball].p - f.balls[0].p).len
        let length = String(format:"白球离%@ %.2f 米，",p.colour,d)
        switch note.reason {
        case .opening: return "薄碰红球堆外沿，尽量少散红球。白球回开球区，可以利用黄绿棕球挡住远台。"
        case .touching: return "白球已贴住目标球。向外打离，别推走贴着的球，再考虑回防距离。"
        case .freeBall: return "对方犯规后留下障碍。指定" + p.colour + "作自由球，按原目标球的分值计分。"
        case .escape:
            let n = planned.report.railsBeforeContact ?? 0
            if n == 0 { return "直接线路受阻，先尝试合法接触。找不到稳定的反弹路线时，解球仍有失误风险。" }
            return "先走 \(n) 库再碰" + p.colour + "。在确保能碰到与解完不漏球之间取舍，反弹后的路程越长，角度越难控制。"
        case .penalties:
            let n = f.snookersNeeded(by:f.turn,usingFreeBall:false)
            return "即使清台还需要约 \(n) 杆斯诺克。保留目标球，争取让对手犯规送分。"
        case .protect: return "领先已超过台面分值。控制白球，避免给追分的一方送犯规分。"
        case .cover, .risk:
            if let alt = alternative {
                let lane = alt.plan
                let span = (f.balls[lane.ball].p-f.balls[0].p).len
                let pressure = span >= Table.l ? "远台失手容易漏球。" : "失手可能漏球。"
                let shield = f.target==1 ? "彩球" : "其他球"
                return "也可打" + lane.aimLabel + "。" + pressure + (note.reason == .cover ? "借" + shield + "挡住白球，增加对方解球难度。" : "优先限制对方的下一杆进攻。")
            }
            return "没有足够稳妥的进攻路线，尝试把白球藏到非目标球后面，增加对方第一碰的难度。"
        case .warning: return "已被警告，再次未中会被判负。先找可见面积更大的目标球，宁可留攻，也不再冒险擦薄边。"
        case .noRoute: return "没找到值得进攻的路线。控制碰球厚薄和白球距离，尽量别给对方留下直接上手的机会。"
        case .win:
            if f.scores[f.turn]-f.scores[1-f.turn] <= f.remaining {
                return "打进这颗" + p.colour + "就能超分。先保证得分，再考虑高分或清台。"
            }
        case .points: return "台面分值已经接近落后分差。优先拿够彩球分值，保留直接追平或反超的机会。"
        default: break
        }
        if f.target == 8 {return "147 已完成。最后只剩 20 分金球，选最稳妥的袋口，避免白球跟袋。"}
        if f.target == 7 && f.goldOn {return "这颗黑球能完成 147。还要把白球送向开球区，给金球留下进袋角度。"}
        if f.blueDecider {return "加赛只比直接打进的蓝球。先在 D 区摆好白球，避开翻袋线路。"}
        if note.goal == .maximum {
            if f.target == 7 {return "红黑组合和前五颗彩球都已完成。打进最后的黑球就能拿到 147 分，无需再给下一杆留角度。"}
            if f.target >= 2 {
                return "十五组红黑已经拿到 120 分。现在要按顺序清彩，打进" + p.colour + "后给" + Table.names[f.target+1] + "留出进袋线。"
            }
            return "红黑组合仍有机会。优先保留 147 路线，黑球角度不好时也可以转打其他彩球。"
        }
        if note.goal == .century {
            return "单杆还差 \(100-f.run) 分破百。看准下一颗球的角度，避免为了高分彩球丢掉连续得分的机会。"
        }
        if let spare=note.insurance {
            let action=note.opensReds ? "这杆既能打开红球堆，也" : "计划红球的角度如果走丢，还"
            return action+"能留下一颗保险红球，继续打"+spare.aimLabel+"。切到下一杆看圈出的另一颗红球。"
        }
        if note.opensReds { return "借这次进攻撞开挤在一起的红球。要留意白球碰到红球堆时的厚薄，落点会随碰撞改变。" }
        if note.twoWay { return "试算偏向袋口两边的路线，失手后都不容易留下近台机会。这给进攻多留了一层保障。" }
        if p.tactic == .bank { return "比较了目标球碰库后的入袋线。速度会改变反弹角度，不能只按镜面对称点瞄准。" }
        if note.reason == .counter { return length + "这球有难度，但比较防守后的球位，仍值得抢一次先手。" }
        if note.wideLanding == true {
            return "把白球送进容错较大的区域。分别试算略大和略小两档力度，下一杆仍可用同一个袋口。"
        }
        if let alt=alternative,alt.plan.ball==p.ball && alt.plan.pocket==p.pocket {
            return "同一个进球可以用不同杆法。对比备选路线的白球落点，看看哪个角度更好衔接下一杆。"
        }
        if let alt = alternative, alt.plan.pocket == nil { return length + "也能选择回防。这条进攻线综合考虑了入袋难度和下一杆的落点。" }
        if let alt = alternative {
            return "也能选" + alt.plan.aimLabel + "。这条路线同时考虑了进袋角度、白球停位和下一杆的容错。"
        }
        return length + "先找进袋线，再调整杆法和速度，让白球在碰撞后走向合适的区域。"
    }
    /// Distance and included angle at the next object, measured from
    /// the settled cue centre to the pocket centre. This is an approximate
    /// reading for the player, not the engine's compensated aiming angle.
    private func shape(_ s:StudyStroke, for p:Plan) -> String? {
        guard let pocket=p.pocket,s.ruling.points>0,s.after.winner==nil,!s.after.tieBreak,
              let stop=s.paths.stop,s.after.balls[p.ball].on else {return nil}
        let b=s.after.balls[p.ball].p
        let v=b-stop
        let angle=acos(clamp(v.unit.dot((Table.pockets[pocket]-b).unit),-1,1))*180/Double.pi
        guard angle < 89.5 else {return nil}
        return String(format:"距%@ %.2f 米，切角约 %.0f°",p.colour,v.len,angle)
    }
    func comparison(_ s:StudyStroke,reference:StudyStroke?,includeNext:Bool=true) -> String {
        guard let a=s.paths.stop,s.ruling.penalty==0 else {return s.leave}
        let change=reference?.paths.stop.map { Int((($0-a).len*100).rounded()) }
        let prefix=change.map{ "与原落点相距 \($0) 厘米。" } ?? "白球停在"+s.stopArea+"。"
        guard s.ruling.points>0 else {return s.leave}
        if s.after.winner != nil || s.after.tieBreak {return prefix + "最后一颗黑球只需考虑进球和避免白球落袋。"}
        guard includeNext,let p=note.next,let pocket=p.pocket,s.after.balls[p.ball].on else {
            return prefix + (s.leavesSimple ? "下一杆还有简单球。" : "下一杆需要重新选球。")
        }
        let b=s.after.balls[p.ball].p
        if (b-a).unit.dot((Table.pockets[pocket]-b).unit) <= 0 {
            return prefix + "白球到了" + p.colour + "的另一侧，原定袋口已无法直切。"
        }
        guard let link=shape(s,for:p) else {return prefix + "角度太薄，原定袋口难以直切。"}
        if s.stillOn(p) {return prefix+link+"，仍有原进袋线。"}
        if let route=Opponent.inspect(p,in:s.after),let ball=route.obstruction {
            let name=Table.names[ball.value]
            let cause=route.cueBlocked ? name+"挡住白球去路" : name+"挡住"+p.colour+"的进袋线"
            return prefix+link+"。"+cause+"。"
        }
        return prefix + link + "，原路线需要重估。"
    }
    func comparisonResult(_ s:StudyStroke) -> String {
        guard s.ruling.points>0,s.after.winner==nil,!s.after.tieBreak else {return s.finish+"。"}
        if planned.ruling.points==0 {return s.finish + (s.leavesSimple ? "，下一杆有简单球。" : "，但下一杆难衔接。")}
        switch (planned.leavesSimple,s.leavesSimple) {
        case (true,false): return "原计划能留下简单球。这一杆也能进，但下一杆要打难球或转防守。"
        case (false,true): return "这一路线留下了简单球。可以再考虑得分价值、下一颗红球和失手后会漏什么。"
        case (true,true): return "两种走法都有简单球。比较下一颗球的角度，再看哪种走法更方便过渡到第三杆。"
        case (false,false): return "两种走法都没留下简单球。要考虑是否继续进攻或改做防守。"
        }
    }
    func continuation(_ s:StudyStroke) -> String {
        guard let third=note.following,s.ruling.points>0,s.after.winner==nil,!s.after.tieBreak else {return s.leave}
        let colour=Table.names[Table.value(third)]
        let ready=s.direct.contains{$0.ball==third}
        return "白球停在" + s.stopArea + "。" + (ready ? "第三杆可接" + colour + "，实战还要按停位重选。" : "第三杆计划接" + colour + "，仍要核对进袋线。")
    }
    var transition: String {
        guard let next,let link=shape(planned,for:next.plan) else { return planned.leave }
        var text = "白球到" + planned.stopArea + "，" + link + "。"
        if let id = note.following { text += "第三杆再考虑接" + Table.names[Table.value(id)] + "。" }
        else { text += "下一杆看" + next.plan.aimLabel + "的线路。" }
        return text
    }
    var result: String {
        guard let played else { return "对手尚未打完。可以先比较线路，出杆后再回来看实际结果。" }
        var text = played.finish + "。"
        if let a = planned.paths.stop,let b = played.paths.stop,played.ruling.penalty == 0 {
            let gap = Int(((a-b).len * 100).rounded())
            text += gap == 0 ? "白球距计划点不足 1 厘米。" : "白球距计划点 \(gap) 厘米。"
        }
        if let response,let expected=note.next,played.ruling.points>0 {
            if response.pocket == nil { text += "下一杆转入防守。" }
            else if response.ball != expected.ball || response.pocket != expected.pocket {
                text += "下一杆改打"+response.aimLabel+"。"
            } else { text += "下一杆沿用原路线。" }
        }
        return text
    }
}
