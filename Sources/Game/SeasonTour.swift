import Foundation

extension CircuitRule {
    var special:SpecialRule? {
        switch self {
        case .standard:return nil
        case .shootOut:return .shootout
        case .golden:return .gold
        }
    }
}

/// The match clock measures play, not rendering time. A committed shot is
/// charged once, from its physics report, even after skip or crash recovery.
/// The time available for a stroke is fixed when the balls come to rest.
struct ShootClock:Codable,Equatable {
    private(set) var seconds=600.0
    private(set) var allowance=15.0
    private(set) var shot=15.0
    private(set) var started=false
    var valid:Bool {
        (0...600).contains(seconds) && (allowance==10 || allowance==15) &&
            (0...allowance).contains(shot) && (started || self==ShootClock())
    }
    enum Limit { case shot, frame }
    mutating func aim(_ elapsed:Double)->Limit? {
        guard started,elapsed>0 else {return nil}
        let used=min(elapsed,shot,seconds)
        seconds-=used
        shot-=used
        if seconds<=0 {return .frame}
        if shot<=0 {return .shot}
        return nil
    }
    mutating func newTurn() {
        allowance=seconds>300 ? 15:10
        shot=allowance
    }
    mutating func roll(_ duration:Double)->Bool {
        started=true
        seconds=max(0,seconds-max(0,duration))
        newTurn()
        return seconds==0
    }
}

extension Match {
    var event:CircuitEvent? {
        guard mode == .circuit,let index=eventIndex,CareerCircuit.calendar.indices.contains(index) else {return nil}
        return CareerCircuit.calendar[index]
    }
    var timed:Bool {clock != nil && !frame.blueDecider && frame.winner==nil}
    // Speed controls and skipping only change how long the *viewer* waits.
    // Both paths charge the computer the same deterministic thinking time.
    var opponentTime:Double {
        guard let clock,clock.started,cpuTurn,timed else {return 0}
        let fraction=Double((sequence &* 0xbf58_476d_1ce4_e5b9) >> 48)/65535
        let budget = min(1.0,0.32 + 0.40*fraction + (frame.inHand ? 0.14:0) +
                         (rival.style == .safety ? 0.06:0))
        let nominal=budget*clock.allowance
        let trailing=frame.scores[1]<=frame.scores[0]
        return trailing ? min(nominal,max(0.25,clock.seconds*0.60)):nominal
    }

    /// Return a ruling only when the unplayed stroke has expired.
    /// A time foul has no imaginary shot, replay or study entry.
    func spendTime(_ dt:Double,nominated:Int?=nil)->Ruling? {
        guard timed,pending==nil,let limit=clock?.aim(dt) else {return nil}
        let outcome:Ruling
        if limit == .frame {
            outcome=frame.finishClock()
        } else {
            stats[frame.turn].fouls+=1
            outcome=frame.shotTimeout(nominated:nominated)
            clock?.newTurn()
        }
        draft=nil;draftTarget=nil;draftColor=nil;draftFree=nil;memo=nil;offeredReplay=false
        shotSerial+=1
        finishFrame()
        return outcome
    }
}

extension Season {
    /// A legacy edition and a tour can both have a suspended world final.
    /// Only open the tour on explicit entry, leaving the old table untouched.
    func openTour() {
        if circuit==nil {circuit=CareerCircuit()}
    }
    func enterEvent()->Match? {
        openTour()
        guard let c=circuit,let tie=c.playerMatch else {return nil}
        last = .circuit
        if let old=campaign,old.seed==tie.matchKey,!old.done {return old}
        let m=Match(.circuit,Rival(tie.opponent),tie.stage,tie.bestOf,seed:tie.matchKey,
                    roundSkill:tie.roundSkill,eventIndex:c.eventIndex)
        campaign=m
        return m
    }
    @discardableResult func moveTour(skip:Bool=false)->Bool {
        guard (skip ? circuit?.skip():circuit?.advance())==true else {return false}
        campaign=nil
        if last == .circuit {last=nil}
        return true
    }
    func submitFrame(_ m:Match) {
        guard m.frameCounted==true,m.frame.winner != nil else {return}
        let prior=Set(circuit?.achievements().filter(\.unlocked).map(\.title) ?? [])
        if circuit?.record(matchKey:m.seed,frames:m.frames,high:m.high,centuries:m.stats.map(\.centuries),
                           maximums:m.stats.map{$0.maximums ?? 0},golds:m.stats.map{$0.golds ?? 0})==true {
            m.unlocked=circuit?.achievements().filter{$0.unlocked && !prior.contains($0.title)}.map(\.title)
        }
    }

    func tourValid()->Bool {
        guard cueCollection?.isValid != false,circuit?.validate() != false else {return false}
        // The draw alone cannot restore a match in progress. Without the
        // matching table enterEvent would silently restart a 1–0 tie at 0–0.
        if let c=circuit,let next=c.playerMatch,
           c.playerTie(matchKey:next.matchKey)?.started==true,
           campaign?.seed != next.matchKey {return false}
        guard let m=campaign else {return true}
        guard let c=circuit,m.mode == .circuit,m.eventIndex==c.eventIndex,m.event != nil,
              c.rounds.indices.contains(m.stage),let tie=c.playerTie(matchKey:m.seed),
              !tie.walkover,tie.bestOf==m.bestOf,
              c.rounds[m.stage].contains(where:{$0.matchKey==m.seed}),
              let seat=tie.ids.firstIndex(of:0),m.rival.proID==tie.ids[1-seat],
              m.frames==[tie.frames[seat],tie.frames[1-seat]],m.done==tie.done,m.done==m.recorded,
              let skill=m.roundSkill,(0...1).contains(skill),let serial=m.frameStartSerial,
              serial>=0,serial<=m.shotSerial,m.done || c.playerMatch?.matchKey==m.seed,
              m.frame.special==c.event.rule.special,
              (m.clock != nil)==(c.event.rule == .shootOut),m.clock?.valid != false else {return false}
        let posted=m.frameCounted==true
        guard posted==(m.frame.winner != nil),!m.done || posted,
              m.high.count==2,m.stats.count==2,m.frame.high.count==2 else {return false}
        if let winner=m.frame.winner {
            guard m.frames.indices.contains(winner),m.frames[winner]>0,m.pending==nil else {return false}
        }
        // A Match includes the active frame. A tie only includes completed
        // frames, in bracket order. Never count a posted frame twice.
        var centuries=0
        for i in 0...1 {
            let slot=i==0 ? seat:1-seat
            let peak=m.frame.high[i],stats=m.stats[i]
            let century=peak>=100 ? 1:0
            centuries+=century
            guard (0...155).contains(peak) || (posted && peak==167),
                  !posted || peak<=tie.high[slot],
                  m.high[i]==max(tie.high[slot],peak),
                  stats.centuries==tie.centuries[slot]+(posted ? 0:century),
                  (stats.golds ?? 0)==tie.golds[slot] else {return false}

            // A gold attempt follows a completed 147. A tied final black
            // can also leave a natural maximum on record during a decider.
            // An extra free-ball red can produce a 147 that isn't a maximum.
            let goldAttempt = !posted && m.frame.target==8 && m.frame.turn==i
            let possible = !posted && peak==147 && (goldAttempt || m.frame.tieBreak || m.frame.blueDecider)
            let maximums=stats.maximums ?? 0
            guard maximums>=tie.maximums[slot]+(goldAttempt ? 1:0),
                  maximums<=tie.maximums[slot]+(possible ? 1:0) else {return false}
        }
        return centuries<=1
    }
}
