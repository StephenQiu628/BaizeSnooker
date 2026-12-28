import Foundation

/// A response describes something that actually happened on the table. Both
/// players are evaluated by the same rules, without referring to skill or aim.
enum Appreciation: String, CaseIterable {
    case longPot, thinCut, tightCut, bank, escapePot, position, safety, escape
    case fifty, century, decidingBlack, clearance
    var major: Bool { self == .century || self == .decidingBlack || self == .clearance }
    var gain: Double {
        switch self {
        case .safety, .escape, .position: return 0.142
        case .century, .decidingBlack, .clearance: return 0.205
        case .bank, .escapePot: return 0.184
        default: return 0.164
        }
    }
}

/// Short-lived information for exactly one delivery. Ignore jaw rattles,
/// rolling contacts along a cushion and repeated solver contacts at one point.
struct Audience {
    private var firstHit: V?
    private var beforeHit = 0
    private var afterHit = 0
    private var lastRail: V?
    private var objectBanks: [Int:V] = [:]
    private var responded = false
    private var checkedPot = false

    mutating func observe(_ e: Impact) {
        switch e.kind {
        case .ball:
            if e.id == 0 && firstHit == nil { firstHit=e.position }
        case .rail:
            guard e.speed > 0.105 else {return}
            if e.id == 0 {
                if let lastRail, (e.position-lastRail).len < 0.125 {return}
                lastRail=e.position
                if firstHit == nil {beforeHit+=1} else {afterHit+=1}
            } else if e.speed > 0.19, Table.pockets.allSatisfy({($0-e.position).len>0.155}) {
                objectBanks[e.id]=e.position
            }
        case .pocket: break
        }
    }

    /// Run a value copy forward only at the first drop. A later scratch or
    /// wrong colour cancels the cheer. Do not settle, score or alter live play.
    mutating func dropped(_ live: Physics, from f: Frame, stroke: Stroke) -> Appreciation? {
        guard !responded, !checkedPot, let id=live.report.potted.first,
              let pocket=live.report.pockets.first, id != 0 else {return nil}
        checkedPot=true
        var end=live
        end.finish()
        var final=f
        let ruling=final.apply(end.report,balls:end.balls,nominated:stroke.nominated,
                               freeBall:stroke.freeBall,direction:stroke.shot.direction)
        if f.blueDecider && final.bluePots[f.turn]>f.bluePots[f.turn] {
            responded=true
            return .clearance
        }
        guard ruling.penalty==0, ruling.points>0 else {return nil}
        let reaction=pot(id, pocket:pocket, from:f, report:end.report, points:ruling.points, after:final)
        responded = reaction != nil
        return reaction
    }

    private func pot(_ id:Int, pocket:Int, from f:Frame, report:StrokeReport, points:Int, after final:Frame) -> Appreciation? {
        let total=f.run+points
        if f.run<100 && total>=100 {return .century}
        if (f.goldOn && total==147) || (f.target==8 && total==167) {return .clearance}
        if final.winner==f.turn && f.target==7 {
            if f.tieBreak || abs(f.scores[0]-f.scores[1])<=7 {return .decidingBlack}
            if total>=27 {return .clearance}
        }
        if f.run<50 && total>=50 {return .fifty}

        // Avoid treating an accidental red in a split as an aimed cut.
        guard report.first.contains(id) else {return nil}
        if beforeHit>0 && f.isSnookered() {return .escapePot}
        let white=f.balls[0].p, obj=f.balls[id].p, goal=Table.pockets[pocket]
        if let rail=objectBanks[id], (obj-rail).len>0.14, (rail-goal).len>0.30 {return .bank}
        guard beforeHit==0 else {return nil}
        let outgoing=goal-obj
        let incoming=obj-outgoing.unit*Table.d-white
        let a=incoming.len, b=outgoing.len
        // A hanger stays easy over most of the length of the table.
        guard b>0.27, a>0.10 else {return nil}
        let cosine=incoming.unit.dot(outgoing.unit)
        guard cosine>0.05 else {return nil}
        if cosine<0.67 && b>0.51 && a>0.37 {return .thinCut}
        if (a>1.80 && b>0.54) || (b>1.98 && a>0.56) || a*b>1.84 {return .longPot}
        let railDistance=min(Table.w-abs(white.x),Table.l-abs(white.y))-Table.r
        let margin=a*b/max(0.32,cosine)
        if margin>1.59 || (railDistance<0.060 && margin>1.06) {return .tightCut}
        return nil
    }

    /// A good leave can only be judged once the last moving ball stops.
    mutating func stopped(_ h:History, after f:Frame) -> Appreciation? {
        guard !responded, h.ruling.penalty==0, f.winner==nil, !f.inHand,
              let hit=firstHit, !h.report.first.isEmpty else {return nil}
        responded=true
        let from=h.frame, start=from.balls[0].p, finish=f.balls[0].p
        if h.ruling.points>0 {
            let pull=(start-finish).dot(h.stroke.shot.direction)
            let draw=h.stroke.shot.spin.y < -0.42 && pull>0.46
            let around=afterHit>=3 && (finish-hit).len>1.05
            if (draw || around) && Opponent.simplePot(f) {return .position}
            return nil
        }
        guard h.report.potted.isEmpty else {return nil}
        let escaped=beforeHit>0 && from.isSnookered()
        // Require a real obstruction through the middle of every legal
        // target as well as the official extreme-edge test. A grazed edge
        // alone doesn't make a crowd-pleasing safety.
        if (afterHit>0 || escaped || (finish-hit).len>0.70),
           f.isSnookered() && Self.hidden(f) {return .safety}
        if escaped && beforeHit>=2 && !Opponent.simplePot(f) {return .escape}
        return nil
    }

    private static func hidden(_ f:Frame) -> Bool {
        let cue=f.balls[0].p
        func on(_ b:Ball)->Bool { f.target == 0 ? (2...7).contains(b.value) : b.value==f.target }
        for target in f.balls where target.id>0 && target.on && on(target) {
            let line=target.p-cue, dir=line.unit
            let blocked=f.balls.contains { b in
                guard b.id>0, b.on, !on(b) else {return false}
                let v=b.p-cue, x=v.dot(dir)
                return x>0 && x<line.len && abs(v.dot(dir.perp))<Table.d*0.87
            }
            if !blocked {return false}
        }
        return true
    }
}
