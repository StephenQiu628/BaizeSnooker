import Foundation

/// One bracket slot. IDs are in draw order, unlike Match.frames (human first).
/// A side waiting for a result is -1. The local player is always 0.
struct WorldTie: Codable, Equatable {
    var ids = [-1,-1]
    var frames = [0,0]
    let bestOf: Int
    var started = false

    var hasPlayer: Bool { ids.contains(0) }
    var winner: Int? {
        guard let side=frames.firstIndex(where:{$0>bestOf/2}) else {return nil}
        return ids[side]
    }
    var done: Bool { winner != nil }
}

/// The complete five-round bracket is part of the season journal. Draw order,
/// form and frame outcomes use distinct random streams keyed by the edition.
/// Advancing one table cannot change any other table's pending result.
struct WorldDraw: Codable, Equatable {
    static let seedOrder = [1,16,9,8,5,12,13,4,3,14,11,6,7,10,15,2]
    let seed: UInt64
    let full: Bool
    var rounds: [[WorldTie]]
    private var forms: [[Double]]

    var champion: Int? { rounds.last?.first?.winner }
    var eliminated: Bool { champion.map{$0 != 0} ?? false }

    init(seed: UInt64, full: Bool = false) {
        self.seed=seed
        self.full=full
        let formats=full ? Tour.complete:Tour.compact
        rounds=formats.enumerated().map { r, best in
            Array(repeating:WorldTie(bestOf:best),count:16 >> r)
        }
        forms=Array(repeating:Array(repeating:0.0,count:33),count:5)

        // Replace one qualifier uniformly, then shuffle just the lower slots.
        var qualifiers=Array(17...32)
        qualifiers[Int(Self.unit(seed,0)*16)]=0
        for i in stride(from:15,through:1,by:-1) {
            qualifiers.swapAt(i,Int(Self.unit(seed,i)*Double(i+1)))
        }
        for (i,id) in Self.seedOrder.enumerated() {rounds[0][i].ids=[id,qualifiers[i]]}

        // Persistent match form, with a residual from the preceding round.
        // Stored separately from the campaign's difficulty progression.
        for pro in Pro.all {
            var change=0.0
            for r in 0..<5 {
                let noise=Self.unit(seed,100+r*40+pro.id)*2-1
                change=clamp(0.62*change+pro.volatility*noise*(r==0 ? 1:0.79),-0.095,0.095)
                forms[r][pro.id]=change
            }
        }
    }

    func form(_ id: Int, round: Int) -> Double {
        guard forms.indices.contains(round),forms[round].indices.contains(id) else {return 0}
        return forms[round][id]
    }

    func playerIndex(_ round: Int) -> Int? {
        guard rounds.indices.contains(round) else {return nil}
        return rounds[round].firstIndex(where:{$0.hasPlayer})
    }

    func playerTie(_ round: Int) -> WorldTie? {
        guard let i=playerIndex(round) else {return nil}
        return rounds[round][i]
    }

    func opponent(_ round: Int) -> Pro? {
        guard let id=playerTie(round)?.ids.first(where:{$0>0}) else {return nil}
        return Pro.byID(id)
    }

    // SplitMix64 indexed by event. No system RNG is consulted after the draw.
    private static func roll(_ seed: UInt64, _ event: Int) -> UInt64 {
        var x=seed &+ 0x9E3779B97F4A7C15 &* (UInt64(event) &+ 1)
        x=(x ^ (x >> 30)) &* 0xBF58476D1CE4E5B9
        x=(x ^ (x >> 27)) &* 0x94D049BB133111EB
        return x ^ (x >> 31)
    }

    private static func unit(_ seed: UInt64, _ event: Int) -> Double {
        Double(roll(seed,event) >> 11)/9007199254740992.0
    }

    private func tableSeed(_ round: Int, _ index: Int) -> UInt64 {
        Self.roll(seed,500+round*16+index)
    }

    /// A small fresh variation per frame, never per shot. Both a rerack
    /// and replaying the same checkpoint return exactly the same variation.
    static func frameSkill(_ baseline: Double, pro: Pro, seed: UInt64, frame: Int) -> Double {
        let fluctuation=unit(seed,100+40*frame+pro.id)*2-1
        return clamp(baseline+0.21*pro.volatility*fluctuation,0.0,0.985)
    }

    /// A qualifier can go deep on a good run. Keep the challenge increasing
    /// even if the previous opponent was a top seed in exceptional form.
    private func playerDifficulty(_ round: Int) -> Double {
        var previous=0.43
        for r in 0...round {
            guard let pro=opponent(r) else {break}
            let par=[0.545,0.630,0.714,0.796,0.876][r]
            let adjustment=0.42*(pro.skill-0.81)+0.72*form(pro.id,round:r)
            previous=clamp(par+adjustment,previous+0.050,par+0.079)
        }
        return previous
    }

    /// Called only for a new match or a deliberate retry. A suspended match
    /// is returned by Season directly, without touching this method.
    mutating func begin(_ round: Int) -> Match {
        guard let slot=playerIndex(round),let pro=opponent(round) else {
            preconditionFailure("Unresolved opponent in a started championship round")
        }
        if eliminated {
            // Retain every played result up to the checkpoint. Later rounds
            // depend on this winner and are regenerated from the same seeds.
            rounds[round][slot].frames=[0,0]
            for next in (round+1)..<5 {
                let best=rounds[next][0].bestOf
                rounds[next]=Array(repeating:WorldTie(bestOf:best),count:16 >> next)
            }
            feedWinners(round)
        }
        for i in rounds[round].indices {rounds[round][i].started=true}
        return Match(.world,Rival(pro),round,rounds[round][slot].bestOf,
                     seed:tableSeed(round,slot),roundSkill:playerDifficulty(round))
    }

