import Foundation

/// swiftc -O -whole-module-optimization Sources/Core/*.swift Sources/Game/*.swift Tests/CircuitTests.swift -o /tmp/circuit-tests
@main
struct CircuitTests {
    private static var checks=0
    private static func check(_ condition: @autoclosure () -> Bool, _ label: String,
                              line: UInt = #line) {
        checks+=1
        if !condition() { fatalError("CircuitTests line \(line): \(label)") }
    }

    private static func reload(_ value: CareerCircuit) throws -> CareerCircuit {
        let data=try JSONEncoder().encode(value)
        let copy=try JSONDecoder().decode(CareerCircuit.self,from:data)
        check(copy==value && copy.validate(),"JSON round trip")
        return copy
    }

    @discardableResult private static func play(_ c: inout CareerCircuit, win: Bool,
                                                high: Int = 68) -> CircuitMatch {
        let m=c.playerMatch!
        let target=m.bestOf/2+1
        let frames=win ? [target,0] : [0,target]
        let score=win ? [high,0] : [0,high]
        check(c.record(matchKey:m.matchKey,frames:frames,high:score,
                       centuries:score.map{ $0>=100 ? 1:0 },
                       maximums:score.map{ $0==147 || $0==167 ? 1:0 },
                       golds:score.map{ $0==167 ? 1:0 }),"report \(c.event.id)")
        return m
    }

    private static func live() throws {
        var c=CareerCircuit(seed:UInt64.max)
        let compact=c.playerMatch!, draw=c.rounds[0].map(\.ids)
        check(c.validate() && c.player.played==0 && c.wallet==0,"fresh tour")
        check(compact.bestOf==1 && c.stage==0 && !c.advance(),"cannot advance a live draw")
        check(c.setFull(true) && c.rounds[0].map(\.ids)==draw,"format leaves opponents unchanged")
        let m=c.playerMatch!
        check(m.bestOf==9 && m.matchKey != compact.matchKey,"new format, new key")
        check(!c.record(matchKey:compact.matchKey,frames:[1,0],high:[73,11],centuries:[0,0]),"stale key")
        var direct=c
        check(c.record(matchKey:m.matchKey,frames:[1,0],high:[147,0],centuries:[1,0],maximums:[1,0]),
              "first completed frame")
        check(!c.finished && c.stage==0 && c.playerMatch==m,"same live table")
        check(c.player.maximums==1 && c.player.high==147 && c.player.played==0,"live break board")
        check(c.rounds[0].contains(where:{ !$0.hasPlayer && $0.started }),"other tables in play")
        check(c.rounds[1].allSatisfy({ !$0.started }),"future round does not play early")
        c=try reload(c)
        let now=c
        check(!c.setFull(false),"active format locked")
        check(!c.record(matchKey:m.matchKey,frames:[1,0],high:[147,0],centuries:[1,0],maximums:[1,0]),
              "same frame cannot post twice")
        check(!c.record(matchKey:m.matchKey,frames:[2,0],high:[69,0],centuries:[0,0]),"old break cannot disappear")
        check(!c.record(matchKey:m.matchKey,frames:[2,0],high:[167,0],centuries:[2,0],
                        maximums:[2,0],golds:[1,0]),"outside the gold event")
        check(!c.record(matchKey:m.matchKey,frames:[Int.max,0],high:[0,0],centuries:[0,0]),"score overflow")
        check(!c.record(matchKey:m.matchKey,frames:[2,0],high:[],centuries:[0,0]),"malformed arrays")
        check(!c.record(matchKey:m.matchKey,frames:[5,5],high:[0,0],centuries:[0,0]),"two winners")
        check(c==now,"all failed writes were side-effect free")
        check(c.record(matchKey:m.matchKey,frames:[1,1],high:[147,122],centuries:[1,1],maximums:[1,0]),
              "opponent hundred")
        check(c.record(matchKey:m.matchKey,frames:[5,1],high:[147,122],centuries:[2,1],maximums:[1,0]),
              "cumulative score")
        check(direct.record(matchKey:m.matchKey,frames:[5,1],high:[147,122],
                            centuries:[2,1],maximums:[1,0]),"single final report")
        check(c==direct && c.stage==1 && c.rounds[0].allSatisfy(\.done),"independent RNG streams")
        check(c.player.centuries==2 && c.player.wins==1 && c.wallet==0,"win posts, cash pending")
        let opponent=c.rankings().first{ $0.id==m.opponent.id }!
        check(opponent.high==122 && opponent.centuries==1 && opponent.played==1,"opponent side recorded")
        check(c.playerTie(matchKey:m.matchKey)?.winner==0,"previous round available for journal validation")
        check(!c.record(matchKey:m.matchKey,frames:[5,1],high:[147,122],
                        centuries:[2,1],maximums:[1,0]),"old key on a new round")
        c=try reload(c)
        let next=c.playerMatch!
        check(c.record(matchKey:next.matchKey,frames:[1,0],high:[80,0],centuries:[0,0]),"partial second round")
        check(c.skip() && c.finished && c.settlement!.skipped,"retirement settles the field")
        check(c.playerTie(matchKey:next.matchKey)?.playedFrames==1,"no invented frames")
        check(c.wallet==c.event.prizes[1] && c.player.played==2,"retains earned round")
        check(!c.skip() && c.results.count==1,"no double retirement")
        c=try reload(c)
        check(c.advance() && c.playerTie(matchKey:next.matchKey)==nil,"prior event detached")
        check(c.skip() && c.settlement!.prize==0 && c.player.played==2,"opening withdrawal has no prize or match")
        check(c.advance(),"next open")
        play(&c,win:false,high:147)
        check(c.finished && c.champion != 0 && !c.settlement!.skipped,"loss resolves every draw slot")
        check(c.settlement!.prize==c.event.prizes[0] && c.player.played==3,"real first-round loss")
        check(c.rounds.joined().allSatisfy(\.done),"other players finish after elimination")
        _=try reload(c)
    }

