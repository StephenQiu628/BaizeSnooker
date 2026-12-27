import Foundation

@main struct AudienceTests {
    static var n=0
    static func check(_ valid:Bool, _ name:String) {
        n+=1
        if !valid {FileHandle.standardError.write(Data(("Failed: "+name+"\n").utf8));exit(1)}
    }
    struct Visit {
        var frame:Frame
        var response:Appreciation?
        var ruling:Ruling
        var report:StrokeReport
        var atDrop:Bool
        var early:Double
    }
    static func play(_ f:Frame, _ s:Stroke) -> Visit {
        var crowd=Audience()
        var sim=Physics(balls:f.balls,shot:s.shot)
        var response:Appreciation?
        var when=0.0
        while !sim.settled {
            sim.tick()
            for e in sim.events {
                crowd.observe(e)
                if e.kind == .pocket {
                    let backup=sim.report
                    if let a=crowd.dropped(sim,from:f,stroke:s) {
                        check(response==nil,"two audience reactions to one shot")
                        response=a
                        when=sim.report.time
                    }
                    check(backup==sim.report,"audition changed live state")
                }
            }
        }
        var next=f
        let r=next.apply(sim.report,balls:sim.balls,nominated:s.nominated,freeBall:s.freeBall,direction:s.shot.direction)
        let h=History(frame:f,stroke:s,ruling:r,report:sim.report)
        let end=crowd.stopped(h,after:next)
        check(end==nil || response==nil,"repeated a pot on settling")
        check(r.penalty==0 || (response==nil && end==nil),"cheered a foul")
        return Visit(frame:next,response:response ?? end,ruling:r,report:sim.report,
                     atDrop:response != nil,early:response==nil ? 0:sim.report.time-when)
    }
    static func fixtures() {
        func pot(_ drill:Drill, _ run:Int=0) -> Visit {
            var f=drill.layout()
            f.run=run
            guard let shot=Coach.plan(in:f,drill:drill) else {fatalError("No practice shot")}
            return play(f,Stroke(shot:shot))
        }
        let easy=pot(.straight)
        check(easy.ruling.points==1 && easy.response==nil,"ordinary red")
        let mid=pot(.middle)
        check(mid.ruling.points==1 && mid.response==nil,"routine middle")
        let far=pot(.long), bank=pot(.bank)
        check(far.response == .longPot && far.atDrop,"long pot should get an immediate hand")
        check(bank.response == .bank && bank.atDrop,"bank")
        check(pot(.straight,49).response == .fifty,"fifty")
        check(pot(.straight,99).response == .century,"century")
        check(pot(.straight,100).response == nil,"no repeat century")
        var blue=Drill.colours.layout()
        blue.target=5
        for i in 16...18 {blue.balls[i].on=false}
        func aimed(_ f:Frame,_ hole:Int) -> Visit {
            guard let line=Opponent.pots(balls:f.balls,target:f.target).first(where:{$0.pocket==hole}) else {print("missing opening",f.target,hole,f.balls[0].p);exit(1)}
            return play(f,Stroke(shot:line.shot))
        }
        blue.balls[0].p=V(-0.54,-0.08)
        let spot=aimed(blue,3)
        check(spot.ruling.points==5 && spot.response==nil,"blue on the spot")
        blue.balls[0].p=V(-0.45,-0.75)
        check(aimed(blue,3).response == .thinCut,"thin blue")
        var hanger=Drill.straight.layout()
        hanger.balls[1].p=Table.pockets[5]-V(1,1).unit*0.135
        hanger.balls[0].p=hanger.balls[1].p-V(0.49,0.87).unit*2.24
        let open=aimed(hanger,5)
        check(open.ruling.points==1 && open.response==nil,"distant hanger")
        var black=Drill.straight.layout()
        black.target=7
        black.balls[21]=Ball(21,black.balls[1].p);black.balls[1].on=false
        black.scores=[26,32]
        check(aimed(black,5).response == .decidingBlack,"deciding black")
        black.scores=[73,12]
        check(aimed(black,5).response == nil,"routine black in a decided frame")
        black.run=20
        check(aimed(black,5).response == .clearance,"clearing all six")
        var foul=Drill.long.layout()
        foul.run=99
        let d=(foul.balls[1].p-foul.balls[0].p).unit
        let scratch=play(foul,Stroke(shot:Shot(yaw:d.yaw,power:0.67,spin:V(0,0.90))))
        check(scratch.report.potted.first==1 && scratch.report.potted.contains(0) && scratch.response==nil,"late scratch")
        print("Fixtures passed. Bank reacted",bank.early,"s before settling. Scratch",scratch.report.potted)
    }
    static func main() {
        fixtures()
        let frames=CommandLine.arguments.dropFirst().first.flatMap(Int.init) ?? 2
        guard frames>0 else {return}
        for rival in [Tour.ladder[0],Tour.world[2],Tour.world[3],Tour.world[4]] {
            var total=0, counts=[String:Int](), scores=0, times=[Double]()
            for j in 0..<frames {
                let seed=UInt64(147+j)
                var f=Frame(seed:seed)
                for count in 0..<220 {
                    if let player=f.blackChoice {f.chooseBlack(player)}
                    let p=Opponent.plan(frame:f,skill:rival.skill,style:rival.style,seed:seed &* 2147483647 &+ UInt64(count))
                    if let loc=p.cuePlacement {check(f.place(loc),"placement")}
                    let s=Stroke(shot:p.shot,nominated:f.target==0 ? p.ball:nil,freeBall:p.freeBall,tactic:p.tactic)
                    let result=play(f,s)
                    f=result.frame;total+=1
                    if result.ruling.points>0 {scores+=1}
                    if let a=result.response {counts[a.rawValue,default:0]+=1}
                    if result.atDrop {times.append(result.early)}
                    if f.winner != nil || f.scores[1-f.turn]>f.scores[f.turn]+f.remaining+7 {break}
                }
            }
            print(rival.name,total,"shots,",scores,"pots,",counts.values.reduce(0,+),"reactions",counts,
                  "pot lead",times.reduce(0,+)/Double(max(1,times.count)))
        }
        print("Audience",n,"checks")
    }
}
