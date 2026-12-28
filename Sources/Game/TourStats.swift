/// Frozen at the end of the 2025/26 season. See Docs/球员数据.md for the
/// event selection, player links, denominator checks and calibration.
struct TourStats {
    let scoring: Double
    let maximums: Int?
    var hasMaximum: Bool { (maximums ?? 0) > 0 }

    /// A relative break-building signal. The public data count frames,
    /// including lost ones. They do not measure conversions per opportunity.
    static func lookup(_ id: Int) -> TourStats {
        guard let sample = records[id] else { return TourStats(scoring: 0.55, maximums: nil) }
        let rate = (Double(sample.centuries) + 120 * pooledRate) / (Double(sample.frames) + 120)
        let index = min(0.99, max(0.16, 0.55 + 9.5 * (rate - 0.085)))
        return TourStats(scoring: index, maximums: sample.maximums)
    }

    private static let pooledRate: Double = {
        let n = records.values.reduce(0) { $0 + $1.frames }
        let c = records.values.reduce(0) { $0 + $1.centuries }
        return Double(c) / Double(n)
    }()

    // Keyed by the immutable Pro.id. Only the 147 count is career-wide.
    private static let records: [Int: (frames: Int, centuries: Int, maximums: Int)] = [
         1: (588, 79,  1),  // Zhao Xintong
         2: (540, 60,  9),  // Judd Trump
         3: (408, 45,  5),  // Kyren Wilson
         4: (443, 56,  5),  // Neil Robertson
         5: (561, 25, 13),  // John Higgins
         6: (353, 24,  3),  // Mark Williams
         7: (518, 67,  6),  // Mark Selby
         8: (546, 63, 10),  // Shaun Murphy
         9: (430, 52,  3),  // Xiao Guodong
        10: (602, 64,  1),  // Wu Yize
        11: (440, 29,  3),  // Barry Hawkins
        12: (264, 41, 17),  // Ronnie O'Sullivan
        13: (405, 20,  1),  // Chris Wakelin
        14: (454, 39,  5),  // Mark Allen
        15: (341, 28,  1),  // Si Jiahui
        16: (221, 27,  7),  // Ding Junhui
        17: (246, 16,  0),  // Liam Highfield
        18: (244, 26,  3),  // David Gilbert
        19: (372, 29,  3),  // Zhou Yuelong
        20: (205, 14,  2),  // Fan Zhengyi
        21: (339, 28,  4),  // Ali Carter
        22: (229, 17,  0),  // He Guoqiang
        23: (278, 19,  1),  // Liam Pullen
        24: (307, 21,  0),  // Pang Junxu
        25: (272, 16,  0),  // Stan Moody
        26: (470, 46,  5),  // Zhang Anda
        27: (228,  6,  1),  // Matthew Stevens
        28: (222,  7,  0),  // Antoni Kowalski
        29: (314, 37,  1),  // Jak Jones
        30: (275, 15,  0),  // Lei Peifan
        31: (277, 14,  1),  // Hossein Vafaei
        32: (412, 50,  6),  // Gary Wilson
    ]
}
