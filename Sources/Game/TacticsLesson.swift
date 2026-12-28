import Foundation

/// Five legal scoreless break-offs chosen to illustrate different decisions.
/// No pots, routes, names, or outcomes are supplied to the planner.
struct TacticsLesson {
    let title: String
    let prompt: String
    let frame: Frame

    static let examples = [
        TacticsLesson(27,"远台攻守","先在特鲁姆普和塞尔比之间切换。看同一颗红球，一种打算接黑，另一种尝试藏白。"),
        TacticsLesson(5710,"角袋、中袋和翻袋","看奥沙利文选哪边中袋，再换到希金斯。注意两人瞄准的红球和碰库路线。"),
        TacticsLesson(1691,"打开红球堆","比较丁俊晖和奥沙利文的白球路线。看谁碰开了红球，谁保留了现成的机会。"),
        TacticsLesson(4595,"同一颗红球的两种走法","比较丁俊晖与特鲁姆普。目标球和袋口相同，击点和速度怎样改变下一颗彩球？"),
        TacticsLesson(5943,"给下一杆留角度","比较进中袋和进底袋后的角度。看停球位置，再判断自己愿不愿意接这颗彩球。")
    ]

    init(_ id:Int,_ name:String,_ advice:String) {
        let (cue,shot)=Self.breakOff(id)
        var f=Frame(seed:UInt64(id))
        let placed=f.place(cue)
        precondition(placed)
        var sim=Physics(balls:f.balls,shot:shot)
        sim.finish()
        let ruling=f.apply(sim.report,balls:sim.balls,direction:shot.direction)
        precondition(ruling.penalty==0 && ruling.points==0 && f.turn==1)
        title=name
        prompt=advice
        frame=f
    }

    /// Select without carrying any delivered errors to the match or to
    /// another player. Everyone at this table has the same overall skill.
    static func consider(_ frame:Frame,as pro:Pro,skill:Double=0.84) -> MasterStudy? {
        let pick=Opponent.decision(frame:frame,skill:skill,style:pro.style,seed:frame.visitKey,profile:pro.profile)
        guard let note=pick.insight else {return nil}
        var board=frame
        if let placement=note.intended.cuePlacement {board.place(placement)}
        return MasterStudy(board,note)
    }

    static func breakOff(_ index: Int) -> (V, Shot) {
        var state = UInt64(index)
        func draw() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / 9007199254740992
        }
        let wing = draw() > 0.5 ? 1.0 : -1.0
        let cue = V(wing * (0.12 + draw()*0.11), Table.baulk - 0.05 - draw()*0.11)
        let edge = -1.4 + draw()*2.3
        let outside = Table.rack()[wing > 0 ? 15 : 11].p - cue
        let yaw = outside.yaw + wing * asin(edge * Table.d / outside.len)
        let speed = 2.2 + draw()*3.6
        let spin = V(wing * (draw()*1.2 - 0.4), draw()*1.2 - 0.5)
        return (cue, Shot(yaw: yaw + 0.012*spin.x, power: Shot.power(forSpeed:speed), spin:spin))
    }
}
