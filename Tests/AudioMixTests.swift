import AVFAudio
import Foundation

/// Audition the same buffers selected by the match engine in an isolated
/// profile. No audio device, microphone, desktop capture or OS events.
enum AudioMixTests {
    static func run(root:URL) throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("baize-mix-"+UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:folder)}
        let game=Play(journal:Journal(directory:folder),root:root)
        let audio=game.audio
        audio.reviewTime=0
        let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
        let n=48000*10
        let tape=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(n))!
        tape.frameLength=AVAudioFrameCount(n)
        let output=tape.floatChannelData!
        for c in 0..<2 {output[c].update(repeating:0,count:n)}
        var calls=[String]()
        game.referee.review={calls.append($0)}
        precondition((1...155).allSatisfy{!ScoreCaller.words($0).isEmpty})
        precondition([1,8,9,16,27,73,100,147,155].map(ScoreCaller.words)==[
            "one","eight","nine","sixteen","twenty-seven","seventy-three","one hundred","one hundred and forty-seven","one hundred and fifty-five"])
        var sample=History(frame:Frame(),stroke:Stroke(shot:Shot()),ruling:Ruling(),report:StrokeReport())
        func reviewCall(_ expected:[String],_ after:Frame?=nil) {
            calls=[]
            game.referee.call(sample,option:.all,practice:false,volume:0.5,after:after,pro:2)
            precondition(calls==expected,"wrong phrase order")
        }
        reviewCall([])
        sample.frame.run=8
        reviewCall(["Player one, eight"])
        game.setPlayerName("  Alex   Lee  ")
        reviewCall(["Alex Lee, eight"])
        calls=[]
        game.referee.frameWon(0,pro:2,done:true,option:.all,volume:0.5)
        precondition(calls==["Frame and match, Alex Lee"] && game.playerName=="Alex Lee")
        game.setPlayerName("")
        precondition(game.playerName=="你")
        for n in 4...7 {
            sample.ruling=Ruling(penalty:n,miss:n==5)
            reviewCall([n==5 ? "Foul and a miss":"Foul","Player one, eight","Judd Trump, "+ScoreCaller.words(n)])
        }
        var blocked=Frame()
        for i in 2...15 {blocked.balls[i].on=false}
        blocked.balls[0]=Ball(0,V(0,-0.4))
        blocked.balls[1]=Ball(1,V(0,0.4))
        blocked.balls[19]=Ball(19,.zero)
        blocked.inHand=false
        sample.frame=blocked
        sample.report.first=[19]
        sample.ruling=blocked.apply(sample.report,balls:blocked.balls)
        precondition(blocked.freeBallAvailable && sample.ruling.miss)
        reviewCall(["Foul and a miss","Judd Trump, five","Free ball"],blocked)
        // Same wrong contact with penalty points needed. No replacement.
        blocked=sample.frame
        blocked.scores=[0,blocked.remaining+1]
        sample.frame=blocked
        sample.ruling=blocked.apply(sample.report,balls:blocked.balls)
        precondition(blocked.freeBallAvailable && !sample.ruling.miss)
        reviewCall(["Foul","Judd Trump, five","Free ball"],blocked)
        game.referee.warn(option:.off,volume:0.5)
        precondition(calls.count==3)
        calls=[]
        // Legal target is a red. Intentionally hit blue on a clear table.
        var start=Frame()
        for i in 2...15 {start.balls[i].on=false}
        start.balls[0]=Ball(0,V(0,-0.4))
        start.balls[1]=Ball(1,V(0.38,0.42))
        start.balls[19]=Ball(19,.zero)
        start.inHand=false
        let stroke=Stroke(shot:Shot(yaw:0,power:0.41))
        var motion=Physics(balls:start.balls,shot:stroke.shot)
        game.referee.beginStroke()
        while !motion.settled {
            motion.tick()
            game.referee.observe(motion,frame:start,stroke:stroke,option:.all,practice:false,volume:0.55)
            if motion.report.first==[19] && !motion.settled {
                precondition(calls==["Foul and a miss"],"first call while balls are moving")
            }
        }
        var end=start
        let decision=end.apply(motion.report,balls:motion.balls)
        let h=History(frame:start,stroke:stroke,ruling:decision,report:motion.report)
        game.referee.call(h,option:.all,practice:false,volume:0.55,after:end)
        precondition(calls.prefix(2)==["Foul and a miss","Player two, five"])
        print("Wrong first contact",calls)
        calls=[]
        var events:[(String,Double)]=[]
        var now=0.0
        var offset:Double?
        audio.review={name,buffer,volume,pan in
            events.append((name,now))
            guard let offset else {return}
            let start=Int((now+offset)*48000)
            let length=Int(buffer.frameLength)
            guard start>=0 && start+length<n else {return}
            let source=buffer.floatChannelData!
            for c in 0..<2 {
                let balance=1-max(0,c==0 ? pan:-pan)
                for i in 0..<length {output[c][start+i]+=source[c][i]*Float(volume)*balance}
            }
        }
        func reactions()->[String] {events.map{$0.0}.filter{$0=="applause" || $0=="ovation"}}
        func review(_ drill:Drill, crowd:Bool=true, training:Bool=false, skip:Bool=false,
                    run:Int=0, scratch:Bool=false, muted:Bool=false, at:Double?=nil) {
            calls=[];events=[];now=0;offset=at
            audio.stop();audio.reviewTime=now
            game.settings.crowd=crowd
            game.settings.soundLevel=muted ? 0:0.55
            let m=Match(training ? .practice:.ranking,Tour.ladder[0],0,drill:training ? drill:nil,seed:147)
            m.frame=drill.layout();m.frame.run=run
            game.begin(m)
            game.shot=Coach.plan(in:m.frame,drill:drill)!
            if scratch {
                game.shot=Shot(yaw:(m.frame.balls[1].p-m.frame.balls[0].p).yaw,power:0.67,spin:V(0,0.90))
            }
            game.shoot()
            if skip {game.skip()}
            for _ in 0..<1800 where game.motion != .ready && game.motion != .opponent {
                now += 1.0/60;audio.reviewTime=now;game.tick(1.0/60)
            }
            if let h=m.memo {
                if scratch {print("In-off",calls)}
                if muted {precondition(calls.isEmpty)}
                else if h.ruling.penalty>0 {
                    let offence=h.ruling.miss ? "Foul and a miss":"Foul"
                    precondition(calls.first==offence && calls.filter({$0==offence}).count==1)
                    precondition(calls.contains((training ? "":"Player two, ")+ScoreCaller.words(h.ruling.penalty)))
                } else if h.ruling.points>0 {
                    precondition(calls.first==ScoreCaller.words(run+h.ruling.points))
                }
                calls.removeAll()
                game.referee.call(h,option:.matches,practice:true,volume:0.5)
                game.referee.call(h,option:.off,practice:false,volume:0.5)
                precondition(calls.isEmpty)
            }
            if scratch {precondition(m.memo?.report.potted==[1,0])}
            if muted || skip {precondition(events.isEmpty);return}
            let names=events.map{$0.0}
            for name in ["strike","ball","pocket"] {precondition(names.contains(name),"missing "+name)}
            if !crowd || training || scratch || drill == .straight && run==0 {
                precondition(reactions().isEmpty,"unexpected crowd")
            } else {
                precondition(reactions()==[run==99 ? "ovation":"applause"],"reaction count")
                let pot=events.first{$0.0=="pocket"}!.1
                let first=events.first{$0.0==reactions().first}!.1
                precondition(abs(pot-first)<0.02,"late applause")
                if drill == .bank {precondition(names.contains("rail"))}
            }
            if at != nil {print(drill.rawValue,events.map{$0.0+"@"+String(format:"%.2f",$0.1)})}
        }
        review(.straight,at:0)
        review(.bank,at:2.6)
        precondition(game.canReplay)
        events=[];offset=nil;now=100;audio.reviewTime=now
        game.watchLast()
        while game.replay != nil && now<125 {now+=1.0/60;audio.reviewTime=now;game.tick(1.0/60)}
        precondition(calls.isEmpty && game.replay==nil && reactions().isEmpty && events.contains{$0.0=="pocket"})
        review(.long)
        review(.straight,run:99)
        review(.long,training:true)
        review(.long,crowd:false)
        review(.long,muted:true)
        review(.long,skip:true)
        review(.long,scratch:true)
        events=[];audio.stop();audio.reviewTime=0;audio.applause(.bank)
        audio.reviewTime=0.2;audio.applause(.thinCut)
        audio.reviewTime=1.4;audio.applause(.century)
        audio.reviewTime=3;audio.applause(.decidingBlack)
        precondition(reactions()==["applause","ovation"],"overlapping crowd")
        audio.review=nil
        var peak:Float=0
        for c in 0..<2 {for i in 0..<n {peak=max(peak,abs(output[c][i]))}}
        precondition(peak>0.06 && peak<0.95)
        print("Match mix · ordinary pot, bank, long, century, practice, replay, scratch, skip, mute and cooldown passed · peak",peak)
        if let path=ProcessInfo.processInfo.environment["BAIZE_AUDITION"] {
            let url=URL(fileURLWithPath:path)
            guard !FileManager.default.fileExists(atPath:url.path),url.pathExtension=="wav" else {return}
            let file=try AVAudioFile(forWriting:url,settings:[
                AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:48000,AVNumberOfChannelsKey:2,
                AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false])
            try file.write(from:tape)
        }
    }
}
