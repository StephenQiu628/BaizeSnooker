import Foundation

/// Headless bracket, save compatibility and exhibition regression tests.
/// Use an isolated journal. Fast-forward fixtures by conceding complete
/// frames, and use the physics engine for the interrupted-shot fixtures.
@main
struct WorldDrawTests {
    private static var checks=0
    private static func check(_ ok:Bool,_ note:String,_ line:Int = #line) {
        if !ok {fatalError("World draw line \(line): "+note)}
        checks+=1
    }

    private static func season(_ full:Bool=false)->Season {
        let s=Season()
        s.career.qualified=3
        s.career.full=full
        return s
    }

    private static func frame(_ s:Season,_ m:Match,_ winner:Int) {
        if m.frame.winner != nil {m.resetTable()}
        m.frame.concede(1-winner)
        m.finishFrame()
        s.recordMatch(m)
    }

    private static func finish(_ s:Season,_ m:Match,_ winner:Int) {
        while !m.done {frame(s,m,winner)}
    }

    private static func interruptedBlack(_ m:Match) {
        var f=Frame(first:0,seed:m.sequence)
        for i in 1...20 {f.balls[i].on=false}
        f.balls[0]=Ball(0,V(0,0))
        f.balls[21]=Ball(21,V(0.46,0))
        f.target=7;f.inHand=false
        m.frame=f
        m.pending=Stroke(shot:Shot(yaw:.pi/2,power:0.27),tactic:.middle)
    }

    private static func reload(_ log:Journal)->Journal {
        log.save()
        check(log.error==nil,log.error ?? "save")
        let next=Journal(directory:log.folder)
        check(next.error==nil && next.state.validate(),next.error ?? "load")
        return next
    }

    private static func distribution() {
        var missing=Set<Int>(), opponents=Set<Int>()
        var upset=[0,0],champions=[Set<Int>(),Set<Int>()]
        var covariance=0.0,variance=0.0
        let samples=240
        for seed in 1...samples {
            for f in 0...1 {
                let s=season(f==1)
                let draw=s.drawWorld(seed:UInt64(seed))
                check(draw.rounds.map{$0.count}==[16,8,4,2,1],"all 31 slots")
                let ids=Set(draw.rounds[0].flatMap{$0.ids})
                check(ids.count==32 && ids.contains(0),"unique entrants")
                let excluded=Set(17...32).subtracting(ids)
                check(excluded.count==1,"one replaced qualifier")
                missing.formUnion(excluded)
                check(draw.rounds[0].map{$0.ids[0]}==[1,16,9,8,5,12,13,4,3,14,11,6,7,10,15,2],"seed positions")
                opponents.insert(draw.opponent(0)!.id)
                if f==0 {
                    for id in 1...32 {
                        let x=draw.form(id,round:0), y=draw.form(id,round:1)
                        covariance+=x*y;variance+=x*x
                    }
                }
                let m=s.stage(.world)
                finish(s,m,1)
                let completed=s.draw!
                check(completed.eliminated && completed.rounds.joined().allSatisfy{$0.done},"simulated through final")
                check(s.validate(),"complete elimination structurally valid")
                champions[f].insert(completed.champion!)
                for tie in completed.rounds[0] where !tie.hasPlayer {
                    if tie.winner==tie.ids[1] {upset[f]+=1}
                }
            }
        }
        let rates=upset.map{Double($0)/Double(samples*15)}
        print("Qualifiers beating seeds: compact \(rates[0]), full \(rates[1]); distinct champions \(champions.map{$0.count}), form persistence \(covariance/variance)")
        check(missing.count==16 && opponents.count==16,"all qualifier replacements and possible first opponents")
        check(rates[0]>0.20 && rates[0]<0.52 && rates[1]>0.02 && rates[1]<rates[0],"upsets and long-match advantage")
        check(champions.allSatisfy{$0.count>=6},"championship variety")
        check((0.5...0.75).contains(covariance/variance),"form carries over between rounds")
    }

