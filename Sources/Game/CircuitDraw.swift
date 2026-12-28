import Foundation

/// The real Match is owned by Season. The circuit only needs its identifier
/// and the cumulative, completed-frame totals, stored in draw order.
struct CircuitTie: Codable, Equatable {
    let matchKey: UInt64
    let bestOf: Int
    var ids = [-1,-1]
    var frames = [0,0]
    var high = [0,0]
    var centuries = [0,0]
    var maximums = [0,0]
    var golds = [0,0]
    var walkover = false

    var hasPlayer: Bool { ids.contains(0) }
    var started: Bool { walkover || frames.contains(where: { $0 > 0 }) }
    var winner: Int? {
        if walkover { return ids.first(where: { $0 > 0 }) }
        guard let side=frames.firstIndex(where: { $0 > bestOf/2 }) else { return nil }
        return ids[side]
    }
    var done: Bool { winner != nil }
    var playedFrames: Int { frames[0] + frames[1] }

    /// A foul awarding a free ball can produce a 155. The 20-point gold
    /// extension is part of one visit and never counts as a second century.
    func valid(rule: CircuitRule) -> Bool {
        let target=bestOf/2+1
        guard ids.count==2, frames.count==2,
              frames.allSatisfy({ (0...target).contains($0) }), frames.min()! < target,
              !started || !ids.contains(-1), !walkover || (hasPlayer && frames.max()! < target),
              high.count==2, centuries.count==2, maximums.count==2, golds.count==2 else { return false }
        for side in 0...1 {
            guard (0...playedFrames).contains(centuries[side]),
                  (0...centuries[side]).contains(maximums[side]),
                  (0...maximums[side]).contains(golds[side]),
                  (0...155).contains(high[side]) || high[side]==167,
                  playedFrames>0 || high[side]==0,
                  (high[side]>=100) == (centuries[side]>0),
                  maximums[side]==0 || high[side]>=147,
                  (high[side]==167) == (golds[side]>0),
                  golds[side]==0 || rule == .golden else { return false }
        }
        return centuries[0]+centuries[1] <= playedFrames
    }

    /// Accept a final report in one go, or a sequence of frame checkpoints.
    /// Replaying a callback cannot replace a past frame or retract a break.
    func follows(_ earlier: CircuitTie) -> Bool {
        let delta=playedFrames-earlier.playedFrames
        guard delta>0 else { return false }
        var added=0
        for i in 0...1 {
            let c=centuries[i]-earlier.centuries[i]
            let m=maximums[i]-earlier.maximums[i]
            let g=golds[i]-earlier.golds[i]
            guard frames[i]>=earlier.frames[i], high[i]>=earlier.high[i],
                  g>=0, m>=g, c>=m,
                  high[i]<100 || high[i]==earlier.high[i] || c>0 else { return false }
            added+=c
        }
        return added<=delta
    }
}

struct CircuitMatch: Equatable {
    let matchKey: UInt64
    let stage: Int
    let opponent: Pro
    let bestOf: Int
    let roundSkill: Double
}

/// SplitMix64 with an explicit stream per edition, table and frame. Draws
/// never use hashValue or advance a shared RNG as other tables finish.
private struct CircuitStream {
    let key: UInt64
    func child(_ index: Int) -> CircuitStream {
        var x=key &+ 0x9E3779B97F4A7C15 &* (UInt64(index) &+ 1)
        x=(x ^ (x >> 30)) &* 0xBF58476D1CE4E5B9
        x=(x ^ (x >> 27)) &* 0x94D049BB133111EB
        return CircuitStream(key:x ^ (x >> 31))
    }

    func unit(_ index: Int) -> Double {
        Double(child(index).key >> 11) / 9007199254740992.0
    }

    func shuffled(_ ids: [Int]) -> [Int] {
        var copy=ids
        for i in copy.indices.dropFirst().reversed() {
            copy.swapAt(i, Int(unit(i)*Double(i+1)))
        }
        return copy
    }
}

struct CircuitDraw {
    let event: CircuitEvent
    let format: [Int]
    private let season: CircuitStream
    private let edition: CircuitStream
    private let tables: CircuitStream

    init(seed: UInt64, year: Int, index: Int, full: Bool) {
        event=CareerCircuit.calendar[index]
        format=event.bestOf(full:full)
        season=CircuitStream(key:seed).child(year)
        edition=season.child(index)
        tables=edition.child(full ? 101:100)
    }

    func tableKey(_ stage: Int, _ slot: Int) -> UInt64 {
        tables.child(stage*16+slot).key
    }

