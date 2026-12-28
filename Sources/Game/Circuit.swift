import Foundation

/// An immutable event ledger. The live draw is moved here exactly once.
/// Prize, titles and season standings all come from this same set of results.
struct CircuitResult: Codable, Equatable {
    let year: Int
    let eventIndex: Int
    let full: Bool
    let rounds: [[CircuitTie]]

    var event: CircuitEvent { CareerCircuit.calendar[eventIndex] }
    var champion: Int { rounds.last?.first?.winner ?? -1 }
    var qualified: Bool { rounds.first?.contains(where: { $0.hasPlayer }) == true }
    var skipped: Bool { rounds.contains(where: { row in row.contains(where: { $0.walkover }) }) }
    var place: String {
        if !qualified { return "未入围" }
        if champion==0 { return "冠军" }
        let stage=rounds.lastIndex { row in row.contains(where: { $0.hasPlayer }) } ?? 0
        if skipped { return stage==0 ? "退赛":"\(event.roundName(stage))退赛" }
        return ["亚军","四强","八强","16 强","32 强"][rounds.count-stage-1]
    }

    var bonus: Int {
        rounds.reduce(0) { total, row in
            guard let tie=row.first(where: { $0.hasPlayer }),
                  let i=tie.ids.firstIndex(of:0) else { return total }
            return total + tie.golds[i]*CircuitEvent.goldBonus
        }
    }

    var prize: Int { payouts[0]+bonus }

    /// Placement earnings indexed by roster ID. A walkover on debut earns
    /// nothing. A player retiring after a win retains the place already won.
    var payouts: [Int] {
        var amounts=Array(repeating:0,count:Pro.all.count+1)
        let scale=event.prizes
        for (stage,row) in rounds.enumerated() {
            for tie in row where !(stage==0 && tie.walkover) {
                let loser=tie.ids[0]==tie.winner ? tie.ids[1]:tie.ids[0]
                amounts[loser]=scale[stage]
            }
        }
        amounts[champion]=scale[rounds.count]
        return amounts
    }
}

struct CareerCircuit: Codable, Equatable {
    let seed: UInt64
    let firstYear: Int
    private(set) var full: Bool
    private(set) var year: Int
    private(set) var eventIndex = 0
    private(set) var results: [CircuitResult] = []
    private var live: [[CircuitTie]] = []
    private(set) var spent = 0

    init(seed: UInt64 = .random(in: .min ... .max), full: Bool = false, year: Int = 2026) {
        self.seed=seed
        self.full=full
        firstYear=min(9_998,max(1900,year))
        self.year=firstYear
        openEvent()
    }

    var event: CircuitEvent { Self.calendar[eventIndex] }
    var years: [Int] { Array((firstYear...year).reversed()) }
    var finished: Bool { live.isEmpty }
    var settlement: CircuitResult? { finished ? results.last:nil }
    var rounds: [[CircuitTie]] { settlement?.rounds ?? live }
    var champion: Int? { settlement?.champion }
    var qualified: Bool { rounds.first?.contains(where: { $0.hasPlayer }) == true }
    var stage: Int {
        rounds.lastIndex { row in row.contains(where: { $0.hasPlayer }) } ?? max(0,rounds.count-1)
    }

    /// Spending is lifetime, whereas the season and rolling lists are dated.
    var wallet: Int { results.reduce(0) { $0+$1.prize }-spent }
    @discardableResult mutating func withdraw(_ amount: Int) -> Bool {
        guard amount>0, amount<=wallet else { return false }
        spent+=amount
        return true
    }

    private var draw: CircuitDraw { CircuitDraw(seed:seed,year:year,index:eventIndex,full:full) }

    var playerMatch: CircuitMatch? {
        guard !finished else { return nil }
        let r=stage
        guard let tie=live[r].first(where:{ $0.hasPlayer && !$0.done }),
              let id=tie.ids.first(where:{ $0>0 }), let pro=Pro.byID(id) else { return nil }
        return CircuitMatch(matchKey:tie.matchKey,stage:r,opponent:pro,bestOf:tie.bestOf,
                            roundSkill:draw.skill(pro,at:r))
    }

    /// Only the current edition is eligible to own the live or just-completed
    /// Match in the journal. A stale callback after advancing cannot post.
    func playerTie(matchKey: UInt64) -> CircuitTie? {
        for row in rounds {
            if let tie=row.first(where:{ $0.matchKey==matchKey && $0.hasPlayer }) { return tie }
        }
        return nil
    }

    private mutating func openEvent() {
        let order=Self.admissionOrder(event,history:results[...],year:year)
        live=draw.bracket(order)
        if !qualified { settle(from:0) }
    }

    /// A format change preserves the draw. The caller also checks that there
    /// is no Match suspended between shots of the very first frame.
    @discardableResult mutating func setFull(_ value: Bool) -> Bool {
        if value==full { return true }
        guard finished || !live[0].contains(where:{ $0.started }) else { return false }
        full=value
        if !finished { openEvent() }
        return true
    }

    @discardableResult mutating func advance() -> Bool {
        guard finished else { return false }
        if eventIndex+1 == Self.calendar.count {
            guard year<9_999 else { return false }
            year+=1
            eventIndex=0
        } else { eventIndex+=1 }
        openEvent()
        return true
    }

    /// An explicit withdrawal never generates fictional player frames.
    @discardableResult mutating func skip() -> Bool {
        guard let match=playerMatch, let i=live[match.stage].firstIndex(where:{ $0.hasPlayer }) else { return false }
        live[match.stage][i].walkover=true
        settle(from:match.stage)
        return true
    }

    /// Called at frame end, with cumulative Match totals in [human, CPU]
    /// order. It is safe to post only the final report of a multi-frame tie.
    @discardableResult mutating func record(matchKey: UInt64, frames: [Int], high: [Int], centuries: [Int],
                                           maximums: [Int] = [0,0], golds: [Int] = [0,0]) -> Bool {
        guard let match=playerMatch, match.matchKey==matchKey,
              let slot=live[match.stage].firstIndex(where:{ $0.hasPlayer }) else { return false }
        let r=match.stage
        let old=live[r][slot]
        func ordered(_ values: [Int]) -> [Int] {
            old.ids[0]==0 ? values:Array(values.reversed())
        }
        var tie=old
        tie.frames=ordered(frames)
        tie.high=ordered(high)
        tie.centuries=ordered(centuries)
        tie.maximums=ordered(maximums)
        tie.golds=ordered(golds)
        guard tie.valid(rule:event.rule), tie.follows(old) else { return false }
        live[r][slot]=tie
        if !tie.done {
            advanceTables(r,progress:tie.playedFrames)
        } else if tie.winner==0 && r+1<live.count {
            advanceTables(r,progress:nil)
        } else {
            settle(from:r)
        }
        return true
    }

    private mutating func advanceTables(_ r: Int, progress: Int?) {
        let simulator=draw
        for i in live[r].indices {
            let tie=simulator.simulate(live[r][i],stage:r,progress:progress)
            live[r][i]=tie
            if r+1<live.count { live[r+1][i/2].ids[i%2]=tie.winner ?? -1 }
        }
    }

    private mutating func settle(from r: Int) {
        for next in r..<live.count { advanceTables(next,progress:nil) }
        results.append(CircuitResult(year:year,eventIndex:eventIndex,full:full,rounds:live))
        live=[]
    }
}