    private static func live(_ folder:URL) {
        var log=Journal(directory:folder)
        log.state.career.qualified=3;log.state.career.full=true
        let before=log.state.drawWorld(seed:2026)
        check(log.state.journey==nil && before.playerTie(0)?.started==false,"draw before first stroke")
        check(log.state.drawWorld(seed:17)==before && log.state.career.entries==1,"no accidental redraw")
        log=reload(log)
        check(log.state.draw==before && log.state.journey==nil,"unstarted draw survives quit")
        var m=log.state.stage(.world)
        let me=before.playerIndex(0)!
        let original=m.rival
        check(m.bestOf==19 && m.rival.proID==before.rounds[0][me].ids[0],"first seed plays the human")
        for shot in 1...32 {
            m.shotSerial=shot
            log.state.recordMatch(m)
            check(m.rival==original,"no per-shot form roll")
        }
        let midway=log.state.draw!
        let results=midway.rounds[0].filter{$0.frames != [0,0]}
        check(!results.isEmpty && results.count<15,"asynchronous scores during the opening frame")
        log=reload(log)
        m=log.state.journey!
        check(log.state.draw==midway && m.rival==original && log.state.stage(.world) === m,"resume scores and form")
        interruptedBlack(m)
        log=reload(log)
        m=log.state.journey!
        check(m.pending==nil && m.frames==[1,0] && m.frame.winner==0,"recovered real stroke")
        let saved=log.state.draw!
        check(saved.playerTie(0)?.frames==[0,1],"draw-order score for human on right")
        log=reload(log)
        m=log.state.journey!
        check(log.state.draw==saved && m.rival==original,"no double progress after recovery")
        m.resetTable()
        let second=m.rival.skill
        check(second != original.skill && abs(second-original.skill)<0.04,"small frame variation")
        m.resetTable()
        check(m.rival.skill==second,"rerack cannot reroll form")
        log=reload(log)
        m=log.state.journey!
        check(m.rival.skill==second,"next frame stable after restart")
        finish(log.state,m,0)
        let completed=log.state.draw!
        check(completed.rounds[0].allSatisfy{$0.done},"all tables finish at round end")
        check(completed.rounds[1].allSatisfy{!$0.started && !$0.ids.contains(-1)},"next round receives all winners")
        let direct=season(true)
        direct.drawWorld(seed:2026)
        let quick=direct.stage(.world)
        finish(direct,quick,0)
        check(direct.draw==completed,"table outcomes independent of human shot count")
    }

    private static func retries(_ folder:URL,full:Bool) {
        var log=Journal(directory:folder)
        log.state.career.qualified=3;log.state.career.full=full
        let first=log.state.drawWorld(seed:0x1842)
        var previousSkill=0.0
        for r in 0..<5 {
            var m=log.state.stage(.world)
            let original=m.rival, key=m.seed
            check(original.skill>previousSkill,"increasing round challenge")
            previousSkill=original.skill
            check(m.bestOf==(full ? Tour.complete:Tour.compact)[r],"correct format")
            let previous=Array(log.state.draw!.rounds.prefix(r))
            let slot=log.state.draw!.playerIndex(r)!
            finish(log.state,m,1)
            let completed=log.state.draw!
            check(completed.champion != nil && completed.eliminated && log.state.career.round==r,"checkpoint loss")
            check(completed.rounds[r][slot].winner==original.proID,"winner id, independent of side")
            log=reload(log)
            check(log.state.draw==completed,"post-elimination bracket survives quit")
            m=log.state.stage(.world)
            check(m.rival==original && m.seed==key && m.frames==[0,0],"same opponent, frame form and opening seed")
            let reopened=log.state.draw!
            check(reopened.champion==nil && !reopened.eliminated && log.state.career.entries==1,"retry in the same edition")
            check(Array(reopened.rounds.prefix(r))==previous,"all earlier rounds preserved")
            for i in reopened.rounds[r].indices where i != slot {
                check(reopened.rounds[r][i]==completed.rounds[r][i],"other tables retained")
            }
            log=reload(log)
            m=log.state.journey!
            finish(log.state,m,1)
            check(log.state.draw==completed,"repeated loss does not reroll the champion")
            m=log.state.stage(.world)
            finish(log.state,m,0)
            check(log.state.career.round==r+1 && log.state.validate(),"progress after retry")
            log=reload(log)
        }
        let s=log.state
        check(s.draw?.champion==0 && s.career.titles==1 && s.career.fullTitles==(full ? 1:0),"title")
        check(s.drawWorld().champion==0 && s.career.entries==1,"view title without starting a new edition")
        let next=s.redrawWorld(seed:0x1843)
        check(next.rounds[0] != first.rounds[0] && next.champion==nil && s.journey==nil,"fresh edition")
        check(s.career.entries==2 && s.career.titles==1 && s.career.qualified==3 && s.validate(),"retain trophies and eligibility")
        let old=s.stage(.world)
        s.redrawWorld(seed:5566)
        finish(s,old,0)
        check(s.career.round==0 && s.journey==nil && s.validate(),"discarded match cannot alter the new bracket")
    }

    private static func exhibition(_ folder:URL) {
        var log=Journal(directory:folder)
        var s=log.state
        s.career.qualified=3
        let practice=s.stage(.practice,drill:.solo)
        let rank=s.stage(.ranking)
        s.drawWorld(seed:31)
        let world=s.stage(.world)
        let initial=s.draw
        let first=s.challenge(5)
        check(first.mode == .exhibition && first.bestOf==1 && first.rival.proID==5,"selected pro")
        check(first.rival.style == .bank && first.rival.skill==Pro.byID(5)?.skill,"profile")
        check(s.challenge(9) === first && s[.exhibition] === first && s.resumable === first,"never abandon a live exhibition implicitly")
        check(s.practice === practice && s.ranking === rank && s.journey === world,"independent suspended tables")
        log=reload(log)
        s=log.state
        let resumed=s.challenge(2)
        check(resumed.seed==first.seed && resumed.rival==first.rival,"restart preserves the opponent")
        interruptedBlack(resumed)
        log=reload(log)
        s=log.state
        check(s.exhibition?.done==true && s.exhibition?.recorded==true,"pending invitational stroke recovered")
        check(s.career.recent.first?.mode == .exhibition && s.career.recent.first?.delta==0,"separate report")
        check(s.career.played==0 && s.career.rating==900 && s.career.titles==0 && s.career.round==0 &&
              s.career.entries==1 && s.draw==initial && s.resumable === s.journey,"no impact on ranking or championship")
        check(s.challenge(7).rival.proID==7,"new opponent after completion")
        s.exhibition=nil
        check(s.challenge(11).rival.proID==11,"explicit change of unfinished match")
        check(s.practice?.seed==practice.seed && s.ranking?.seed==rank.seed && s.journey?.seed==world.seed,"other journals intact")
        _=reload(log)
    }

