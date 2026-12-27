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
    func call(_ history:History,option:RefereeMode,practice:Bool,volume:Double) {
        let points=history.ruling.points
        guard option != .off,(!practice || option == .all),points>0,history.ruling.penalty==0,volume>0 else {return}
        let phrase=Self.words(history.frame.run+points)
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
