import AVFoundation

/// Snooker referees announce the break, not the value of a single ball or
/// the frame total. The old run is important when a tied black is re-spotted.
final class ScoreCaller {
    private var synthesizer:AVSpeechSynthesizer?
    private var chosen:AVSpeechSynthesisVoice?
    #if UI_TEST
    var review:((String)->Void)?
    #endif

    static func words(_ points:Int)->String {
        let ones=["zero","one","two","three","four","five","six","seven","eight","nine","ten",
                  "eleven","twelve","thirteen","fourteen","fifteen","sixteen","seventeen","eighteen","nineteen"]
        let tens=["","","twenty","thirty","forty","fifty","sixty","seventy","eighty","ninety"]
        if points<0 || points>999 {return String(points)}
        if points<20 {return ones[points]}
        if points<100 {return tens[points/10]+(points%10==0 ? "":"-"+ones[points%10])}
        return ones[points/100]+" hundred"+(points%100==0 ? "":" and "+words(points%100))
    }
    static func utterance(_ text:String,volume:Double,voice:AVSpeechSynthesisVoice?=nil)->AVSpeechUtterance {
        let sentence=AVSpeechUtterance(string:text)
        sentence.voice=voice ?? AVSpeechSynthesisVoice(language:"en-GB") ?? AVSpeechSynthesisVoice(language:"en-US")
        sentence.pitchMultiplier=0.93
        sentence.rate=0.455
        sentence.volume=Float(min(1,max(0,volume)*0.89))
        return sentence
    }
    private var earlyFoul=false
    private var checkedContact=false
    func beginStroke() {
        checkedContact=false
        earlyFoul=false
    }
    static func permitted(option:RefereeMode,practice:Bool,volume:Double)->Bool {
        option != .off && (!practice || option == .all) && volume>0
    }
    var homeName:String?
    private func player(_ side:Int,_ pro:Int?) -> String {
        if side==0 {return homeName ?? "Player one"}
        return pro.flatMap{Pro.byID($0)?.english} ?? "Player two"
    }
    private static func offence(_ ruling:Ruling)->String {ruling.miss ? "Foul and a miss":"Foul"}

    /// A scratch, wrong first contact or wrong pot can be noticed before
    /// everything stops. Only the actual settlement can award the points.
    /// Do not announce a missed contact or a free-ball snooker prematurely.
    func observe(_ sim:Physics,frame:Frame,stroke:Stroke,option:RefereeMode,practice:Bool,volume:Double) {
        guard !earlyFoul,!sim.settled,Self.permitted(option:option,practice:practice,volume:volume) else {return}
        let newFirst = !checkedContact && !sim.report.first.isEmpty
        checkedContact = checkedContact || newFirst
        guard newFirst || sim.events.contains(where:{$0.kind == .pocket}) else {return}
        guard !sim.report.first.isEmpty || sim.report.potted.contains(0) else {return}
        var partial=frame
        let possible=partial.apply(sim.report,balls:sim.balls,nominated:stroke.nominated,
                                   freeBall:stroke.freeBall,direction:stroke.shot.direction)
        guard possible.penalty>0 else {return}
        // Further pots can raise the penalty, affect whether a miss is
        // called, or remove a snooker. Preview only that endangered stroke
        // in a private solver copy. No frame, score or AI state is mutated.
        if stroke.freeBall != nil && !sim.report.potted.contains(0) && !possible.miss {return}
        var rest=sim,check=frame
        rest.finish()
        let actual=check.apply(rest.report,balls:rest.balls,nominated:stroke.nominated,
                               freeBall:stroke.freeBall,direction:stroke.shot.direction)
        guard actual.penalty>0 else {return}
        earlyFoul=true
        speak(Self.offence(actual),volume:volume)
    }

    func call(_ history:History,option:RefereeMode,practice:Bool,volume:Double,
              after:Frame?=nil,pro:Int?=nil,done:Bool=false) {
        defer {beginStroke()}
        guard Self.permitted(option:option,practice:practice,volume:volume) else {return}
        let before=history.frame, ruling=history.ruling
        let striker=player(before.turn,pro)
        let incoming=player(1-before.turn,pro)
        if ruling.penalty>0 && !earlyFoul {speak(Self.offence(ruling),volume:volume)}
        if ruling.points>0 && ruling.penalty==0 {
            speak(Self.words(before.run+ruling.points),volume:volume)
        } else if !practice && before.run>0 {
            speak(striker+", "+Self.words(before.run),volume:volume)
        }
        if ruling.penalty>0 {
            speak((practice ? "":incoming+", ")+Self.words(ruling.penalty),volume:volume)
        }
        guard let after else {return}
        if after.freeBallAvailable && ruling.penalty>0 {speak("Free ball",volume:volume)}
        if !after.touching.isEmpty && !after.inHand && after.winner==nil {speak("Touching ball",volume:volume)}
        if !practice {
            if !before.blueDecider && after.blueDecider {speak("Blue ball shootout",volume:volume)}
            if before.target==7 && after.target==8 && after.winner==nil {speak("Golden ball",volume:volume)}
            if !before.tieBreak && after.tieBreak {speak("Re-spotted black",volume:volume)}
            if let winner=after.winner {frameWon(winner,pro:pro,done:done,option:option,volume:volume)}
            if after.missWarning && ruling.miss {warn(option:option,volume:volume)}
        }
    }
    func timeCall(_ ruling:Ruling,after:Frame,side:Int,pro:Int?,option:RefereeMode,volume:Double) {
        guard Self.permitted(option:option,practice:false,volume:volume) else {return}
        if ruling.penalty>0 {
            speak("Time foul",volume:volume)
            speak(player(1-side,pro)+", "+Self.words(ruling.penalty),volume:volume)
        } else {speak("Time",volume:volume)}
        if let winner=after.winner {frameWon(winner,pro:pro,done:true,option:option,volume:volume)}
        else if after.blueDecider {speak("Blue ball shootout",volume:volume)}
    }
    func frameWon(_ winner:Int,pro:Int?,done:Bool,option:RefereeMode,volume:Double) {
        guard Self.permitted(option:option,practice:false,volume:volume) else {return}
        speak((done ? "Frame and match, ":"Frame, ")+player(winner,pro),volume:volume)
    }
    func warn(option:RefereeMode,volume:Double) {
        guard Self.permitted(option:option,practice:false,volume:volume) else {return}
        speak("A further miss will cost you the frame",volume:volume)
    }
    private func speak(_ phrase:String,volume:Double) {
        #if UI_TEST
        review?(phrase)
        #else
        if synthesizer==nil {
            chosen=AVSpeechSynthesisVoice(language:"en-GB") ?? AVSpeechSynthesisVoice(language:"en-US")
            synthesizer=AVSpeechSynthesizer()
        }
        guard let synthesizer,let chosen else {return}
        // Queue short calls, so even rapid play never cuts off a previous score.
        synthesizer.speak(Self.utterance(phrase,volume:volume,voice:chosen))
        #endif
    }
    func stop() {
        if let synthesizer {synthesizer.stopSpeaking(at:.immediate)}
    }
}