    private static func legacy(_ folder:URL) {
        var log=Journal(directory:folder)
        let old=log.state
        old.career.qualified=3;old.career.entries=4;old.career.titles=2
        old.career.joined=true;old.career.round=2;old.career.full=true
        let m=Match(.world,Tour.world[2],2,25,seed:555)
        m.frames=[4,3];m.frame.scores=[17,29]
        old.journey=m;old.last = .world
        log=reload(log)
        let s=log.state
        check(s.legacyWorld && s.draw==nil,"original schema with no new keys")
        let keep=s.stage(.world)
        check(keep.seed==555 && keep.rival==Tour.world[2] && keep.frames==[4,3] && keep.frame.scores==[17,29],"legacy scores preserved")
        finish(s,keep,0)
        let next=s.stage(.world)
        check(next.stage==3 && next.rival==Tour.world[3] && next.bestOf==33,"old path remains playable")
        s.redrawWorld(seed:201)
        check(!s.legacyWorld && s.journey==nil && s.career.entries==5 && s.career.titles==2 &&
              s.career.worldReady && s.career.qualified==3 && s.draw?.full==true,"explicit legacy transition")
        _=reload(log)
    }

    private static func validation(_ folder:URL) throws {
        let log=Journal(directory:folder)
        let s=log.state
        s.career.qualified=3
        s.drawWorld(seed:UInt64.max)
        let m=s.stage(.world)
        let good=try JSONEncoder().encode(s)
        func invalid(_ note:String,_ mutate:(Season)->Void) throws {
            let bad=try JSONDecoder().decode(Season.self,from:good)
            mutate(bad)
            check(!bad.validate(),note)
        }
        try invalid("missing round"){$0.draw?.rounds.removeLast()}
        try invalid("missing slot"){$0.draw?.rounds[2].removeLast()}
        try invalid("empty scores"){$0.draw?.rounds[0][0].frames=[]}
        try invalid("illegal score"){$0.draw?.rounds[0][0].frames=[1,1]}
        let duplicate=s.draw!.rounds[0][1].ids[1]
        try invalid("duplicate entrant"){$0.draw?.rounds[0][0].ids[1]=duplicate}
        try invalid("invalid entrant"){$0.draw?.rounds[0][0].ids=[1,Int.max]}
        try invalid("premature winner"){$0.draw?.rounds[1][0].ids=[1,-1]}
        try invalid("round skipped"){$0.career.round=4}
        try invalid("malformed participant record"){$0.journey?.rival.proID=Int.max}
        try invalid("bad frame baseline"){$0.journey?.roundSkill=2}
        try invalid("clock out of range"){$0.journey?.frameStartSerial=Int.max}
        try invalid("missing draw"){$0.draw=nil}
        try invalid("missing exhibition opponent"){$0.exhibition=Match(.exhibition,Tour.ladder[0],0)}
        log.save()
        m.shotSerial=14;s.recordMatch(m)
        log.save()
        check(log.error==nil,"two snapshots ready")
        var raw=try JSONSerialization.jsonObject(with:good) as! [String:Any]
        var draw=raw["draw"] as! [String:Any]
        draw["forms"]=[[999.0]]
        raw["draw"]=draw
        try JSONSerialization.data(withJSONObject:raw).write(to:folder.appendingPathComponent("season.json"))
        let recovered=Journal(directory:folder)
        check(recovered.error != nil && recovered.state.journey?.shotSerial==0 && recovered.state.draw?.seed==UInt64.max,
              "discard malformed form table and use known good backup")
    }

    static func main() throws {
        let root=URL(fileURLWithPath:"/private/tmp",isDirectory:true)
            .appendingPathComponent("baize-tour-tests-"+UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:false)
        defer {try? FileManager.default.removeItem(at:root)}
        distribution()
        live(root.appendingPathComponent("live"))
        retries(root.appendingPathComponent("compact"),full:false)
        retries(root.appendingPathComponent("full"),full:true)
        exhibition(root.appendingPathComponent("exhibition"))
        legacy(root.appendingPathComponent("legacy"))
        try validation(root.appendingPathComponent("invalid"))
        print("World draw: \(checks) checks, 480 simulated championships and 2 interrupted physical shots passed.")
    }
}