    private static func seasons() throws {
        var c=CareerCircuit(seed:0xE74C,year:2026)
        var total=0, money=0, breaks=0
        let schedule=CareerCircuit.calendar
        var keys=Set<UInt64>()
        for (index,event) in schedule.enumerated() {
            check(c.event==event && c.qualified && !c.finished,"eligible for \(event.id)")
            let length=event.bestOf(full:false).count
            check(event.field == 1<<length && c.rounds[0].count*2==event.field,"field size")
            if event.rule == .shootOut {
                check(event.bestOf(full:true).allSatisfy({ $0==1 }),"shoot out always one frame")
            }
            for stage in 0..<length {
                let gold = event.rule == .golden && stage==0
                let maximum = event.id=="world" && stage==0
                let high=gold ? 167 : (maximum ? 147:105)
                let m=play(&c,win:true,high:high)
                check(keys.insert(m.matchKey).inserted && m.stage==stage,"unique table key")
                check(m.bestOf==event.bestOf(full:false)[stage],"correct race length")
                breaks+=1
                if gold {
                    check(c.player.golds==1 && c.player.maximums==1 && c.player.centuries==breaks,
                          "one century, one maximum, one gold")
                    check(c.wallet==total && c.player.bonus==0,"gold bonus awaiting settlement")
                    c=try reload(c)
                }
                check(c.validate(),"valid through \(event.id), stage \(stage)")
            }
            let result=c.settlement!
            let bonus=event.rule == .golden ? CircuitEvent.goldBonus:0
            total+=event.prizes.last!+bonus
            if event.ranking { money+=event.prizes.last! }
            check(c.finished && c.champion==0 && result.place=="冠军","title")
            check(result.bonus==bonus && result.prize==event.prizes.last!+bonus,"bonus counted once")
            check(c.wallet==total && c.player.prize==total && c.player.money==money,"independent lists")
            check(c.player.centuries==breaks && c.player.titles==index+1,"season progress")
            check(c.results.count==index+1 && !c.skip(),"closed event")
            if index+1<schedule.count { check(c.advance(),"next event") }
        }
        check(c.achievements().allSatisfy(\.unlocked),"all eight season awards")
        for metric in CircuitMetric.allCases {
            check(c.rankings(by:metric).first?.id==0,"dominant season leads \(metric)")
        }
        let final=c.rankings()
        check(!c.withdraw(-10) && !c.withdraw(0) && !c.withdraw(total+1),"no overdraft or refund")
        check(c.withdraw(total) && c.wallet==0 && c.rankings()==final,"purchases preserve standings")
        c=try reload(c)
        for year in 2027...2028 {
            var invited=false
            for i in schedule.indices {
                check(c.advance() && c.year==year && c.eventIndex==i,"calendar rollover")
                check(c.years.first==year && c.years.last==2026,"year selector")
                if i==0 {
                    check(c.player.money==0 && c.player.titles==0 && c.player.centuries==0,"break and title reset")
                    check(c.player.world==money,"rolling list before event")
                }
                if c.event.admission == .series {
                    check(c.finished && !c.qualified && c.settlement!.place=="未入围","outside single-season cut")
                } else if c.event.admission == .masters {
                    check(c.qualified==invited && invited,"unexpired previous world title keeps Masters place")
                } else { check(c.qualified,"open or wild-card event") }
                if !c.finished { check(c.skip(),"skip following season") }
                if c.event.id=="uk" { invited=c.rankings(by:.world).prefix(16).contains(where:{ $0.id==0 }) }
                if year==2028 && c.event.ranking { money-=c.event.prizes.last! }
                check(c.player.world==money && c.player.money==0 && c.wallet==0,"drop only the expiring result")
                check(c.rankings(year:2026)==final,"historic season frozen")
                check(c.validate(),"valid across years")
            }
        }
        check(c.results.count==36 && c.player.world==0 && c.achievements().allSatisfy({ !$0.unlocked }),
              "three complete seasons")
        check(c.achievements(year:2026).allSatisfy(\.unlocked),"trophies persist")
        _=try reload(c)
    }

