import Foundation

enum CircuitMetric: String, CaseIterable {
    case money, world, prize, centuries, high, maximums, golds, titles
}

struct CircuitStats: Equatable {
    let id: Int
    var money=0, world=0, prize=0, bonus=0
    var centuries=0, high=0, maximums=0, golds=0
    var played=0, wins=0, titles=0

    fileprivate mutating func add(_ tie: CircuitTie, side: Int, settled: Bool) {
        high=max(high,tie.high[side])
        centuries+=tie.centuries[side]
        maximums+=tie.maximums[side]
        golds+=tie.golds[side]
        if settled {
            let award=tie.golds[side]*CircuitEvent.goldBonus
            bonus+=award
            prize+=award
        }
        // A no-show awards advancement, not a match played. A player who
        // retires after playing one or more frames does incur a match loss.
        if tie.done && tie.playedFrames>0 {
            played+=1
            if tie.winner==id { wins+=1 }
        }
    }

    fileprivate func value(_ metric: CircuitMetric) -> Int {
        switch metric {
        case .money: return money
        case .world: return world
        case .prize: return prize
        case .centuries: return centuries
        case .high: return high
        case .maximums: return maximums
        case .golds: return golds
        case .titles: return titles
        }
    }
}

struct CircuitAchievement: Equatable {
    let title: String
    let detail: String
    let unlocked: Bool
    let progress: String

    fileprivate init(_ title: String, _ detail: String, _ count: Int, _ goal: Int = 1) {
        self.title=title
        self.detail=detail
        unlocked=count>=goal
        progress="\(count) / \(goal)"
    }
}

/// Count back the latest ranking results when totals are level. Invitation
/// earnings never seed the next draw, even as a tiebreaker. Before the first
/// result the pro ID order is used, with the new local entrant last.
private struct CircuitRace {
    var totals=Array(repeating:0,count:Pro.all.count+1)
    var countback: [[Int]]=[]

    init(_ history: ArraySlice<CircuitResult>, year: Int, rolling: Bool) {
        for result in history.suffix(CareerCircuit.calendar.count*2).reversed() {
            if !rolling && result.year != year { break }
            if !result.event.ranking { continue }
            let payouts=result.payouts
            countback.append(payouts)
            for i in totals.indices { totals[i]+=payouts[i] }
        }
    }

    func ahead(_ a: Int, _ b: Int) -> Bool {
        if totals[a] != totals[b] { return totals[a]>totals[b] }
        for amounts in countback where amounts[a] != amounts[b] { return amounts[a]>amounts[b] }
        return (a==0 ? Int.max:a)<(b==0 ? Int.max:b)
    }

    var order: [Int] { totals.indices.sorted(by:ahead) }
}

extension CareerCircuit {
    /// Admission and the visible leaderboard always share the same countback.
    static func admissionOrder(_ event: CircuitEvent, history: ArraySlice<CircuitResult>, year: Int) -> [Int] {
        var cutoff=history
        if event.admission == .masters,
           let uk=history.lastIndex(where: { $0.year==year && $0.event.id=="uk" }) {
            cutoff=history[...uk]
        }
        return CircuitRace(cutoff,year:year,rolling:event.admission != .series).order
    }

    /// Prize money posts after the event. Breaks from already completed
    /// frames are visible even if the current best-of match is still live.
    /// At a historical year, world is the rolling list as of that year-end.
    func rankings(year selected: Int? = nil, by metric: CircuitMetric = .money) -> [CircuitStats] {
        let selection=selected ?? year
        guard (firstYear...year).contains(selection) else { return [] }
        let history=results.prefix(while:{ $0.year<=selection })
        let season=CircuitRace(history,year:selection,rolling:false)
        let world=CircuitRace(history,year:selection,rolling:true)
        var stats=season.totals.indices.map {
            CircuitStats(id:$0,money:season.totals[$0],world:world.totals[$0])
        }
        func add(_ draw: [[CircuitTie]], settled: Bool) {
            for row in draw {
                for tie in row where tie.started {
                    for side in 0...1 { stats[tie.ids[side]].add(tie,side:side,settled:settled) }
                }
            }
        }
        for result in history.suffix(Self.calendar.count) where result.year==selection {
            let amounts=result.payouts
            for id in stats.indices { stats[id].prize+=amounts[id] }
            stats[result.champion].titles+=1
            add(result.rounds,settled:true)
        }
        if year==selection && !finished { add(rounds,settled:false) }
        return stats.sorted { a,b in
            let left=a.value(metric), right=b.value(metric)
            if left != right { return left>right }
            return metric == .world ? world.ahead(a.id,b.id) : season.ahead(a.id,b.id)
        }
    }

    var player: CircuitStats { rankings().first(where:{ $0.id==0 })! }

    func achievements(year selected: Int? = nil) -> [CircuitAchievement] {
        let selection=selected ?? year
        let list=rankings(year:selection)
        guard let me=list.first(where: { $0.id==0 }) else { return [] }
        let completed=results.filter { $0.year==selection }
        let titles=completed.filter { $0.champion==0 }
        let rankingCount=titles.filter { $0.event.ranking }.count
        let majors=titles.filter { ["uk","masters","world"].contains($0.event.id) }.count
        let first=completed.count==Self.calendar.count && list.first?.id==0
        return [
            CircuitAchievement("单季破百", "在赛季比赛中打出单杆 100 分", me.centuries),
            CircuitAchievement("五杆破百", "单赛季累计 5 杆破百", me.centuries, 5),
            CircuitAchievement("满分杆", "连续 15 红 15 黑并清彩，打出 147", me.maximums),
            CircuitAchievement("金球 167", "完成 147 后再打进金球", me.golds),
            CircuitAchievement("捧杯时刻", "夺得一站赛事冠军", me.titles),
            CircuitAchievement("排名赛冠军", "赢下一站计入排名的比赛", rankingCount),
            CircuitAchievement("单季大满贯", "同季赢得英锦赛、大师赛和世锦赛", majors, 3),
            CircuitAchievement("赛季第一", "以单季排名奖金榜第一结束赛季", first ? 1:0)
        ]
    }
}
