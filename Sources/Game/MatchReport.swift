import Foundation

/// A result is counted against the opponent's actual decision before delivery.
/// The human does not declare intent, so we never guess it from a miss.
struct ShotChoice:Codable {
    var id:Int
    var pocket:Int?
    var seeksCover:Bool
}
struct Outcome:Codable {
    var made=0
    var attempts=0
    var valid:Bool {(0...1_000_000_000).contains(attempts) && (0...attempts).contains(made)}
    mutating func record(_ success:Bool) {
        attempts+=1
        if success {made+=1}
    }
}
/// For this comparison only, require every direct contact to be blocked.
/// A mere edge obstruction is a rulebook snooker but can be an easy return.
struct EscapeRecord:Codable {
    var first=Outcome(),contained=Outcome(),repeatShot=Outcome()
    var valid:Bool {
        first.valid && contained.valid && repeatShot.valid && contained.attempts==first.made
    }
    mutating func record(_ h:History,after frame:Frame) {
        let clean=h.ruling.penalty==0
        if h.frame.retries>0 {repeatShot.record(clean);return}
        first.record(clean)
        if clean {
            contained.record(h.ruling.points>0 || frame.winner != nil || !Opponent.simplePot(frame))
        }
    }
}
struct MatchReport:Codable {
    var humanEscapes:EscapeRecord?
    var rivalEscapes:EscapeRecord?
    var attack=Outcome(),middle=Outcome(),bank=Outcome(),long=Outcome(),clearance=Outcome()
    var tight=Outcome(),hidden=Outcome(),cover=Outcome(),escape=Outcome()
    var valid:Bool {
        (humanEscapes?.valid ?? true) && (rivalEscapes?.valid ?? true) &&
        [attack,middle,bank,long,clearance,tight,hidden,cover,escape].allSatisfy{$0.valid} &&
        hidden.attempts == tight.attempts && cover.made<=hidden.made && cover.attempts<=hidden.attempts
    }
    mutating func observe(_ h:History,after f:Frame) {
        // A successful sudden-death blue changes only the shootout tally.
        guard !h.frame.blueDecider else {return}
        if h.frame.fullyBlocked {
            let player=h.frame.turn==0
            var record=(player ? humanEscapes:rivalEscapes) ?? EscapeRecord()
            record.record(h,after:f)
            if player {humanEscapes=record} else {rivalEscapes=record}
        }
        guard h.frame.turn==1,let tactic=h.stroke.tactic,let choice=h.stroke.choice else {return}
        let r=h.ruling
        switch tactic {
        case .direct,.middle,.bank:
            let scored=r.points>0
            let called=h.report.potted.firstIndex(of:choice.id).map{
                h.report.pockets.indices.contains($0) && h.report.pockets[$0] == choice.pocket
            } ?? false
            attack.record(scored)
            if tactic == .middle {middle.record(scored && called)}
            if tactic == .bank {bank.record(scored && called && h.report.rails.contains(choice.id))}
            if (h.frame.balls[choice.id].p-h.frame.balls[0].p).len>=Table.l {long.record(scored)}
            if h.frame.target>=2 {clearance.record(scored)}
        case .safety:
            let clean = r.points==0 && r.penalty==0 && f.winner==nil
            let snookered = clean && f.isSnookered()
            tight.record(clean && !Opponent.simplePot(f))
            hidden.record(snookered)
            if choice.seeksCover {cover.record(snookered)}
        case .escape:escape.record(r.penalty==0)
        }
    }
}