    /// Same seed, same ranking results. In one branch the player wins £1.25m
    /// and makes a 167. In the other they never play the event. All 33 ranks
    /// and the next eight draws must still agree, including the Masters cut.
    private static func exhibitionMoney() throws {
        var win=CareerCircuit(seed:2026)
        while win.event.rule != .golden {
            play(&win,win:false)
            check(win.advance(),"approach the gold event")
        }
        check(win.event.title=="167 金球娱乐赛" && !win.event.ranking,"entertainment event")
        let before=win
        var absent=win
        check(absent.skip() && absent.settlement!.prize==0,"no-show branch")
        let leader=before.rankings()
        check(leader.filter({ $0.money==before.player.money }).count>1,"genuine tie at entry")
        while win.playerMatch != nil { play(&win,win:true,high:win.stage==0 ? 167:68) }
        win=try reload(win)
        let cash=win.event.prizes.last!+CircuitEvent.goldBonus
        check(win.champion==0 && win.player.titles==1 && win.player.golds==1,"gold title and conversion")
        check(win.player.bonus==CircuitEvent.goldBonus && win.wallet==absent.wallet+cash,
              "placement and special award reach wallet")
        check(win.player.prize==absent.player.prize+cash && win.rankings(by:.prize).first?.id==0,
              "income list includes entertainment earnings")
        check(win.achievements()[3].unlocked && win.achievements()[4].unlocked && !win.achievements()[5].unlocked,
              "entertainment trophy is not a ranking title")
        for metric in [CircuitMetric.money,.world] {
            let prior=before.rankings(by:metric)
            for branch in [absent,win] {
                let after=branch.rankings(by:metric)
                check(after.map(\.id)==prior.map(\.id),"gold ignored in countback")
                check(after.map(\.money)==prior.map(\.money) && after.map(\.world)==prior.map(\.world),
                      "no gold earnings in either ranking list")
            }
        }
        while win.event.id != "world" {
            check(win.advance() && absent.advance(),"advance parallel careers")
            check(win.qualified==absent.qualified && win.rounds==absent.rounds,
                  "same qualification, seeds, form and opponents in \(win.event.id)")
            if !win.finished { check(win.skip() && absent.skip(),"same ranking results") }
            check(win.validate() && absent.validate(),"both branches remain playable")
        }
    }

