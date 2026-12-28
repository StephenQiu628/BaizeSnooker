import Foundation

/// An offline demonstration, independent of the player's match and journal.
/// The only inputs are one legal break-off (BreakBuildingTests layout 10003)
/// and a reproducible game seed. The AI must find and make every pot afresh.
/// Do not use this selected example when measuring ordinary scoring rates.
enum MaximumLesson {
    static let playerID = 10
    static let seed: UInt64 = 15991538061693046191

    static func simulate() -> [History] {
        guard let pro=Pro.byID(playerID) else {return []}
        let m=Match(.exhibition,Rival(pro),0,seed:seed)
        let (cue,opening)=TacticsLesson.breakOff(10003)
        guard m.frame.place(cue) else {return []}
        var first=Physics(balls:m.frame.balls,shot:opening)
        first.finish()
        m.resolve(first,Stroke(shot:opening))
        guard m.frame.scores==[0,0],m.cpuTurn,m.frame.maximumLive else {return []}
        for _ in 0..<36 where m.cpuTurn {
            let decision=Opponent.decision(frame:m.frame,skill:m.rival.skill,style:m.rival.style,
                                           seed:m.sequence,profile:pro.profile)
            let p=decision.plan
            if let spot=p.cuePlacement,!m.frame.place(spot) {break}
            var sim=Physics(balls:m.frame.balls,shot:p.shot)
            sim.finish()
            let choice=ShotChoice(id:p.ball,pocket:p.pocket,seeksCover:decision.seeksCover)
            m.resolve(sim,Stroke(shot:p.shot,nominated:m.frame.target==0 ? p.ball:nil,freeBall:p.freeBall,
                                 tactic:p.tactic,choice:choice,insight:decision.insight))
        }
        return m.studies ?? []
    }

    static func isMaximum(_ shots:[History])->Bool {
        shots.count==36 && shots.enumerated().allSatisfy { i,h in
            let points = i<30 ? (i.isMultiple(of:2) ? 1:7) : (i-28)
            return h.frame.maximumLive && h.frame.turn==1 && h.ruling.penalty==0 && h.ruling.points==points
                && h.report.potted.count==1 && h.report.potted.first.map(Table.value)==points
        }
    }
}
