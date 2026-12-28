import Foundation

/// Regression checks for the boundary between the saved table (which
/// includes the current frame) and the draw (completed frames only).
@main struct TourIntegrityTests {
    private static var checks=0

    private static func check(_ ok:Bool,_ note:String,_ line:Int = #line) {
        guard ok else {fatalError("TourIntegrityTests \(line) · \(note)")}
        checks+=1
    }

    private static func copy(_ s:Season) throws -> Season {
        try JSONDecoder().decode(Season.self,from:JSONEncoder().encode(s))
    }

    private static func reject(_ s:Season,_ note:String,_ change:(Match)->Void) throws {
        let bad=try copy(s)
        change(bad.campaign!)
        check(!bad.validate(),note)
    }

    private static func winFrame(_ m:Match,in s:Season) {
        if m.frame.winner != nil {m.resetTable()}
        m.frame.concede(1)
        m.finishFrame()
        s.recordMatch(m)
    }

    private static func restoreBackup(_ folder:URL) throws {
        let j=Journal(directory:folder)
        let s=j.state
        check(s.validate(),"legacy save without a tour")
        s.circuit=CareerCircuit(seed:50,full:true)
        check(s.validate(),"new draw without a table")
        let m=s.enterEvent()!
        winFrame(m,in:s)
        j.save()
        m.resetTable()
        j.save()
        check(j.error==nil && m.frames==[1,0],"two valid snapshots")
        let damaged=try copy(s)
        damaged.campaign=nil
        check(!damaged.validate(),"missing table at 1–0")
        let url=folder.appendingPathComponent("season.json")
        try JSONEncoder().encode(damaged).write(to:url,options:.atomic)
        let replacement=Journal(directory:folder)
        let recovered=replacement.state
        check(replacement.error != nil && recovered.validate(),"reject primary and restore backup")
        let table=recovered.enterEvent()!
        check(table.seed==m.seed && table.frames==[1,0],"backup preserves the match and its score")
        winFrame(table,in:recovered)
        replacement.save()
        let next=Journal(directory:folder)
        check(next.error==nil && next.state.campaign?.frames==[2,0],"no replay of the first point")
    }

    private static func reports() throws {
        var seats=Set<Int>()
        for seed in 0..<32 where seats.count<2 {
            let s=Season()
            s.circuit=CareerCircuit(seed:UInt64(seed),full:true)
            let m=s.enterEvent()!
            let seat=s.circuit!.playerTie(matchKey:m.seed)!.ids.firstIndex(of:0)!
            if !seats.insert(seat).inserted {continue}
            m.frame.high=[112,9]
            m.frame.scores=m.frame.high
            m.high=m.frame.high
            m.stats[0].centuries=1
            check(s.validate(),"unposted break in either draw slot")
            try reject(s,"missing live century") { $0.stats[0].centuries=0 }
            try reject(s,"two centuries in one frame") { $0.stats[0].centuries=2 }
            try reject(s,"mismatched peak") { $0.high[0]=113 }
            try reject(s,"spurious maximum") { $0.stats[0].maximums=1 }
            try reject(s,"spurious golden bonus") { $0.stats[0].golds=1 }
            winFrame(m,in:s)
            check(s.validate() && s.circuit?.player.centuries==1,"frame-end report counted once")
            try reject(s,"frame-end peak larger than the draw") { $0.frame.high[0]=113;$0.high[0]=113 }
            try reject(s,"winner posted twice") { $0.frameCounted=false }
            try reject(s,"inflated posted century count") { $0.stats[0].centuries=2 }
            try reject(s,"completed frame with pending shot") { $0.pending=Stroke(shot:Shot()) }
            m.resetTable()
            check(s.validate(),"new frame preserves the posted report")
            try reject(s,"lost earlier peak") { $0.high[0]=0 }
            try reject(s,"lost earlier century") { $0.stats[0].centuries=0 }
            try reject(s,"orphan opponent century") { $0.stats[1].centuries=1 }
            m.frame.high=[5,103]
            m.high[1]=103
            m.frame.scores=m.frame.high
            m.stats[1].centuries=1
            check(s.validate(),"opponent break over a previous player century")
            m.frame.concede(0)
            m.finishFrame()
            s.recordMatch(m)
            check(s.validate() && m.frames==[1,1],"opponent break posts to the right draw seat")
            while !m.done {winFrame(m,in:s)}
            check(s.validate() && s.circuit?.stage==1,"completed table while next round awaits play")
            let next=s.enterEvent()!
            winFrame(next,in:s)
            check(s.validate(),"new round in progress")
            s.campaign=m
            check(!s.validate(),"previous table cannot replace next round at 1–0")
        }
        check(seats==Set([0,1]),"both bracket orientations")
    }

    private static func pot(_ s:Season,_ m:Match,_ shot:Shot) {
        var sim=Physics(balls:m.frame.balls,shot:shot)
        sim.finish()
        s.settle(m,result:sim,stroke:Stroke(shot:shot))
    }

    private static func golden() throws {
        let s=Season()
        s.circuit=CareerCircuit(seed:12,full:true)
        while s.circuit!.event.rule != .golden {s.moveTour(skip:true);s.moveTour()}
        let m=s.enterEvent()!
        for count in 1...2 {
            m.resetTable()
            m.frame=Drill.golden.layout()
            m.high[0]=max(m.high[0],140)
            m.stats[0].centuries=count
            m.shotSerial+=35
            check(s.validate(),"live 140 points")
            pot(s,m,Coach.plan(in:m.frame,drill:.golden)!)
            check(m.frame.target==8 && s.validate(),"147 credited while the gold is pending")
            try reject(s,"missing natural 147") { $0.stats[0].maximums=count-1 }
            try reject(s,"gold recorded before stroke") { $0.stats[0].golds=count }
            pot(s,m,Coach.plan(in:m.frame,drill:.golden)!)
            check(s.validate() && s.circuit?.player.golds==count,"physical gold posted")
            try reject(s,"extra golden award") { $0.stats[0].golds=count+1 }
            try reject(s,"lost golden award") { $0.stats[0].golds=count-1 }
        }
    }

    private static func maximumDecider() throws {
        let s=Season()
        s.circuit=CareerCircuit(seed:117)
        let m=s.enterEvent()!
        let layout=Drill.golden.layout()
        m.frame=Frame(balls:Array(layout.balls.prefix(22)))
        m.frame.inHand=false
        m.frame.target=7
        m.frame.run=140
        m.frame.scores=[140,147]
        m.frame.high=[140,0]
        m.high=m.frame.high
        m.stats[0].centuries=1
        pot(s,m,Coach.plan(in:layout,drill:.golden)!)
        check(s.validate() && m.frame.tieBreak && m.stats[0].maximums==1,"147 survives a tied final black")
        try reject(s,"second 147 on one table") { $0.stats[0].maximums=2 }
    }

    static func main() throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("baize-integrity-"+UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:folder)}
        try restoreBackup(folder)
        try reports()
        try golden()
        try maximumDecider()
        print("Tour integrity: \(checks) checks passed.")
    }
}