    private static func tournaments() {
        var opponents=Set<Int>(), champions=Set<Int>(), titlesByID=[Int:Int]()
        var samples=0, centuries=0, maximums=0, seeds=0, fullWinners=0
        for seed in 0..<128 {
            var c=CareerCircuit(seed:UInt64(seed),full:seed%2==0)
            opponents.insert(c.playerMatch!.opponent.id)
            var masters=Set<Int>()
            for event in CareerCircuit.calendar {
                let ids=c.rounds[0].flatMap(\.ids)
                check(Set(ids).count==event.field,"distinct field")
                if event.admission == .masters { check(Set(ids)==masters,"frozen Masters cut") }
                if event.rule == .golden || event.rule == .shootOut { check(c.qualified,"special event access") }
                if event.admission == .series {
                    let order=c.rankings().map(\.id)
                    // Absent players' events settle immediately; admission is
                    // checked from the preceding ledger instead of new scores.
                    let prior=c.results.dropLast(c.finished ? 1:0)
                    let race=CareerCircuit.admissionOrder(event,history:prior,year:c.year)
                    check(Set(ids)==Set(race.prefix(event.field)),"season cut")
                    if !c.finished { check(race==order,"admission matches leaderboard") }
                    check(ids[0]==race[0] && ids[1]==race[event.field-1],"top vs final qualifier")
                }
                if !c.finished { check(c.skip(),"simulated day") }
                if event.id=="uk" { masters=Set(c.rankings(by:.world).prefix(16).map(\.id)) }
                let winner=c.champion!
                titlesByID[winner,default:0]+=1
                if event.id=="world" {
                    champions.insert(winner)
                    if c.full {
                        fullWinners+=1
                        // The in-game seed list changes every week. The static
                        // Pro.seed belongs to the separate historical draw.
                        if c.rounds[0].contains(where:{ $0.ids[0]==winner }) { seeds+=1 }
                    }
                }
                if event.rule == .standard {
                    for tie in c.rounds.joined() where !tie.walkover {
                        samples+=tie.playedFrames*2
                        centuries+=tie.centuries[0]+tie.centuries[1]
                        maximums+=tie.maximums[0]+tie.maximums[1]
                    }
                }
                if event.id != "world" { check(c.advance(),"advance simulated day") }
            }
            let all=c.rankings()
            check(all.reduce(0) { $0+$1.titles }==CareerCircuit.calendar.count,"one title per draw")
            check(all.reduce(0) { $0+$1.wins }*2==all.reduce(0) { $0+$1.played },"both players counted")
            check(c.validate(),"full simulated season")
        }
        let rate=Double(centuries)/Double(samples)
        let conversion=Double(maximums)/Double(centuries)
        check(opponents.count>=27 && champions.count>=16 && titlesByID.count>=28,"varied opponents and winners")
        check((0.075...0.115).contains(rate) && (0.001...0.018).contains(conversion),"credible break frequency")
        check(seeds>fullWinners/2 && seeds<fullWinners,"strength advantage and upsets")
        print("128 seasons · \(opponents.count) opening opponents · \(champions.count) world champions")
        print("\(samples) player-frames · \(centuries) centuries · \(maximums) 147s · \(seeds)/\(fullWinners) seeded full-world winners")
    }

    private static func corruption() throws {
        typealias JSON=[String:Any]
        var c=CareerCircuit(seed:31)
        play(&c,win:true)
        let active=try JSONSerialization.jsonObject(with:JSONEncoder().encode(c)) as! JSON
        func rejected(_ raw: JSON, _ label: String) throws {
            let data=try JSONSerialization.data(withJSONObject:raw)
            let bad=try JSONDecoder().decode(CareerCircuit.self,from:data)
            check(!bad.validate(),label)
        }
        for field in ["eventIndex","year","firstYear","spent"] {
            var raw=active
            raw[field]=Int.max
            try rejected(raw,field)
        }
        for (field,value) in ["ids":[Int.max,3],"frames":[],"high":[200,0],
                              "centuries":[1,1],"maximums":[1,0],"golds":[0,1]] {
            var raw=active, rows=active["live"] as! [[JSON]]
            rows[0][0][field]=value
            raw["live"]=rows
            try rejected(raw,field)
        }
        var raw=active, rows=active["live"] as! [[JSON]]
        rows[1][0]["ids"]=[-1,-1]
        raw["live"]=rows
        try rejected(raw,"broken progression")
        rows.removeLast()
        raw["live"]=rows
        try rejected(raw,"truncated bracket")
        check(c.skip(),"close before tampering")
        raw=try JSONSerialization.jsonObject(with:JSONEncoder().encode(c)) as! JSON
        var results=raw["results"] as! [JSON]
        rows=results[0]["rounds"] as! [[JSON]]
        rows[0][0]["ids"]=[0,0]
        results[0]["rounds"]=rows
        raw["results"]=results
        try rejected(raw,"invalid historic champion path")
    }

    static func main() throws {
        try live()
        try seasons()
        try exhibitionMoney()
        tournaments()
        try corruption()
        print("Career circuit: \(checks) checks passed.")
    }
}