    private mutating func feedWinners(_ round: Int) {
        guard round<4 else {return}
        for (i,tie) in rounds[round].enumerated() {
            rounds[round+1][i/2].ids[i%2]=tie.winner ?? -1
        }
    }

    /// Other tables use a per-frame probability model. These are game tuning
    /// values. The player's own table always uses actual stroke outcomes.
    private func simulated(_ tie: WorldTie, round: Int, index: Int, progress: Double?) -> WorldTie {
        guard !tie.done,!tie.hasPlayer,let a=Pro.byID(tie.ids[0]),let b=Pro.byID(tie.ids[1]) else {return tie}
        let key=tableSeed(round,index)
        var target=tie.bestOf
        if let progress {
            // Vary duration and first result time between tables. A long
            // safety battle alone cannot run every other match to completion.
            let rate=0.77+0.48*Self.unit(key,0)
            let offset=0.08+0.80*Self.unit(key,1)
            target=min(target,Int(progress*rate+offset))
        }
        var result=tie
        result.started=true
        var n=result.frames[0]+result.frames[1]
        while n<target && !result.done {
            let left=Self.frameSkill(a.skill+form(a.id,round:round),pro:a,seed:key,frame:n)
            let right=Self.frameSkill(b.skill+form(b.id,round:round),pro:b,seed:key,frame:n)
            let chance=1/(1+exp(3.65*(right-left)))
            result.frames[Self.unit(key,10+n)<chance ? 0:1]+=1
            n+=1
        }
        return result
    }

    private mutating func advanceTables(_ round: Int, progress: Double?) {
        for i in rounds[round].indices {
            let tie=rounds[round][i]
            if !tie.done && !tie.hasPlayer {
                rounds[round][i]=simulated(tie,round:round,index:i,progress:progress)
            }
        }
        feedWinners(round)
    }

    /// One synchronization point for strokes, concessions and recovered shots.
    mutating func update(_ match: Match) {
        let r=match.stage
        guard let index=playerIndex(r),!rounds[r][index].done else {return}
        let playerFirst=rounds[r][index].ids[0]==0
        rounds[r][index].frames=playerFirst ? match.frames:[match.frames[1],match.frames[0]]
        let shots=match.shotSerial-(match.frameStartSerial ?? 0)
        let fraction=match.frame.winner==nil ? min(0.98,Double(shots)/58.0):0
        let progress=Double(match.frames[0]+match.frames[1])+fraction
        advanceTables(r,progress:match.done ? nil:progress)
        if match.done && match.frames[0]<match.frames[1] {
            for next in (r+1)..<5 {advanceTables(next,progress:nil)}
        }
    }
}

extension WorldDraw {
    /// Validate sizes before looking up winners. An invalid but decodable
    /// primary journal must fall back to the backup before resuming a stroke.
    func valid(career: Career, journey: Match?) -> Bool {
        let formats=full ? Tour.complete:Tour.compact
        guard career.joined,career.entries>0,(0...5).contains(career.round),
              rounds.count==5,forms.count==5,forms.allSatisfy({ row in
                  row.count==33 && row[0]==0 && row.allSatisfy({abs($0)<=0.095})
              }) else {return false}
        for (r,row) in rounds.enumerated() {
            guard row.count==(16 >> r) else {return false}
            for (i,tie) in row.enumerated() {
                let wins=formats[r]/2+1
                guard tie.ids.count==2,tie.frames.count==2,tie.bestOf==formats[r],
                      tie.frames.allSatisfy({(0...wins).contains($0)}),
                      tie.frames.min()!<wins,
                      tie.started ? !tie.ids.contains(-1) : tie.frames==[0,0] else {return false}
                if r==0 {
                    guard tie.ids[0]==Self.seedOrder[i],tie.ids[1]==0 || (17...32).contains(tie.ids[1]) else {return false}
                } else {
                    let left=rounds[r-1][i*2].winner ?? -1
                    let right=rounds[r-1][i*2+1].winner ?? -1
                    guard tie.ids==[left,right] else {return false}
                }
            }
        }
        let slots=Set(rounds[0].flatMap{$0.ids})
        guard slots.count==32,slots.contains(0),full==career.full || champion != nil else {return false}
        for r in 0..<5 {
            if r<career.round {
                guard playerTie(r)?.winner==0 else {return false}
            }
            if r<career.round || champion != nil {
                guard rounds[r].allSatisfy({$0.done}) else {return false}
            } else if r>career.round {
                guard rounds[r].allSatisfy({!$0.started}) else {return false}
            } else {
                guard let tie=playerTie(r),!tie.done,rounds[r].allSatisfy({$0.started==tie.started}) else {return false}
            }
        }
        guard (champion==0)==(career.round==5) else {return false}
        if eliminated {
            guard let tie=playerTie(career.round),tie.done,tie.winner != 0 else {return false}
        }
        guard let match=journey else {return career.round==0 && !rounds[0][0].started}
        let r=match.stage
        guard match.mode == .world,let i=playerIndex(r),let pro=opponent(r),
              match.rival.proID==pro.id,match.seed==tableSeed(r,i),
              let skill=match.roundSkill,(0.4...1).contains(skill),
              let start=match.frameStartSerial,(0...match.shotSerial).contains(start),
              match.bestOf==formats[r],match.recorded==match.done,
              r+(match.done && match.frames[0]>match.frames[1] ? 1:0)==career.round else {return false}
        let tie=rounds[r][i]
        let expected=tie.ids[0]==0 ? match.frames:[match.frames[1],match.frames[0]]
        return tie.started && tie.frames==expected
    }
}
