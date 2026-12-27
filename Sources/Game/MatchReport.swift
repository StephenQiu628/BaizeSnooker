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
struct MatchReport:Codable {
    var attack=Outcome(),middle=Outcome(),bank=Outcome(),long=Outcome(),clearance=Outcome()
    var tight=Outcome(),hidden=Outcome(),cover=Outcome(),escape=Outcome()
    var valid:Bool {
        [attack,middle,bank,long,clearance,tight,hidden,cover,escape].allSatisfy{$0.valid} &&
        hidden.attempts == tight.attempts && cover.made<=hidden.made && cover.attempts<=hidden.attempts
    }
    mutating func observe(_ h:History,after f:Frame) {
        guard let tactic=h.stroke.tactic,let choice=h.stroke.choice else {return}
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
