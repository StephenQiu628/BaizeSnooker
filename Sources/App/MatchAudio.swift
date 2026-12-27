import Foundation
import AVFAudio
import CoreAudio

/// Match-only sound. All calls are made on the game thread. The device is
/// opened lazily, so a silent launch never takes an output device.
final class MatchAudio {
    #if UI_TEST
    /// Use the real decoded assets, gain, panning and polyphony decisions
    /// while allowing integration tests to run without a hardware output.
    var reviewTime: Double?
    var review: ((String,AVAudioPCMBuffer,Double,Float)->Void)?
    #endif
    private enum Sound: String, CaseIterable {
        case strike, ball, rail, pocket, applause, ovation
        var variants: Int {
            switch self {
            case .strike, .pocket: return 4
            case .ball: return 5
            case .rail: return 3
            case .applause, .ovation: return 1
            }
        }
    }

    private struct Clip {
        let buffer: AVAudioPCMBuffer
        // Maximum peak remaining at each 4 ms boundary. Use both channels,
        // including delayed contacts and reflections in the pocket sounds.
        let envelope: [Double]

        init?(_ url: URL) {
            guard let file = try? AVAudioFile(forReading:url),
                  file.processingFormat.sampleRate == 48_000,
                  file.processingFormat.channelCount == 2,
                  file.length > 0, file.length <= 48_000 * 4,
                  let pcm = AVAudioPCMBuffer(pcmFormat:file.processingFormat,
                                             frameCapacity:AVAudioFrameCount(file.length)) else { return nil }
            do { try file.read(into:pcm) } catch { return nil }
            guard let channels = pcm.floatChannelData, pcm.frameLength > 0 else { return nil }
            let frameCount = Int(pcm.frameLength)
            var peaks = [Double](repeating:0, count:(frameCount+191)/192)
            var maximum: Float = 0
            for frame in (0..<frameCount).reversed() {
                maximum = max(maximum, abs(channels[0][frame]), abs(channels[1][frame]))
                if frame % 192 == 0 { peaks[frame/192] = Double(maximum) }
            }
            buffer = pcm
            envelope = peaks
        }
    }

    private struct Voice {
        let clip: Clip
        let start: Double
        let gain: Double
        let pan: Float
        func headroomUsed(at time:Double) -> Double {
            // Leave two frames of host scheduling margin in the estimate.
            let index = Int(max(0, time-start-0.025) * 250)
            return index < clip.envelope.count ? clip.envelope[index]*gain : 0
        }
    }

    private var clips: [Sound:[Clip]] = [:]
    private var engine: AVAudioEngine?
    private var nodes: [AVAudioPlayerNode] = []
    private var playing = [Voice?](repeating:nil, count:12)
    private var retryAfter = 0.0
    private var lastContact = -1.0
    private var lastApplause = -Double.infinity
    private var lastOvation = -Double.infinity

    var volume = 0.8 {
        didSet {
            volume = volume.isFinite ? clamp(volume,0,1) : 0
            engine?.mainMixerNode.outputVolume = Float(volume)
            if volume == 0 { stop() }
        }
    }

    // Optional heading of the current camera. Default is looking from baulk.
    var listenerYaw = 0.0

    init(root: URL) {
        let folder = root.appendingPathComponent("SFX",isDirectory:true)
        for sound in Sound.allCases {
            clips[sound] = (0..<sound.variants).compactMap {
                Clip(folder.appendingPathComponent("\(sound.rawValue)-\($0).wav"))
            }
        }
    }

