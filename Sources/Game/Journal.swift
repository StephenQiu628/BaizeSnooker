import Foundation

/// Each mode owns its own suspended table. A stroke is journalled at impact,
/// preserving the exact pre-shot state and the command needed to finish it.
final class Season:Codable {
    let schema:Int
    var career=Career()
    var options=Options()
    var practice:Match?
    var practiceShelf:[String:Match]=[:]
    var ranking:Match?
    var journey:Match?
    var exhibition:Match?
    var draw:WorldDraw?
    // New fields are optional so older editions decode byte-for-byte without
    // bootstrapping a new tour or spending any of the player's prize money.
    var circuit:CareerCircuit?
    var campaign:Match?
    var cueCollection:CueCollection?
    var last:GameMode?
    init(){schema=1}
    subscript(_ mode:GameMode)->Match? {
        get {
            switch mode {
            case .practice:return practice
            case .ranking:return ranking
            case .exhibition:return exhibition
            case .circuit:return campaign
            default:return journey
            }
        }
        set {
            switch mode {
            case .practice:practice=newValue
            case .ranking:ranking=newValue
            case .exhibition:exhibition=newValue
            case .circuit:campaign=newValue
            default:journey=newValue
            }
        }
    }
    var resumable:Match? {
        if let last, let m=self[last], !m.done, m.lastGrade == nil {return m}
        return [journey,campaign,ranking,exhibition,practice].compactMap{$0}.first(where:{ !$0.done && $0.lastGrade == nil })
    }

    // A 1.0 championship has no bracket. Finish the original fixed path
    // without rewriting historical opponents, scores or progress.
    var legacyWorld:Bool {draw==nil && career.joined && career.round<5}

    @discardableResult func drawWorld(seed:UInt64 = .random(in:1...UInt64.max))->WorldDraw {
        if let draw {return draw}
        return redrawWorld(seed:seed)
    }

    /// An explicit new edition. The caller confirms abandonment beforehand.
    @discardableResult func redrawWorld(seed:UInt64 = .random(in:1...UInt64.max))->WorldDraw {
        let next=WorldDraw(seed:seed,full:career.full)
        career.joined=true;career.round=0;career.entries+=1
        journey=nil;draw=next
        if last == .world || last == .ladder {last=nil}
        return next
    }

