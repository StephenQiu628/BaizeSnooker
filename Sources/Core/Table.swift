import Foundation

typealias V = SIMD2<Double>

@inline(__always) func clamp<T:Comparable>(_ v:T, _ a:T, _ b:T) -> T { min(max(v, a), b) }
extension SIMD2 where Scalar == Double {
    var len2: Double { x*x + y*y }
    var len: Double { len2.squareRoot() }
    var unit: V { self / Swift.max(len, 1.0e-14) }
    var perp: V { V(-y,x) }
    var yaw: Double { atan2(x,y) }
    func dot(_ b:V) -> Double { x*b.x + y*b.y }
    static func dir(_ yaw:Double) -> V { V(sin(yaw),cos(yaw)) }
}

// SI units. Looking from baulk, +x is right, +y is down-table. +yaw turns right.
struct Ball: Codable, Equatable {
    var id: Int
    var p: V
    var v = V.zero
    var roll = V.zero           // R * (omega.y, -omega.x)
    var side = 0.0              // R * omega.z
    var on = true
    var value: Int { Table.value(id) }
    init(_ id:Int, _ p:V, on:Bool = true) { self.id = id; self.p = p; self.on = on }
}

struct Shot: Codable, Equatable {
    var yaw: Double = 0
    var power: Double = 0.42
    var spin: V = .zero        // unit disc, +x right, +y follow
    var speed: Double { 0.14 + 5.96 * pow(clamp(power,0.0,1.0),1.45) }
    var direction: V { .dir(yaw - 0.012 * spin.x) }
    static func power(forSpeed s:Double) -> Double { pow(clamp((s-0.14)/5.96,0,1),1/1.45) }
}

struct StrokeReport: Codable, Equatable {
    var first: [Int] = []           // IDs, normally 1 entry, empty on miss
    var potted: [Int] = []          // IDs, incl scratch (0)
    var pockets: [Int] = []         // aligned pocket indices
    var rails: [Int] = []           // ball ID for each rail contact
    var time: Double = 0
    var railsBeforeContact: Int?    // nil before the first hit, or in earlier saves
    /// A blue shootout allows only the curved jaws of the pocket scored.
    /// nil = no information, -1 = straight cushion or several pockets.
    var blueJawPocket: Int?
}
struct Impact {
    enum Kind { case ball, rail, pocket }
    var kind: Kind
    var id: Int
    var other: Int             // other ball ID / rail index / pocket index
    var speed: Double
    var position: V
}

struct Rail {
    var a: V
    var b: V
    var inward: V
    var length: Double { (b-a).len }
    var tangent: V { (b-a).unit }
}

enum Table {
    static let w = 0.889, l = 1.7845, r = 0.02625, d = 0.0525
    static let baulk = -l + 0.737, arc = 0.292
    static let cue = V(0.152,baulk-0.114)
    static let names = ["白球","红球","黄球","绿球","棕球","蓝球","粉球","黑球","金球"]
    // The gold's display index is 8. It is never worth 8 in a break or a foul.
    static let goldID = 22
    static func value(_ id:Int) -> Int { id == 0 ? 0 : max(1,id-14) }
    static func isOn(_ id:Int, target:Int) -> Bool {
        target == 0 ? (16...21).contains(id) : value(id) == target
    }
    static func spot(_ value:Int) -> V {
        switch value {
        case 2: return V(arc,baulk)
        case 3: return V(-arc,baulk)
        case 4: return V(0,baulk)
        case 5: return .zero
        case 6: return V(0,l/2)
        case 7: return V(0,l-0.324)
        case 8: return V(0,-l+r)
        default: return cue
        }
    }
    static func rack() -> [Ball] {
        var b = [Ball(0,cue)]
        for row in 0..<5 {
            for col in 0...row {
                let step = d + 0.00004
                b.append(Ball(b.count, V((Double(col)-Double(row)/2)*step,l/2+d+0.001+Double(row)*step*sqrt(0.75))))
            }
        }
        for i in 2...7 { b.append(Ball(i+14,spot(i))) }
        return b
    }
    static let pockets = [V(-w-0.010,-l-0.010),V(w+0.010,-l-0.010),
                          V(-w-0.030,0),V(w+0.030,0),
                          V(-w-0.010,l+0.010),V(w+0.010,l+0.010)]
    static func pocketRadius(_ i:Int) -> Double { (i == 2 || i == 3) ? 0.054 : 0.056 }
    // Oriented straight cushion faces. The inward vector is the left normal.
    // Modelled cutouts, in metres. Both the mesh and impacts share this outline.
    static let cornerCut = 0.082, middleCut = 0.072
    static let rails: [Rail] = [
        Rail(a:V(-w+cornerCut,-l),b:V(w-cornerCut,-l),inward:V(0,1)),
        Rail(a:V(w,-l+cornerCut),b:V(w,-middleCut),inward:V(-1,0)),
        Rail(a:V(w,middleCut),b:V(w,l-cornerCut),inward:V(-1,0)),
        Rail(a:V(w-cornerCut,l),b:V(-w+cornerCut,l),inward:V(0,-1)),
        Rail(a:V(-w,l-cornerCut),b:V(-w,middleCut),inward:V(1,0)),
        Rail(a:V(-w,-middleCut),b:V(-w,-l+cornerCut),inward:V(1,0))]
    // Nose outline from a straight face endpoint into a jaw.
    static func jaw(_ rail:Rail, end:Bool) -> [V] {
        let start = end ? rail.b : rail.a
        let along = end ? rail.tangent : -rail.tangent
        let middle = abs(start.y) < 0.10
        let radius = middle ? 0.025 : 0.037
        let sweep = (middle ? 86.0 : 49.0) * Double.pi / 180
        var path = (0...6).map { i -> V in
            let theta = Double(i)*sweep/6.0
            return start + along*(sin(theta)*radius) - rail.inward*((1-cos(theta))*radius)
        }
        path.append(path.last! + (along*cos(sweep) - rail.inward*sin(sweep)) * (middle ? 0.028 : 0.051))
        return path
    }
    static let segments: [Rail] = {
        var result = rails
        for rail in rails {
            for end in [false,true] {
                let path = jaw(rail,end:end)
                for i in 1..<path.count {
                    let a = end ? path[i-1] : path[i], b = end ? path[i] : path[i-1]
                    result.append(Rail(a:a,b:b,inward:(b-a).unit.perp))
                }
            }
        }
        return result
    }()
}
struct GameError: LocalizedError {
    var errorDescription:String?
    init(_ message:String){ errorDescription = message }
}
