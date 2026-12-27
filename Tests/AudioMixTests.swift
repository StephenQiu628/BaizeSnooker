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
                let read=h.ruling.points>0 && !muted
                precondition(calls == (read ? [ScoreCaller.words(run+h.ruling.points)]:[]),"unexpected referee call")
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