    /// Changing the chosen name never discards a live invitational.
    /// On explicit confirmation the UI clears exhibition before calling.
    func challenge(_ id:Int)->Match {
        last = .exhibition
        if let exhibition,!exhibition.done {return exhibition}
        let pro=Pro.byID(id) ?? Pro.all[0]
        let m=Match(.exhibition,Rival(pro),0)
        exhibition=m
        return m
    }
    func stage(_ mode:GameMode,drill:Drill?=nil)->Match {
        let m:Match
        switch mode {
        case .practice:
            if let prior=practice,let lesson=prior.drill,lesson != drill {
                practiceShelf[lesson.rawValue]=prior
            }
            if let d=drill,let stored=practiceShelf.removeValue(forKey:d.rawValue),stored.lastGrade==nil {
                m=stored
                break
            }
            m=Match(.practice,Rival("练习",0,.balanced),0,drill:drill ?? .straight)
        case .ranking:m=Match(.ranking,career.opponent,career.played)
        case .circuit:
            // The calendar uses enterEvent directly and never calls this
            // legacy non-optional entry point for a closed draw.
            guard let m=enterEvent() else {preconditionFailure("No fixture scheduled for this player")}
            return m
        case .exhibition:return challenge(exhibition?.rival.proID ?? 1)
        case .ladder:
            let i=min(career.qualified,2)
            m=Match(.ladder,Tour.qualifiers[i],i)
        case .world:
            if let journey,journey.mode == .world,!journey.done {m=journey}
            else if legacyWorld {
                let i=career.round
                m=Match(.world,Tour.world[i],i,career.bestOf)
            } else {
                if draw==nil || career.round==5 {redrawWorld()}
                m=draw!.begin(career.round)
            }
        }
        self[mode]=m;last=mode
        return m
    }
    func recordMatch(_ m:Match) {
        guard !m.recorded,self[m.mode] === m else {return}
        if m.mode == .world {draw?.update(m)}
        if m.mode == .circuit {submitFrame(m)}
        career.recordMatch(m)
    }
    func settle(_ m:Match, result:Physics, stroke:Stroke) {
        m.resolve(result,stroke)
        if let d=m.drill {
            if let grade=m.lastGrade {
                career.attempts[d.rawValue,default:0]+=1
                if grade.passed && !career.completedDrills.contains(d.rawValue) {career.completedDrills.append(d.rawValue)}
            }
        } else {recordMatch(m)}
    }
    func restorePending() -> Bool {
        var changed=false
        for m in [practice,ranking,journey,exhibition,campaign].compactMap({$0})+Array(practiceShelf.values) {
            guard let stroke=m.pending else {continue}
            var sim=Physics(balls:m.frame.balls,shot:stroke.shot)
            sim.finish()
            settle(m,result:sim,stroke:stroke)
            changed=true
        }
        return changed
    }
    func validate() -> Bool {
        guard schema==1,(0...5).contains(career.round),(0...3).contains(career.qualified),
              (880...1680).contains(career.rating),
              [career.rankedWins,career.rankedLosses,career.winStreak,career.bestStreak,career.titles,
               career.entries,career.fullTitles,career.visits,career.high,career.centuries]
                .allSatisfy({(0...1_000_000_000).contains($0)}),
              career.attempts.values.allSatisfy({(0...1_000_000_000).contains($0)}),
              journey.map({$0.mode == .ladder || $0.mode == .world}) ?? true,
              exhibition.map({$0.mode == .exhibition && $0.bestOf==1 && $0.stage==0 && $0.rival.proID != nil}) ?? true,
              ranking.map({$0.mode == .ranking}) ?? true,practice.map({$0.mode == .practice}) ?? true,
              practiceShelf.allSatisfy({$0.value.isPractice && $0.key == $0.value.drill?.rawValue}),
              career.recent.allSatisfy({$0.frames.count==2 && ($0.report?.valid ?? true)}),
              (0...1).contains(options.soundLevel),(0.5...4.0).contains(options.speedAI),
              (0.3...3.0).contains(options.sensitivity),(0.15...1.3).contains(options.elevation),options.lastGuide != .off else {return false}
        func sane(_ frame:Frame)->Bool {
            guard (22...23).contains(frame.balls.count),frame.scores.count==2,frame.high.count==2,
                  (frame.scores+frame.high+[frame.run]).allSatisfy({(0...1_000_000_000).contains($0)}),
                  (0...1).contains(frame.turn),frame.balls[0].on else {return false}
            for (i,b) in frame.balls.enumerated() where b.id != i || !b.p.x.isFinite ||
                !b.p.y.isFinite || b.roll.len>20 || b.v.len>20 || abs(b.side)>20 || (b.on && (abs(b.p.x)>1.0 || abs(b.p.y)>1.9)) {return false}
            return frame.specialStateValid && (frame.winner.map{ (0...1).contains($0) } ?? true)
        }
        func safe(_ s:Shot) -> Bool {
            s.yaw.isFinite && (0...1).contains(s.power) && s.spin.len<=1.000001
        }
        func validPlan(_ p:Plan,limit:Int)->Bool {
            safe(p.shot) && (1..<limit).contains(p.ball) && (p.pocket.map { (0...5).contains($0) } ?? true)
            && (p.freeBall.map { (16...21).contains($0) } ?? true)
            && (p.cuePlacement.map { abs($0.x) <= 1 && abs($0.y) <= 1.9 } ?? true)
        }
        func validStroke(_ s:Stroke,in frame:Frame)->Bool {
            let limit=frame.balls.count
            guard limit>=2 else {return false}
            func valid(_ p:Plan)->Bool {validPlan(p,limit:limit)}
            if let plan=s.insight {
                guard valid(plan.intended),plan.intended.ball==s.choice?.id,
                      plan.intended.tactic==s.tactic,plan.intended.pocket==s.choice?.pocket,
                      plan.next.map(valid) ?? true,plan.alternative.map(valid) ?? true,
                      plan.insurance.map(valid) ?? true,
                      plan.following.map({(1..<limit).contains($0)}) ?? true,
                      plan.difficulty.map({(0...2).contains($0)}) ?? true else {return false}
            }
            if let choice=s.choice {
                guard (1..<limit).contains(choice.id),choice.pocket.map({(0...5).contains($0)}) ?? true else {return false}
            }
            return safe(s.shot) && [s.nominated,s.freeBall].compactMap({$0}).allSatisfy({(16...21).contains($0)})
        }
        for m in [practice,ranking,journey,exhibition,campaign].compactMap({$0})+Array(practiceShelf.values) {
            let special:SpecialRule?=m.drill == .golden ? .gold:m.event?.rule.special
            guard sane(m.frame),m.frame.special==special,
                  (m.clock != nil || (m.contest==nil && m.lagWinner==nil && m.blueStarter==nil)),
                  m.contest?.valid != false,
                  m.lagWinner.map({ (0...1).contains($0) && (m.contest == nil || m.contest?.winner==$0) }) ?? true,
                  m.blueStarter.map({ (0...1).contains($0) && m.frame.blueDecider }) ?? true,
                  m.mode == .circuit || (m.clock==nil && m.eventIndex==nil) else {return false}
            guard m.report?.valid != false, m.draftTarget.map({(1..<m.frame.balls.count).contains($0)}) ?? true,
                  [m.draftColor,m.draftFree].compactMap({$0}).allSatisfy({(16...21).contains($0)}),
                  m.stats.allSatisfy({ stats in
                [stats.shots,stats.scores,stats.fouls,stats.centuries,stats.safetyCount,stats.middleCount,stats.bankCount,stats.maximums ?? 0,stats.golds ?? 0]
                    .allSatisfy({ (0...1_000_000_000).contains($0) })
            }),m.draft.map(safe) ?? true,m.pending.map({validStroke($0,in:m.frame)}) ?? true,m.drillStart.map(sane) ?? true,
                  m.high.count==2,m.stats.count==2,m.frames.count==2,
                  (0...1_000_000_000).contains(m.shotSerial),(1...35).contains(m.bestOf),m.stage>=0,
                  m.frames.allSatisfy({(0...m.bestOf/2+1).contains($0)}),
                  (0...1).contains(m.rival.skill),(0...10000).contains(m.rival.rating),
                  (0...1_000_000_000).contains(m.drillShots) else {return false}
            if let notes=m.studies {
                guard m.rival.proID != nil,notes.count<=Match.studyLimit,
                      notes.allSatisfy({ $0.frame.turn==1 && $0.stroke.insight != nil }) else {return false}
            }
            for history in (m.studies ?? []) + [m.memo].compactMap({$0}) {
                let r=history.report
                guard sane(history.frame),history.frame.special==m.frame.special,
                      validStroke(history.stroke,in:history.frame),
                      r.first.allSatisfy({(1..<history.frame.balls.count).contains($0)}),
                      (r.potted + r.rails).allSatisfy({history.frame.balls.indices.contains($0)}),
                      r.blueJawPocket.map({(-1...5).contains($0)}) ?? true,
                      r.pockets.count == r.potted.count,
                      r.pockets.allSatisfy({(0...5).contains($0)}) else {return false}
            }
            if m.mode == .ladder && m.stage>=3 || m.mode == .world && m.stage>=5 || (m.drill != nil) != m.isPractice {return false}
            if let id=m.rival.proID {
                guard (m.mode == .world || m.mode == .exhibition || m.mode == .circuit),(1...32).contains(id),Pro.byID(id) != nil else {return false}
            }
            if m.mode != .world && m.mode != .circuit && (m.roundSkill != nil || m.frameStartSerial != nil) {return false}
        }
        guard tourValid() else {return false}
        if let draw {return draw.valid(career:career,journey:journey)}
        if journey?.rival.proID != nil || journey?.roundSkill != nil || journey?.frameStartSerial != nil {return false}
        return true
    }
}
final class Journal {
    let folder:URL
    let state:Season
    private(set) var error:String?
    private var previous:Data?
    private var needsArchive=false
    private let encoder=JSONEncoder()
    private var active:URL {folder.appendingPathComponent("season.json")}
    private var backup:URL {folder.appendingPathComponent("season.bak")}
    init(directory:URL) {
        folder=directory
        encoder.outputFormatting=[.sortedKeys]
        let decoder=JSONDecoder()
        var season:Season?
        for (i,name) in ["season.json","season.bak"].enumerated() {
            let url=directory.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath:url.path) else {continue}
            if let data=try? Data(contentsOf:url), let test=try? decoder.decode(Season.self,from:data),test.validate() {
                season=test
                if i==1 {error="已恢复上一次备份。"}
                if i==0 {previous=data}
                break
            } else {
                needsArchive=true
                error="存档无法读取，原文件会单独保留。"
            }
        }
        state=season ?? Season()
        if state.restorePending() { save() }
    }
    func save() {
        do {
            let data=try encoder.encode(state)
            if data==previous {return}
            guard state.validate() else {throw GameError("游戏记录不完整，已保留上一份存档。")}
            let fm=FileManager.default
            try fm.createDirectory(at:folder,withIntermediateDirectories:true)
            if needsArchive {
                if fm.fileExists(atPath:active.path) {
                    try fm.moveItem(at:active,to:folder.appendingPathComponent("recovery-"+UUID().uuidString+".json"))
                }
                needsArchive=false
            }
            if let previous {try previous.write(to:backup,options:.atomic)}
            try data.write(to:active,options:.atomic)
            previous=data
            if error?.hasPrefix("无法保存") == true {error=nil}
        } catch let problem {
            error="无法保存 · \(problem.localizedDescription)"
        }
    }
}
