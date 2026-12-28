import Foundation

enum CircuitRule: String { case standard, shootOut, golden }

/// A season starts in the summer of 'year' and ends the following spring.
/// Game values in pounds. No entry fees or purchases affect the ranking list.
struct CircuitEvent: Equatable {
    enum Admission: Equatable {
        case open, wildCard, masters, series
    }

    static let goldBonus = 1_000_000

    let id: String
    let title: String
    let month: Int
    let venue: String
    let rule: CircuitRule
    let admission: Admission
    /// Payout for losing each round in order, then the champion. Non-cumulative.
    let prizes: [Int]
    private let short: [Int]
    private let long: [Int]

    var ranking: Bool { admission != .masters && admission != .wildCard }
    var field: Int { 1 << long.count }
    var entry: String {
        switch admission {
        case .open: return "公开报名"
        case .wildCard: return "世界前 15 ＋ 外卡"
        case .masters: return "英锦赛后世界前 16"
        case .series: return "单季前 \(field)"
        }
    }

    fileprivate init(_ id: String, _ title: String, _ month: Int, _ venue: String,
                     _ admission: Admission = .open, rule: CircuitRule = .standard,
                     short: [Int] = [1,1,1,1,1], long: [Int] = [7,7,9,11,17], prizes: [Int]) {
        precondition(long.count == short.count && long.count+1 == prizes.count)
        self.id=id; self.title=title; self.month=month; self.venue=venue
        self.admission=admission; self.rule=rule; self.short=short; self.long=long
        self.prizes=prizes
    }

    func bestOf(full: Bool) -> [Int] { full ? long : short }

    func roundName(_ stage: Int) -> String {
        guard long.indices.contains(stage) else { return "" }
        return ["决赛", "半决赛", "四分之一决赛", "16 强", "32 强"][long.count-1-stage]
    }
}

extension CareerCircuit {
    // Append-only season records refer to this schedule by index. A future
    // reordering needs a schedule version to keep old results interpretable.
    static let calendar: [CircuitEvent] = [
        CircuitEvent("wuhan", "武汉公开赛", 8, "武汉",
                     long: [9,9,9,11,19], prizes: [5_000,10_000,18_000,35_000,65_000,140_000]),
        CircuitEvent("england", "英格兰公开赛", 9, "布伦特伍德",
                     prizes: [4_000,7_500,13_000,21_000,45_000,100_000]),
        CircuitEvent("northern", "北爱尔兰公开赛", 10, "贝尔法斯特",
                     prizes: [4_000,7_500,13_000,21_000,45_000,100_000]),
        CircuitEvent("golden", "167 金球娱乐赛", 11, "利雅得", .wildCard, rule: .golden,
                     short: [1,1,1,3], long: [7,7,7,9], prizes: [10_000,20_000,50_000,100_000,250_000]),
        CircuitEvent("uk", "英锦赛", 11, "约克",
                     short: [1,1,3,3,5], long: [11,11,11,11,19],
                     prizes: [10_000,15_000,25_000,50_000,100_000,250_000]),
        CircuitEvent("shootOut", "单局限时赛", 12, "布莱克浦", rule: .shootOut,
                     long: [1,1,1,1,1], prizes: [1_000,2_000,5_000,10_000,20_000,50_000]),
        CircuitEvent("scotland", "苏格兰公开赛", 12, "爱丁堡",
                     prizes: [4_000,7_500,13_000,21_000,45_000,100_000]),
        CircuitEvent("masters", "大师赛", 1, "伦敦", .masters,
                     short: [1,3,3,5], long: [11,11,11,19], prizes: [25_000,40_000,75_000,140_000,350_000]),
        CircuitEvent("grandPrix", "世界大奖赛", 2, "香港", .series,
                     long: [7,7,9,11,19], prizes: [10_000,15_000,23_000,35_000,80_000,180_000]),
        CircuitEvent("wales", "威尔士公开赛", 2, "兰迪德诺",
                     prizes: [4_000,7_500,13_000,21_000,45_000,100_000]),
        CircuitEvent("players", "球员锦标赛", 3, "特尔福德", .series,
                     short: [1,1,1,3], long: [11,11,11,19], prizes: [15_000,20_000,35_000,70_000,150_000]),
        CircuitEvent("world", "世锦赛", 4, "谢菲尔德",
                     short: [1,3,5,7,9], long: [19,25,25,33,35],
                     prizes: [20_000,30_000,50_000,100_000,200_000,500_000])
    ]
}