    private static func outputAvailable() -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector:kAudioHardwarePropertyDefaultOutputDevice,
            mScope:kAudioObjectPropertyScopeGlobal, mElement:kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),
                                                 &address,0,nil,&size,&device)
        return status == noErr && device != kAudioObjectUnknown
    }

    /// Optional warm-up when loading a match. Missing clips and unavailable
    /// devices leave the simulation untouched. Retry after device changes.
    func prepare() {
        #if UI_TEST
        if reviewTime != nil {return}
        #endif
        guard volume > 0, engine?.isRunning != true else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= retryAfter else { return }
        retryAfter = now + 3
        guard let format = clips.values.compactMap({$0.first?.buffer.format}).first,
              Self.outputAvailable() else { return }
        if engine == nil {
            let graph = AVAudioEngine()
            let output = graph.outputNode.outputFormat(forBus:0)
            guard output.sampleRate > 0 && output.channelCount > 0 else { return }
            let mixer = graph.mainMixerNode
            mixer.outputVolume = Float(volume)
            for _ in playing.indices {
                let player = AVAudioPlayerNode()
                graph.attach(player)
                graph.connect(player,to:mixer,format:format)
                nodes.append(player)
            }
            engine = graph
        }
        do {
            engine?.prepare()
            try engine?.start()
            retryAfter = 0
        } catch {
            nodes.removeAll()
            engine = nil
        }
    }

    /// Attenuate dense rack impacts before mixing. Never discard a new pot
    /// simply because the previous sound still has a long, quiet room tail.
    private func route(_ sound:Sound, intensity:Double, gain:Double,
                       pan:Double, now:Double) -> (index:Int,voice:Voice)? {
        guard let choices = clips[sound], !choices.isEmpty else { return nil }
        // Keep crowd reactions sparse. A major finish can follow a recent
        // ordinary response, but never layer two audiences over one another.
        if sound == .applause && now - lastApplause < 7.5 { return nil }
        if sound == .ovation && (now - lastApplause < 2.3 || now - lastOvation < 4.2) { return nil }
        if sound == .ball || sound == .rail {
            if now-lastContact < 0.028 && intensity < 0.23 { return nil }
            lastContact = now
        }
        let bin = intensity * Double(choices.count-1) + Double.random(in:-0.53...0.53)
        let clip = choices[clamp(Int(bin.rounded()), 0, choices.count-1)]
        var occupied = 0.0, quietest = Double.infinity
        var index = 0
        for i in playing.indices {
            let held = playing[i]?.headroomUsed(at:now) ?? 0
            occupied += held
            if held < quietest { quietest = held; index = i }
        }
        guard quietest < 0.006 else { return nil }
        let budget = max(0,0.91-occupied+quietest)
        let allowed = min(gain, budget/max(0.01,clip.envelope[0]))
        guard allowed > 0.018 else { return nil }
        let voice = Voice(clip:clip,start:now,gain:allowed,pan:Float(clamp(pan,-0.46,0.46)))
        playing[index] = voice
        if sound == .ovation { lastOvation = now }
        if sound == .applause || sound == .ovation { lastApplause = now }
        return (index,voice)
    }

    private func play(_ sound:Sound, intensity:Double, gain:Double, pan:Double) {
        guard volume > 0, intensity.isFinite, gain.isFinite, pan.isFinite else { return }
        #if UI_TEST
        if let time=reviewTime {
            if let routed=route(sound,intensity:intensity,gain:gain,pan:pan,now:time) {
                let v=routed.voice
                review?(sound.rawValue,v.clip.buffer,volume*v.gain,v.pan)
            }
            return
        }
        #endif
        if engine?.isRunning != true { prepare() }
        guard engine?.isRunning == true,
              let (index,voice) = route(sound,intensity:intensity,gain:gain,
                                        pan:pan,now:ProcessInfo.processInfo.systemUptime) else { return }
        let player = nodes[index]
        if player.isPlaying { player.stop() }
        player.pan = voice.pan
        player.volume = Float(voice.gain)
        player.scheduleBuffer(voice.clip.buffer)
        player.play()
    }

    func strike(_ shot:Shot) {
        let amount = clamp(shot.power,0,1)
        play(.strike, intensity:amount-0.08*shot.spin.len,
             gain:0.145 + 0.55 * pow(amount,0.59),pan:0)
    }

    func impact(_ e:Impact) {
        guard e.speed.isFinite && e.speed >= 0, e.speed > 0.047 || e.kind == .pocket else { return }
        let x = e.position.x * cos(listenerYaw) - e.position.y * sin(listenerYaw)
        let pan = x * 0.42
        switch e.kind {
        case .ball:
            let amount = sqrt(min(1,e.speed/3.7))
            play(.ball,intensity:amount,gain:0.66*amount,pan:pan)
        case .rail:
            let amount = sqrt(min(1,e.speed/2.75))
            play(.rail,intensity:amount,gain:0.39*amount,pan:pan)
        case .pocket:
            let amount = sqrt(min(1,e.speed/3.3))
            play(.pocket,intensity:amount,gain:0.275+0.245*amount,pan:pan)
        }
    }

    /// The match controller decides which shots deserve a reaction.
    /// The synthesized stereo sample already includes the response delay.
    func applause(_ response:Appreciation) {
        play(response.major ? .ovation : .applause, intensity:0, gain:response.gain, pan:0)
    }

    func stop() {
        for player in nodes { player.stop() }
        engine?.pause()
        playing = Array(repeating:nil,count:playing.count)
        lastContact = -1
        lastApplause = -Double.infinity
        lastOvation = -Double.infinity
    }
}
