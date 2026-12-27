import Foundation

/// Headless career and persistence regression suite. This executable never
/// opens the app's save directory. Every journal lives under one new UUID.
@main
struct GameTests {
    private static let fm = FileManager.default
    private static var checks = 0
    private static var issues: [String] = []
    private static var playedFinals = 0

    private static func check(_ ok: Bool, _ note: String, _ line: Int = #line) {
        checks += 1
        if !ok { issues.append("Line \(line): \(note)") }
    }

    private static func need<T>(_ value: T?, _ note: String) throws -> T {
        guard let value else { throw GameError(note) }
        return value
    }

    private static func data<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(value)
    }

    private static func reopen(_ log: Journal) throws -> Journal {
        log.save()
        check(log.error == nil, "clean save: \(log.error ?? "")")
        let next = Journal(directory:log.folder)
        check(next.error == nil && next.state.validate(), "clean reload")
        try check(data(log.state) == data(next.state), "save preserves every field")
        return next
    }

    /// Set up a legal final black with the cue pointing across the table.
    /// This exercises a real physics pot for every deciding stroke but avoids
    /// treating a computer-vs-computer match as a deterministic test fixture.
    private static func black(_ m: Match, winner: Int, run: Int = 0) -> Stroke {
        var f = Frame(first:winner, seed:m.sequence)
        for i in 1...20 { f.balls[i].on = false }
        f.balls[0] = Ball(0,V(0,0))
        f.balls[21] = Ball(21,V(0.46,0))
        f.inHand = false
        f.target = 7
        f.scores[winner] = run
        f.high[winner] = run
        f.run = run
        m.frame = f
        return Stroke(shot:Shot(yaw:.pi/2, power:0.27), tactic:.middle)
    }

    @discardableResult private static func play(_ s: Season, _ m: Match, _ stroke: Stroke) -> Physics {
        m.pending = stroke
        var sim = Physics(balls:m.frame.balls,shot:stroke.shot)
        sim.finish()
        check(sim.settled, "simulation settled")
        s.settle(m,result:sim,stroke:stroke)
        check(m.pending == nil && m.memo?.report == sim.report, "one settlement and shot history")
        return sim
    }

    private static func winFrame(_ s: Season, _ m: Match, _ player: Int) {
        let before = m.frames
        let stroke = black(m,winner:player)
        let result = play(s,m,stroke)
        playedFinals += 1
        check(result.report.first == [21] && result.report.potted == [21], "legal black")
        check(m.frame.winner == player && m.frame.scores[player] == 7, "actual pot wins frame")
        check(m.frames[player] == before[player]+1 && m.frames[1-player] == before[1-player],
              "one frame added")
        let counted = m.frames
        m.finishFrame()
        check(m.frames == counted, "cannot count the same frame twice")
    }

    private static func ranking(_ folder: URL) throws {
        var log = Journal(directory:folder)
        let fresh = log.state.career
        check(fresh.rank == 32 && fresh.rating == 900 && !fresh.worldReady, "starting point")
        check(Tour.ladder.count == 31 && Set(Tour.ladder.map(\.name)).count == 31, "distinct ranking rivals")
        for (a,b) in zip(Tour.ladder,Tour.ladder.dropFirst()) {
            check(a.rating < b.rating && a.skill < b.skill, "rank difficulty progression")
        }
        func ranked(_ s: Season, winner: Int) throws {
            let old = s.career
            let m = s.stage(.ranking)
            check(m.bestOf == 1 && m.rival == old.opponent && m.stage == old.played, "daily match")
            s.career.recordMatch(m)
            check(!m.recorded && s.career.played == old.played, "no early points")
            let expected = old.change(against:m.rival,win:winner==0)
            winFrame(s,m,winner)
            check(m.done && m.recorded && m.ratingDelta == expected && s.career.rating == old.rating + expected,
                  "ranking delta")
            check(s.career.played == old.played+1 && s.career.visits == old.visits+1, "one match logged")
            check(s.career.recent.first?.delta == expected && s.career.recent.first?.frames == m.frames,
                  "history records original result")
            let result = try data(s)
            s.career.recordMatch(m)
            try check(data(s) == result, "no double ranking credit")
        }
        try ranked(log.state,winner:0)
        try ranked(log.state,winner:0)
        check(log.state.career.winStreak == 2, "winning streak")
        log = try reopen(log)
        let old = try data(log.state)
        let stored = try need(log.state.ranking,"missing completed ranking match")
        log.state.career.recordMatch(stored)
        try check(data(log.state) == old && log.state.resumable == nil, "recorded flag survives restart")
        try ranked(log.state,winner:1)
        check(log.state.career.winStreak == 0 && log.state.career.bestStreak == 2, "loss breaks streak")
        for _ in 0..<16 where !log.state.career.worldReady { try ranked(log.state,winner:0) }
        check(log.state.career.qualified == 0 && log.state.career.rank <= 16 &&
              log.state.career.hasEarnedSeed && log.state.career.worldReady, "direct world seed")
        for _ in 0..<30 { try ranked(log.state,winner:1) }
        check(log.state.career.rank > 16 && log.state.career.worldReady, "earned seed retained")
        check(log.state.career.recent.count == 18 && log.state.career.rating == 880, "history limit and floor")
        let world = log.state.stage(.world)
        try ranked(log.state,winner:0)
        check(log.state.journey === world && log.state.resumable === world, "ranking keeps world table")
        for _ in 0..<30 { try ranked(log.state,winner:0) }
        check(log.state.career.rank == 1 && log.state.career.rating == 1680, "rating ceiling")
        _ = try reopen(log)
    }

    private static func road(_ folder: URL) throws {
        var log = Journal(directory:folder)
        let rivals = Tour.qualifiers + Tour.world
        check(zip(rivals,rivals.dropFirst()).allSatisfy {$0.skill < $1.skill}, "increasing challenge")
        check(Tour.world.map(\.style) == [.position,.long,.bank,.safety,.middle], "distinct master styles")
        for stage in 0..<3 {
            let failed = log.state.stage(.ladder)
            check(failed.stage == stage && failed.bestOf == 1 && failed.rival == Tour.qualifiers[stage],
                  "qualifier stage")
            check(failed.frame.balls.filter { $0.on && $0.value == 1 }.count == [0,3,6][stage] &&
                  failed.frame.target == (stage == 0 ? 2:1), "qualifier layout")
            failed.frame.concede(0)
            failed.finishFrame()
            log.state.career.recordMatch(failed)
            check(failed.done && failed.recorded && log.state.career.qualified == stage, "retry at same gate")
            let retry = log.state.stage(.ladder)
            check(retry.rival == failed.rival && retry.frames == [0,0], "fresh qualifier")
            winFrame(log.state,retry,0)
            check(log.state.career.qualified == stage+1 && log.state.career.worldReady == (stage==2),
                  "qualification checkpoint")
            log = try reopen(log)
        }
        check(log.state.career.rating == 900 && log.state.career.played == 0, "qualifiers do not alter rankings")
        let formats = [[1,3,5,7,9],[19,25,25,33,35]]
        for (edition,format) in formats.enumerated() {
            log.state.career.full = edition == 1
            for (stage,best) in format.enumerated() {
                if stage == 1 {
                    let failed = log.state.stage(.world)
                    for i in 0..<(best/2+1) {
                        if i > 0 { failed.resetTable() }
                        winFrame(log.state,failed,1)
                    }
                    check(failed.done && failed.recorded && log.state.career.round == stage,
                          "loss retains world checkpoint")
                    log = try reopen(log)
                }
                var m = log.state.stage(.world)
                check(m.bestOf == best && m.stage == stage && m.rival.proID != nil &&
                      m.rival.proID == log.state.draw?.opponent(stage)?.id, "round format and drawn opponent")
                check(log.state.career.entries == edition+1 && log.state.career.joined, "one entry per edition")
                let previous = log.state.career.visits
                // Take every match to its decider, alternating the breaker.
                for i in 0..<best {
                    if i > 0 { m.resetTable() }
                    check(m.frameIndex == i+1 && m.frame.turn == i%2 && m.frame.inHand,
                          "alternating frame opener")
                    check(m.memo == nil && m.frame.scores == [0,0] && m.frame.target == 1 &&
                          m.frame.balls == Table.rack(), "fresh competition rack")
                    winFrame(log.state,m,i%2)
                    check(m.done == (i==best-1) && m.recorded == m.done && m.frameIndex == i+1,
                          "race to the required majority")
                    check(log.state.career.visits == previous + (m.done ? 1:0), "only finished matches count")
                    if i == best-2 {
                        log = try reopen(log)
                        m = try need(log.state.journey,"missing suspended world match")
                        check(log.state.resumable === m && m.frames == [best/2,best/2], "decider saved")
                        m.finishFrame()
                        check(m.frames == [best/2,best/2], "closed frame stays counted after reload")
                    }
                }
                check(m.frames == [best/2+1,best/2] && m.stats[0].middleCount == best/2+1, "match statistics")
                check(log.state.career.round == stage+1 && log.state.career.titles == edition+(stage==4 ? 1:0),
                      "advance and award only after final")
                let once = try data(log.state)
                log.state.recordMatch(m)
                try check(data(log.state) == once, "round and title credited once")
                log = try reopen(log)
            }
            check(log.state.career.fullTitles == edition && log.state.career.titles == edition+1 &&
                  log.state.career.round == 5 && log.state.resumable == nil, "world title persists")
        }
        check(log.state.career.visits == 18 && log.state.career.played == 0 &&
              log.state.career.rating == 900, "separate career ledgers")
    }

    private static func pending(_ folder: URL) throws {
        let log = Journal(directory:folder)
        let m = log.state.stage(.ranking)
        let stroke = black(m,winner:0,run:93)
        let original = m.frame
        m.draft = stroke.shot
        log.save()
        m.pending = stroke
        m.draft = nil
        log.save()
        let active = folder.appendingPathComponent("season.json")
        let backup = folder.appendingPathComponent("season.bak")
        let atImpact = try Data(contentsOf:active)
        var live = Physics(balls:original.balls,shot:stroke.shot)
        for _ in 0..<18 { live.tick() }
        check(!live.settled && live.balls != original.balls && m.frame == original, "interrupted while moving")
        // The abandoned process has not committed its simulation. Launch a
        // fresh reader, then compare with an uninterrupted solver run.
        let restored = Journal(directory:folder)
        let match = try need(restored.state.ranking,"missing resumed match")
        live.finish()
        log.state.settle(m,result:live,stroke:stroke)
        try check(data(log.state) == data(restored.state), "resume reproduces continuous result exactly")
        check(match.pending == nil && match.memo?.frame == original && match.memo?.report == live.report,
              "history restored at shot boundary")
        check(match.done && match.recorded && restored.state.career.rankedWins == 1 &&
              restored.state.career.high == 100 && restored.state.career.centuries == 1, "century and one win")
        check(!restored.state.restorePending(), "nothing left to settle")
        try check(Data(contentsOf:backup) == atImpact, "impact state kept as backup")
        let oneResult = try data(restored.state)
        let fresh = Journal(directory:folder)
        try check(data(fresh.state) == oneResult, "second launch does not score again")
        let broken = Data("{truncated".utf8)
        try broken.write(to:active,options:.atomic)
        let fallback = Journal(directory:folder)
        try check(fallback.error != nil && data(fallback.state) == oneResult, "recover shot from pending backup")
        let files = try fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
        let preserved = try need(files.first { $0.lastPathComponent.hasPrefix("recovery-") }, "missing archive")
        try check(Data(contentsOf:preserved) == broken, "broken save preserved unmodified")
        try check(data(Journal(directory:folder).state) == oneResult, "recovered score stable")
    }

    private static func interruptedPlay(_ folder: URL) throws {
        // Resume a non-terminal, full-rack break and retain a different mode's
        // paused aim. This is the same pending-command boundary used at impact.
        let log = Journal(directory:folder)
        let other = log.state.stage(.practice,drill:.lineup)
        other.draft = Shot(yaw:0.18,power:0.42,spin:V(0.2,0.3))
        let untouched = try data(other)
        let ranking = log.state.stage(.ranking)
        let action = Stroke(shot:Coach.opener(ranking.frame.balls),tactic:.safety)
        ranking.pending = action
        log.save()
        let continuous = play(log.state,ranking,action)
        let next = Journal(directory:folder)
        let resumed = try need(next.state.ranking,"missing mid-frame match")
        check(continuous.report.first.isEmpty == false && continuous.report.time > 0,
              "physical opening struck a ball")
        try check(data(resumed) == data(ranking) && data(next.state.practice) == untouched,
                  "break recovered; other table untouched")
        check(!resumed.done && resumed.shotSerial == 1 && resumed.pending == nil &&
              resumed.sequence == ranking.sequence && next.state.career.played == 0,
              "unfinished match retains its shot seed without credit")

        // A CPU miss must survive quitting before the player accepts the
        // position or requests a replay. Restoring balls preserves penalties.
        let qualifier = next.state.stage(.ladder)
        qualifier.frame.turn = 1
        let prior = qualifier.frame
        let miss = Stroke(shot:Shot(yaw:.pi,power:0.04),tactic:.escape)
        qualifier.pending = miss
        next.save()
        var restored = Journal(directory:folder)
        var current = try need(restored.state.journey,"missing interrupted CPU stroke")
        check(current.offeredReplay && current.memo?.ruling.miss == true && current.frame.scores == [4,0],
              "CPU miss replay offered on resume")
        check(current.askAgain(restore:true) && current.frame.balls == prior.balls &&
              current.frame.turn == 1 && current.frame.scores == [4,0], "player requests original balls")
        check(!current.askAgain(restore:true), "replay decision applies once")
        play(restored.state,current,miss)
        check(current.askAgain(restore:true) && current.frame.missWarning, "third miss warning")
        restored = try reopen(restored)
        current = try need(restored.state.journey,"missing warned frame")
        check(current.frame.missWarning && current.frame.scores == [8,0], "warning persists")
        play(restored.state,current,miss)
        check(current.done && current.recorded && current.frame.winner == 0 &&
              restored.state.career.qualified == 1 && current.stats[1].fouls == 3,
              "third miss awards one qualifier")
        try check(data(restored.state.ranking) == data(ranking) && data(restored.state.practice) == untouched,
                  "journey keeps ranking and practice unchanged")

        let firstDrill = restored.state.stage(.practice,drill:.straight)
        firstDrill.pending = Stroke(shot:Coach.aim(firstDrill))
        restored.save()
        let practice = Journal(directory:folder)
        check(practice.state.practice?.lastGrade?.passed == true &&
              practice.state.career.attempts["straight"] == 1 &&
              practice.state.career.completedDrills == ["straight"], "recover a graded practice stroke")
        let repeated = try reopen(practice)
        check(repeated.state.career.attempts["straight"] == 1 &&
              repeated.state.career.completedDrills == ["straight"], "do not re-grade on launch")
        let lineup = repeated.state.stage(.practice,drill:.lineup)
        try check(data(lineup) == untouched, "shelved pre-impact practice draft remains available")
    }

    private static func practice(_ folder: URL) throws {
        var log = Journal(directory:folder)
        let s = log.state
        let running = s.stage(.ranking)
        let journey = s.stage(.ladder)
        let rankingBefore = try data(running), journeyBefore = try data(journey)
        s.options.guides = .basic
        s.options.toggleGuides()
        check(!s.options.guideOn && s.options.lastGuide == .basic, "guides hidden")
        let solo = s.stage(.practice,drill:.solo)
        let opener = Stroke(shot:Coach.opener(solo.frame.balls))
        play(s,solo,opener)
        check(solo.lastGrade == nil && !solo.cpuTurn && solo.drillShots == 1, "solo remains playable")
        let layout = solo.frame
        let draft = Shot(yaw:1.25,power:0.34,spin:V(0.23,-0.49))
        solo.draft = draft
        let straight = s.stage(.practice,drill:.straight)
        check(s.practiceShelf[Drill.solo.rawValue] === solo && s.resumable === straight,
              "another practice table goes on shelf")
        let before = straight.frame
        let shot = Coach.aim(straight)
        let guide = Prediction(balls:before.balls,shot:shot)
        let sim = play(s,straight,Stroke(shot:shot))
        check(guide.first == sim.report.first.first && guide.pot == sim.report.pockets.first &&
              guide.pot == 5 && straight.lastGrade?.passed == true, "first practice and prediction agree")
        check(s.resumable === journey && !straight.recorded && s.career.attempts["straight"] == 1,
              "completed drill is not a live match")
        straight.retryPractice()
        check(straight.frame == before && straight.draft == shot && straight.lastGrade == nil &&
              straight.drillShots == 0 && straight.memo == nil, "retry restores stroke and balls")
        play(s,straight,Stroke(shot:shot))
        check(s.career.completedDrills == ["straight"] && s.career.attempts["straight"] == 2,
              "repeat pass counts attempts, not duplicate completion")
        log = try reopen(log)
        check(log.state.options.guides == .off, "hidden guides persisted")
        log.state.options.toggleGuides()
        check(log.state.options.guides == .basic, "restore previous guide mode")
        let resumed = log.state.stage(.practice,drill:.solo)
        check(resumed.frame == layout && resumed.draft == draft && resumed.memo?.stroke.shot == opener.shot,
              "shelved solo table restored")
        try check(data(log.state.ranking) == rankingBefore && data(log.state.journey) == journeyBefore,
                  "practice leaves both competitive modes intact")
        check(log.state.career.visits == 0 && log.state.career.rating == 900, "practice awards no rating")
        for drill in Drill.allCases where drill.single {
            let d = log.state.stage(.practice,drill:drill)
            let plan = try need(Coach.plan(in:d.frame,drill:drill),"no solution for \(drill)")
            play(log.state,d,Stroke(shot:plan))
            check(d.lastGrade?.passed == true, "coach \(drill) — \(d.lastGrade?.reason ?? "no grade")")
        }
        let colours = log.state.stage(.practice,drill:.colours)
        let plan = try need(Coach.plan(in:colours.frame,drill:.colours),"no clearance line")
        play(log.state,colours,Stroke(shot:plan))
        check(colours.frame.run == 2 && colours.frame.target == 3 && colours.lastGrade == nil,
              "multi-stroke practice advances to green")
        let finishing = log.state.stage(.practice,drill:.solo)
        let final = black(finishing,winner:0)
        play(log.state,finishing,Stroke(shot:Shot(yaw:.pi,power:0.04)))
        check(finishing.lastGrade?.passed == false && !log.state.career.completedDrills.contains("solo"),
              "foul on final black cannot count as clearing the table")
        finishing.retryPractice()
        play(log.state,finishing,final)
        check(finishing.lastGrade?.passed == true && log.state.career.completedDrills.contains("solo"),
              "legal final black completes solo")
        let continued = log.state.stage(.practice,drill:.colours)
        check(continued.frame.target == 3 && continued.frame.run == 2 && continued.drillShots == 1,
              "restore unfinished clearance from shelf")
        continued.resetTable()
        check(continued.frame == continued.drillStart && continued.drillShots == 0 &&
              continued.memo == nil && continued.lastGrade == nil, "restart clears only current drill")
        _ = try reopen(log)
    }

    private static func validation(_ folder: URL) throws {
        let log = Journal(directory:folder)
        let s = log.state
        _ = s.stage(.practice,drill:.lineup)
        _ = s.stage(.ranking)
        _ = s.stage(.ladder)
        log.save()
        let current = folder.appendingPathComponent("season.json")
        let old = try Data(contentsOf:current)
        func invalid(_ label: String, line: Int = #line, _ change: (Season) -> Void) throws {
            let test = try JSONDecoder().decode(Season.self,from:old)
            change(test)
            check(!test.validate(), "reject \(label)", line)
        }
        try invalid("impossible career round") { $0.career.round = 6 }
        try invalid("unknown qualifier") { $0.career.qualified = 4 }
        try invalid("impossible rating") { $0.career.rating = -1 }
        try invalid("overflowing career counters") {
            $0.career.rankedWins = Int.max
            $0.career.rankedLosses = 1
        }
        try invalid("invalid attempt tally") { $0.career.attempts["bank"] = Int.max }
        try invalid("negative title count") { $0.career.titles = -1 }
        try invalid("invalid AI speed") { $0.options.speedAI = 0 }
        try invalid("invalid view height") { $0.options.elevation = -1 }
        try invalid("unusable guide toggle") { $0.options.lastGuide = .off }
        try invalid("impossible sound level") { $0.options.soundLevel = 2 }
        try invalid("missing ball") { $0.ranking?.frame.balls.removeLast() }
        try invalid("cue off table") { $0.ranking?.frame.balls[0].on = false }
        try invalid("wrong ball order") { $0.ranking?.frame.balls[1].id = 3 }
        try invalid("off-cloth position") { $0.ranking?.frame.balls[1].p = V(2,2) }
        try invalid("non-finite position") { $0.ranking?.frame.balls[1].p = V(.infinity,0) }
        try invalid("missing frame score") { $0.practice?.frame.scores = [] }
        try invalid("impossible frame score") { $0.practice?.frame.scores = [0,Int.max] }
        try invalid("negative break") { $0.practice?.frame.run = -1 }
        try invalid("unknown target") { $0.ranking?.frame.target = 8 }
        try invalid("invalid turn") { $0.journey?.frame.turn = 2 }
        try invalid("negative serial") { $0.ranking?.shotSerial = -1 }
        try invalid("overflowing serial") { $0.ranking?.shotSerial = Int.max }
        try invalid("impossible race score") { $0.ranking?.frames = [2,0] }
        try invalid("impossible race length") { $0.ranking?.bestOf = Int.max }
        try invalid("rival skill") { $0.ranking?.rival.skill = 2 }
        try invalid("rival rating") { $0.ranking?.rival.rating = Int.min }
        try invalid("invalid qualifier index") { $0.journey?.stage = 3 }
        try invalid("invalid world index") { $0.journey = Match(.world,Tour.world[4],5) }
        try invalid("wrong journey slot") { $0.journey = Match(.ranking,Tour.ladder[7],7) }
        try invalid("wrong practice slot") { $0.practice = $0.journey }
        try invalid("wrong ranking slot") { $0.ranking = $0.journey }
        try invalid("wrong shelf entry") { $0.practiceShelf["solo"] = $0.ranking }
        try invalid("wrong shelf key") { $0.practiceShelf["bank"] = $0.practice }
        try invalid("broken stats") { $0.ranking?.stats = [] }
        try invalid("missing practice drill") { $0.practice?.drill = nil }
        try invalid("invalid practice counter") { $0.practice?.drillShots = Int.max }
        // Feed invalid values only to validation. No malformed pending shot is
        // ever simulated and no malformed ball identifier is used for lookup.
        try invalid("overflowing shot statistics") {
            $0.ranking?.stats[0].shots = Int.max
            $0.ranking?.pending = Stroke(shot:Shot())
        }
        try invalid("bad pending shot") { $0.journey?.pending = Stroke(shot:Shot(power:2)) }
        try invalid("bad stored aim") { $0.ranking?.draft = Shot(spin:V(2,0)) }
        try invalid("invalid practice starting balls") { $0.practice?.drillStart?.balls = [] }
        let recorded = History(frame:Frame(),stroke:Stroke(shot:Shot()),ruling:Ruling(),
                               report:StrokeReport(first:[1],potted:[1],pockets:[3]))
        try invalid("bad historical frame") {
            $0.ranking?.memo = recorded
            $0.ranking?.memo?.frame.turn = 5
        }
        try invalid("bad historical first contact") {
            $0.practice?.memo = recorded
            $0.practice?.memo?.report.first = [99]
        }
        try invalid("bad historical pocket") {
            $0.ranking?.memo = recorded
            $0.ranking?.memo?.report.pockets = [-1]
        }
        try invalid("bad historical force") {
            $0.ranking?.memo = recorded
            $0.ranking?.memo?.stroke.shot.power = Double.greatestFiniteMagnitude
        }
        s.career.rating = 0
        log.save()
        try check(log.error != nil && Data(contentsOf:current) == old, "invalid save cannot replace good data")
        s.career.rating = 960
        log.save()
        check(log.error == nil, "can save after local validation failure")
        let broken = try JSONDecoder().decode(Season.self,from:old)
        broken.career.qualified = 9
        let corrupt = try data(broken)
        try corrupt.write(to:current,options:.atomic)
        let restored = Journal(directory:folder)
        try check(restored.error != nil && data(restored.state) == old, "reject parseable corrupt active file")
        restored.save()
        try check(Data(contentsOf:current) == old, "backup restored as active")
        let names = try fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
        let archive = try need(names.first { $0.lastPathComponent.hasPrefix("recovery-") }, "lost invalid file")
        try check(Data(contentsOf:archive) == corrupt, "preserve corrupted JSON")
        var future = try need(try JSONSerialization.jsonObject(with:old) as? [String:Any],"save must be JSON object")
        future["schema"] = 999
        try JSONSerialization.data(withJSONObject:future).write(to:current,options:.atomic)
        let unknown = Journal(directory:folder)
        try check(unknown.error != nil && data(unknown.state) == old, "unsupported schema uses known backup")
        try Data("bad".utf8).write(to:current)
        try Data("bad backup".utf8).write(to:folder.appendingPathComponent("season.bak"))
        let reset = Journal(directory:folder)
        check(reset.error != nil && reset.state.validate() && reset.state.ranking == nil,
              "clean start when neither snapshot is valid")
        reset.save()
        try check(data(Journal(directory:folder).state) == data(Season()), "fallback saved safely")
    }

    private static func replayChoice() {
        let m=Match(.world,Tour.world[3],3,7,seed:115)
        let before=m.frame
        for idx in 1...3 {
            let stroke=Stroke(shot:Shot(yaw:0,power:0.012))
            var physics=Physics(balls:m.frame.balls,shot:stroke.shot)
            physics.finish()
            m.resolve(physics,stroke)
            if idx<3 {
                check(m.requestedByCPU == true && m.frame.turn==0,"master requests replacement")
                check(m.frame.balls==before.balls && m.frame.scores == [0,idx*4],"positions reset but not penalty")
            }
            if idx==2 {check(m.frame.missWarning,"third miss warning")}
        }
        check(m.frame.winner==1 && m.frames==[0,1],"third miss loses one frame")
    }

    static func main() {
        do {
            let root = URL(fileURLWithPath:"/private/tmp",isDirectory:true)
                .appendingPathComponent("baize-tour-game-tests-"+UUID().uuidString,isDirectory:true)
            try fm.createDirectory(at:root,withIntermediateDirectories:false)
            defer {
                do { try fm.removeItem(at:root) }
                catch { issues.append("Temporary test directory cleanup: \(error.localizedDescription)") }
            }
            try ranking(root.appendingPathComponent("ranking"))
            try road(root.appendingPathComponent("road"))
            try pending(root.appendingPathComponent("pending"))
            try interruptedPlay(root.appendingPathComponent("interrupted"))
            try practice(root.appendingPathComponent("practice"))
            try validation(root.appendingPathComponent("validation"))
            replayChoice()
        } catch { issues.append(error.localizedDescription) }
        for issue in issues { print("FAIL:",issue) }
        print("Game: \(checks) checks, \(playedFinals) simulated final blacks, \(issues.count) failures.")
        if !issues.isEmpty { exit(1) }
    }
}
