import Foundation

// Tools/compare-escapes.sh reconstructs the v1.3 self-play sample in a
// temporary directory. Reuse every position, even if a subsequent change
// in edge visibility means the same board now allows a direct contact.
@main private struct EscapeReplay {
    static func main() throws {
        let folder=URL(fileURLWithPath:"fixtures",isDirectory:true)
        var cases=[(Frame,UInt64)]()
        let files=try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
        for url in files.sorted(by:{$0.path<$1.path}) where url.pathExtension=="json" {
            let frame=try JSONDecoder().decode(Frame.self,from:Data(contentsOf:url))
            let key=url.deletingPathExtension().lastPathComponent.split(separator:"-")
            let seed=UInt64(key[1])! &* 2147483647 &+ UInt64(key[2])!
            precondition(frame.retries==0 && !frame.inHand && !frame.freeBallAvailable)
            cases.append((frame,seed))
        }
        precondition(cases.count==451 && Pro.all.count==32)
        let hidden=cases.filter{!$0.0.hasDirectContact(fullOnly:false)}
        print("Fixed positions",cases.count,"still fully blocked",hidden.count)
        var legal=0,contained=0,blockedLegal=0,blockedSafe=0
        for pro in Pro.all {
            var hits=0,held=0
            for (before,seed) in cases {
                let pick=Opponent.decision(frame:before,skill:pro.skill,style:pro.style,seed:seed,profile:pro.profile)
                let p=pick.plan
                #if !LEGACY
                if p.tactic == .escape {precondition(pick.insight?.reason == .escape)}
                #endif
                var f=before
                var simulation=Physics(balls:f.balls,shot:p.shot)
                simulation.finish()
                let result=f.apply(simulation.report,balls:simulation.balls,
                                   nominated:f.target==0 ? p.ball:nil,freeBall:p.freeBall,direction:p.shot.direction)
                if result.penalty>0 {continue}
                let saved=result.points>0 || f.winner != nil || !Opponent.simplePot(f)
                hits+=1
                if saved {held+=1}
                if !before.hasDirectContact(fullOnly:false) {
                    blockedLegal+=1
                    if saved {blockedSafe+=1}
                }
            }
            print(pro.id,pro.short,"legal",hits,"retained turn or no easy starter",held)
            legal+=hits
            contained+=held
        }
        print("Fixed sample legal",legal,"of",cases.count*Pro.all.count,"contained",contained)
        print("Still blocked legal",blockedLegal,"of",hidden.count*Pro.all.count,"contained",blockedSafe)
    }
}