    /// A 33-person tour with 32 open places. The player always has a place
    /// at open events; one unseeded pro rotates out. Masters and the Players
    /// Series use the appropriate frozen list, with no free player seat.
    func entrants(_ ranking: [Int]) -> [Int] {
        var list=ranking
        switch event.admission {
        case .open:
            let pool=list.dropFirst(16).filter { $0 != 0 }
            let omitted=pool[Int(edition.unit(60)*Double(pool.count))]
            list.removeAll { $0==omitted }
            if event.id != "world" && event.id != "uk" {
                return edition.child(61).shuffled(list)
            }
        case .wildCard:
            list=Array(list.prefix(16))
            if !list.contains(0) { list[15]=0 }
        case .masters, .series:
            list=Array(list.prefix(event.field))
        }

        // Distribute the higher seeds across halves and quarters. In the
        // Players Series #1 meets the last qualifier, #2 the penultimate, etc.
        let half=event.field/2
        let order = half==16 ? [1,16,9,8,5,12,13,4,3,14,11,6,7,10,15,2] : [1,8,5,4,3,6,7,2]
        let lower=edition.child(62).shuffled(Array(list.suffix(half)))
        return order.enumerated().flatMap { slot, seed in
            [list[seed-1], event.admission == .series ? list[event.field-seed] : lower[slot]]
        }
    }

    func bracket(_ ranking: [Int]) -> [[CircuitTie]] {
        let ids=entrants(ranking)
        return format.enumerated().map { stage, best in
            (0..<(event.field >> (stage+1))).map { slot in
                let sides=stage==0 ? [ids[slot*2],ids[slot*2+1]] : [-1,-1]
                return CircuitTie(matchKey:tableKey(stage,slot),bestOf:best,ids:sides)
            }
        }
    }

    /// Shared by the opponent at the live table and the other tables.
    /// A persistent season effect is tempered by event and round form.
    private func form(_ pro: Pro, _ stage: Int) -> Double {
        // Occasional hot or cold weeks last the entire tournament, especially
        // for volatile qualifiers. The inner 80% of draws have no extra shift.
        let swing=edition.unit(510+pro.id)
        let exceptional=swing>0.90 ? (swing-0.90)*12:(swing<0.10 ? (swing-0.10)*12:0)
        let trend=season.unit(100+pro.id)*2-1
        var change=0.45*trend+0.96*(edition.unit(200+pro.id)*2-1)
        for r in 0..<stage {
            change=0.76*change+0.13*trend+0.62*(edition.unit(300+r*40+pro.id)*2-1)
        }
        return min(0.15,max(-0.15,(change+exceptional)*pro.volatility))
    }

    func skill(_ pro: Pro, at stage: Int) -> Double {
        let progress=Double(stage)/Double(format.count-1)
        let par=0.61+0.26*progress
        let major = event.id=="world" || event.id=="uk" || event.id=="masters"
        let adjustment=0.62*(pro.skill-0.80)+0.80*form(pro,stage)+(major ? 0.025:0)
        return max(0.46,min(0.965,par+adjustment))
    }

    /// Simulate *only* off-screen matches. Frame-level chances govern wins.
    /// A second draw models the winner's best visit, using the roster's
    /// pooled century index and historical maximum count as weak priors.
    func simulate(_ original: CircuitTie, stage: Int, progress: Int?) -> CircuitTie {
        guard !original.done, !original.hasPlayer,
              let a=Pro.byID(original.ids[0]), let b=Pro.byID(original.ids[1]) else { return original }
        let key=CircuitStream(key:original.matchKey)
        let speed=0.76+0.51*key.unit(0)
        let target=progress.map { Int(Double($0)*speed+key.unit(1)) } ?? original.bestOf
        let left=form(a,stage), right=form(b,stage)
        let timed=event.rule == .shootOut
        var tie=original
        while tie.playedFrames<target && !tie.done {
            let frame=key.child(10+tie.playedFrames)
            let first=a.skill+left+(frame.unit(0)*2-1)*0.21*a.volatility
            let second=b.skill+right+(frame.unit(1)*2-1)*0.21*b.volatility
            let chance=1/(1+exp((second-first)*(timed ? 2.25:3.0)))
            let side=frame.unit(2) < chance ? 0:1
            let pro=side==0 ? a:b
            tie.frames[side]+=1

            let rate=0.085+((pro.profile.scoring ?? 0.55)-0.55)/9.5
            let currentForm=side==0 ? left:right
            let conversion=2*rate*(1+1.8*currentForm)*(timed ? 0.33:1)
            var run: Int
            if frame.unit(3)<conversion {
                tie.centuries[side]+=1
                let history=Double(pro.profile.maximums ?? 0)
                let maxChance=0.0025+0.0025*sqrt(min(history,16))
                if frame.unit(4)<maxChance {
                    run=147
                    tie.maximums[side]+=1
                    if event.rule == .golden && frame.unit(5)<0.64 {
                        run=167
                        tie.golds[side]+=1
                    }
                } else {
                    // A clearance may finish on the black or end earlier.
                    run=100+Int(47*pow(frame.unit(6),1.47))
                }
            } else {
                run=Int(14+43*frame.unit(7)+43*frame.unit(8))
                if timed { run=Int(Double(run)*0.79) }
            }
            let limit=max(0,min(65,126-run))
            let reply=Int(Double(limit+1)*frame.unit(9)*frame.unit(10))
            tie.high[side]=max(tie.high[side],run)
            tie.high[1-side]=max(tie.high[1-side],reply)
        }
        return tie
    }
}
