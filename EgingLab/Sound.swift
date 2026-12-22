import AVFoundation
import os

/// Before iOS 27 the engine connects nodes with a call that has since been replaced. It is reached
/// through this protocol so that the one old call lives in one marked place.
private protocol EarlierConnecting {
    func connectAsBefore(_ node: AVAudioNode, to mixer: AVAudioNode, format: AVAudioFormat?)
}

extension AVAudioEngine: EarlierConnecting {
    @available(iOS, deprecated: 27.0)
    fileprivate func connectAsBefore(_ node: AVAudioNode, to mixer: AVAudioNode, format: AVAudioFormat?) {
        connect(node, to: mixer, format: format)
    }
}

/// Fishing sounds made in code: the whir of the reel as you wind, gear ticks, the bail, drag clicks,
/// line running through the guides, the splash, the swish of a jerk, a quiet sea, and music: a radio of
/// slow healing tunes, a guitar picked over a bass, and old pieces for the keyboard while you wait, and a driving
/// tune once a squid is on. No audio files. Clicks land on the same frame as their haptic taps.
final class SoundEngine {
    /// A short sound that rings out by itself.
    private struct Voice {
        var gain: Float
        var decay: Float        // per-sample multiplier
        var phase: Float = 0
        var step: Float         // radians per sample; 0 for pure noise
        var noise: Float        // 0 tone ... 1 noise
        var smooth: Float       // noise low-pass: 1 is bright, near 0 is a dull rumble
        var lowpassed: Float = 0
        var bright: Float = 0   // overtones on the tone: 0 is a pure sine, 1 buzzes
        var sweep: Float = 1    // per-sample multiplier on the pitch; below 1 it drops, like a drum
        var music = false       // part of the tune, so it gets the tune's echo when the tune is a calm one
        var attack: Float = 1   // how fast it swells in, per sample; 1 is at once
        var level: Float = 0    // how far it has swelled, 0...1
    }

    /// A tune: a looping step sequence of drums, bass, and a lead running over chords.
    private struct Tune {
        var name = ""                               // what the radio calls it
        var calm = false                            // healing: long soft chords, a few bell notes, an echo
        var picked = false                          // played on plucked strings: a guitar's, and a bass's under them
        var swing: Float = 0                        // how late the off sixteenths fall, for a shuffle
        var bars: [[Float]] = []                    // written out note by note, bar by bar, where chords will not do
        var harmony: [Int] = []                     // a second picked line under the lead
        var tempo: Float                            // beats per minute; a step is a sixteenth
        var chords: [(root: Float, minor: Bool)]    // one per bar; root as a MIDI note
        var kick: [Bool], snare: [Bool], hat: [Bool]            // 16 steps
        var bass: [Int]                             // semitones above the chord root, -1 rests
        var lead: [Int]                             // chord tones: 0 root, 1 third, 2 fifth, 3 octave..., -1 rests

        static func steps(_ pattern: String) -> [Bool] { pattern.map { $0 == "x" } }
        static func notes(_ pattern: String) -> [Int] { pattern.map { $0.wholeNumberValue ?? -1 } }

        static let fight: [Tune] = [
            // A chase: four on the floor, a galloping bass, arpeggios climbing.
            Tune(tempo: 152, chords: [(45, true), (41, false), (48, false), (43, false)],
                 kick: steps("x...x...x...x..x"), snare: steps("....x.......x..."), hat: steps("..x...x...x...x."),
                 bass: notes("0.00.00.0.00.070"), lead: notes("0123432101234543")),
            // Surf rock: a backbeat, a walking bass, a twanging lead.
            Tune(tempo: 172, chords: [(40, true), (43, false), (45, true), (47, false)],
                 kick: steps("x.....x.x......."), snare: steps("....x.......x.x."), hat: steps("x.x.x.x.x.x.x.x."),
                 bass: notes("0.0.7.0.5.5.7.7."), lead: notes("3.3.2.1.2.2.3.4.")),
            // Festival drums: heavy off-beat kicks under a short pentatonic call.
            Tune(tempo: 138, chords: [(38, true), (38, true), (41, false), (36, false)],
                 kick: steps("x..x..x.x..x.x.."), snare: steps("......x.......xx"), hat: steps("x.xxx.xxx.xxx.xx"),
                 bass: notes("0..0..7.0..0.7.5"), lead: notes("3.2.3...4.3.2.0.")),
        ]
        static let calm: [Tune] = [
            // Still water: a chord swells in each bar, and a bell note or two rings out over it.
            Tune(name: "잔잔한 물결", calm: true, tempo: 60, chords: [(48, false), (43, false), (45, true), (41, false)],
                 kick: steps("................"), snare: steps("................"), hat: steps("................"),
                 bass: notes("0..............."), lead: notes("4.....2...3.....")),
            // Evening tide: slower, the notes falling late in the bar.
            Tune(name: "저녁 물때", calm: true, tempo: 54, chords: [(41, false), (48, false), (43, false), (45, true)],
                 kick: steps("................"), snare: steps("................"), hat: steps("................"),
                 bass: notes("0..............."), lead: notes("....3.....4...2.")),
            // First light: a little brighter, a short tune that climbs and rests.
            Tune(name: "첫 빛", calm: true, tempo: 64, chords: [(50, false), (45, false), (47, true), (43, false)],
                 kick: steps("................"), snare: steps("................"), hat: steps("................"),
                 bass: notes("0.......7......."), lead: notes("2...3...4.......")),
        ]
        private static let rest = steps("................")
        static let guitar: [Tune] = [
            // A walk along the wall: the thumb goes root and fifth on the bass, the fingers pick between.
            Tune(name: "방파제 산책", picked: true, tempo: 92, chords: [(43, false), (40, true), (48, false), (50, false)],
                 kick: rest, snare: rest, hat: rest,
                 bass: notes("0...7...0...7..."), lead: notes("..3.4.2...4.3.5...3.4.2.5.4.3.2.")),
            // A night boat's bossa: the bass leans ahead of the bar, two strings answer each other, a brush keeps time.
            Tune(name: "밤배 보사노바", picked: true, harmony: notes("1..3..2...2.1..."), tempo: 76,
                 chords: [(45, true), (50, true), (43, false), (48, false)],
                 kick: rest, snare: rest, hat: steps("x.x.x.x.x.x.x.x."),
                 bass: notes("0.....7.0.....7."), lead: notes("2..4..3...4.3...")),
            // A blues at dusk: the bass walks a shuffle up the chord, and the guitar says little.
            Tune(name: "해질녘 블루스", picked: true, swing: 0.3, tempo: 72,
                 chords: [(40, false), (40, false), (45, false), (40, false), (47, false), (45, false), (40, false), (47, false)],
                 kick: rest, snare: rest, hat: steps("....x.......x..."),
                 bass: notes("0.0.4.4.7.7.9.7."), lead: notes("......3.2.....1...4...3.2.3.....")),
        ]
        static let classical: [Tune] = [
            // Bach, the first prelude of the Well-Tempered Clavier: five notes to a bar, broken the same way every time.
            Tune(name: "바흐 · 프렐류드 다장조", picked: true, bars: [
                [60, 64, 67, 72, 76], [60, 62, 69, 74, 77], [59, 62, 67, 74, 77], [60, 64, 67, 72, 76], [60, 64, 69, 76, 81],
                [60, 62, 66, 69, 74], [59, 62, 67, 74, 79], [59, 60, 64, 67, 72], [57, 60, 64, 67, 72], [50, 57, 62, 66, 72],
                [55, 59, 62, 67, 71], [55, 58, 64, 67, 73], [53, 57, 62, 69, 74], [53, 56, 62, 65, 71], [52, 55, 60, 67, 72],
                [52, 53, 57, 60, 65], [50, 53, 57, 60, 65], [43, 50, 55, 59, 65], [48, 52, 55, 60, 64]],
                 tempo: 66, chords: [(48, false)], kick: rest, snare: rest, hat: rest,
                 bass: notes("................"), lead: notes("0123423401234234")),
            // Pachelbel's canon: the same eight chords round and round, a slow line over them and then a running one.
            Tune(name: "파헬벨 · 캐논", picked: true, tempo: 96,
                 chords: [(50, false), (45, false), (47, true), (42, true), (43, false), (50, false), (43, false), (45, false)],
                 kick: rest, snare: rest, hat: rest,
                 bass: notes("0.......7......."),
                 lead: notes("4...0.1.2.1.0.1." + "5...0.1.2.1.0.1." + "4...0.1.2.1.0.1." + "5...0.1.2.1.0.1."
                             + "4...0.1.2.1.0.1." + "5...0.1.2.1.0.1." + "4...0.1.2.1.0.1." + "4...0.1.2.1.3.2."
                             + "3.4.5.4.3.2.1.2." + "5.4.3.2.3.4.5.4." + "3.4.5.4.3.2.1.2." + "5.4.3.2.3.4.5.4."
                             + "3.4.5.4.3.2.1.2." + "5.4.3.2.3.4.5.4." + "3.2.1.2.3.4.5.4." + "3.2.1.2.4.3.2.1.")),
        ]
        static let all = fight + calm + guitar + classical

        /// Seconds once through, to where it comes round again.
        var seconds: Double {
            let steps = max(16 * max(chords.count, bars.count), lead.count, bass.count)
            return Double(steps) * 15 / Double(tempo)
        }
    }

    /// The steady sounds, set from the game every frame.
    struct Levels {
        var volume: Float = 0.7
        var hiss: Float = 0         // line leaving the spool or sliding through the guides
        var wind: Float = 0         // 0 still air ... 1 a gale
        var reelTurns: Float = 0    // handle turns per second; 0 is a still reel
        var reelLoad: Float = 0     // 0 winding slack ... 1 winding against a heavy squid
        var tune = 0                // which fight tune is playing, counted from 1; 0 is none
    }

    /// Everything only the audio thread touches.
    private final class RenderState: @unchecked Sendable {
        var voices: [Voice] = []
        private var seaLow: Float = 0, seaSwell: Float = 0, hissNow: Float = 0, hissLow: Float = 0
        private var windNow: Float = 0, windLow: Float = 0, windLower: Float = 0
        private var turns: Float = 0, load: Float = 0, gear: Float = 0
        private var seed: UInt32 = 22222   // a tiny generator: nothing on the audio thread may block
        private var tune = 0, step = 0, untilStep: Float = 0
        private var echo = [Float](repeating: 0, count: 18_522), echoAt = 0, soft: Float = 0
        // Plucked strings: each is a loop of sound going round and round, wearing smooth as it goes, the way a string does.
        // All the room they will ever need is taken here, since nothing on the audio thread may allocate.
        private static let stringCount = 14, stringRoom = 1300
        private var strings = [Float](repeating: 0, count: stringCount * stringRoom)
        private var stringLength = [Int](repeating: 0, count: stringCount), stringAt = [Int](repeating: 0, count: stringCount)
        private var stringKeep = [Float](repeating: 0, count: stringCount), stringLevel = [Float](repeating: 0, count: stringCount)
        private var nextString = 0

        /// Plucks the string that has rung longest. `soft` near 0 is the flesh of a thumb, near 1 a nail.
        private func pluck(_ note: Float, gain: Float, ring: Float, soft: Float, sampleRate: Float) {
            let pitch = 440 * pow(2, (note - 69) / 12), length = min(Self.stringRoom, max(8, Int(sampleRate / pitch + 0.5)))
            let string = nextString, base = string * Self.stringRoom
            nextString = (nextString + 1) % Self.stringCount
            var low: Float = 0
            for i in 0..<length {
                seed = seed &* 1664525 &+ 1013904223
                low += (Float(seed >> 8) / 8_388_608 - 1 - low) * soft
                strings[base + i] = low
            }
            stringLength[string] = length
            stringAt[string] = 0
            stringKeep[string] = pow(0.001, 1 / (ring * pitch))     // fades to a thousandth in `ring` seconds, whatever its pitch
            stringLevel[string] = gain / max(0.3, soft.squareRoot())
        }

        init() { voices.reserveCapacity(128) }   // room for every voice, so playing never allocates

        /// Start the sounds of one sixteenth of the tune.
        private func play(_ tune: Tune, step: Int, sampleRate: Float) {
            func fade(_ seconds: Float) -> Float { pow(0.001, 1 / (seconds * sampleRate)) }
            func pitch(_ note: Float) -> Float { 2 * .pi * 440 * pow(2, (note - 69) / 12) / sampleRate }
            let chord = tune.chords[(step / 16) % tune.chords.count], at = step % 16
            guard voices.count < 110 else { return }
            if tune.picked {
                let third: Float = chord.minor ? 3 : 4
                func above(_ tone: Int) -> Float { Float(tone / 3) * 12 + (tone % 3 == 0 ? 0 : (tone % 3 == 1 ? third : 7)) }
                let low = tune.bass[step % tune.bass.count], high = tune.lead[step % tune.lead.count]
                if !tune.bars.isEmpty {
                    // Written out: the figure says which of the bar's notes comes now. The lowest are held under the rest.
                    let bar = tune.bars[(step / 16) % tune.bars.count]
                    if high >= 0, high < bar.count {
                        pluck(bar[high], gain: high == 0 ? 0.3 : 0.2, ring: high < 2 ? 3.5 : 1.8, soft: high == 0 ? 0.35 : 0.5, sampleRate: sampleRate)
                    }
                    return
                }
                if low >= 0 { pluck(chord.root - 12 + Float(low), gain: 0.42, ring: 1.4, soft: 0.2, sampleRate: sampleRate) }
                if high >= 0 { pluck(chord.root + 12 + above(high), gain: 0.22, ring: 2.4, soft: 0.5, sampleRate: sampleRate) }
                if !tune.harmony.isEmpty {
                    let under = tune.harmony[step % tune.harmony.count]
                    if under >= 0 { pluck(chord.root + 12 + above(under), gain: 0.16, ring: 1.8, soft: 0.4, sampleRate: sampleRate) }
                }
                // A brush, or a palm on the strings, where the tune keeps time.
                if tune.hat[at] {
                    voices.append(Voice(gain: 0.035, decay: fade(0.05), step: 0, noise: 1, smooth: 0.5, music: true, attack: 1 / (0.004 * sampleRate)))
                }
                return
            }
            if tune.calm {
                // Nothing is struck: chords breathe in over most of a second, notes ring for seconds.
                func swell(_ seconds: Float) -> Float { 1 / (seconds * sampleRate) }
                let third: Float = chord.minor ? 3 : 4
                if at == 0 {
                    for string in 0..<4 {   // no array here: nothing on the audio thread may allocate
                        let above: Float = string == 0 ? 0 : (string == 1 ? third : (string == 2 ? 7 : 12))
                        voices.append(Voice(gain: 0.05, decay: fade(6), step: pitch(chord.root + 12 + above),
                                            noise: 0, smooth: 1, bright: 0.12, music: true, attack: swell(0.8)))
                    }
                }
                if tune.bass[at] >= 0 {
                    voices.append(Voice(gain: 0.15, decay: fade(4), step: pitch(chord.root - 12 + Float(tune.bass[at])),
                                        noise: 0, smooth: 1, music: true, attack: swell(0.08)))
                }
                if tune.lead[at] >= 0 {
                    let tone = tune.lead[at]
                    let note = chord.root + 12 + Float(tone / 3) * 12 + (tone % 3 == 0 ? 0 : (tone % 3 == 1 ? third : 7))
                    voices.append(Voice(gain: 0.11, decay: fade(3), step: pitch(note), noise: 0, smooth: 1, music: true, attack: swell(0.006)))
                    voices.append(Voice(gain: 0.025, decay: fade(1.5), step: pitch(note + 12), noise: 0, smooth: 1, music: true, attack: swell(0.006)))
                }
                return
            }
            if tune.kick[at] {
                voices.append(Voice(gain: 0.5, decay: fade(0.2), step: pitch(50), noise: 0, smooth: 1, sweep: 0.9997, music: true))
            }
            if tune.snare[at] {
                voices.append(Voice(gain: 0.22, decay: fade(0.13), step: pitch(57), noise: 0.85, smooth: 0.7, music: true))
            }
            if tune.hat[at] {
                voices.append(Voice(gain: 0.05, decay: fade(0.035), step: 0, noise: 1, smooth: 1, music: true))
            }
            if tune.bass[at] >= 0 {
                voices.append(Voice(gain: 0.2, decay: fade(0.22), step: pitch(chord.root - 12 + Float(tune.bass[at])),
                                    noise: 0, smooth: 1, bright: 0.9, music: true))
            }
            if tune.lead[at] >= 0 {
                // Chord tones going up: root, third, fifth, then the same an octave higher.
                let third: Float = chord.minor ? 3 : 4, tone = tune.lead[at]
                let above = Float(tone / 3) * 12 + (tone % 3 == 0 ? 0 : (tone % 3 == 1 ? third : 7))
                voices.append(Voice(gain: 0.11, decay: fade(0.18),
                                    step: pitch(chord.root + 24 + above),
                                    noise: 0, smooth: 1, bright: 0.5, music: true))
            }
        }

        func next(_ levels: Levels, sampleRate: Float) -> Float {
            let hissTarget = levels.hiss
            seed = seed &* 1664525 &+ 1013904223
            let white = Float(seed >> 8) / 8_388_608 - 1
            // Sea: deep filtered noise that swells every few seconds.
            seaLow += (white - seaLow) * 0.02
            seaSwell += 2 * .pi * 0.13 / sampleRate
            var sample = seaLow * (0.35 + 0.25 * sin(seaSwell))
            // Line hiss: bright noise.
            hissNow += (hissTarget - hissNow) * 0.001
            hissLow += (white - hissLow) * 0.5
            sample += (white - hissLow) * hissNow
            // Wind: a hollow band of noise that opens up as it gusts.
            windNow += (levels.wind - windNow) * 0.00005
            windLow += (white - windLow) * (0.02 + 0.05 * windNow)
            windLower += (windLow - windLower) * 0.012
            sample += (windLow - windLower) * windNow * 0.8
            // Reel: only a faint hum of the gears under the ratchet's ticks, lower and fuller under load.
            // No noise in it: any hiss here sounds like sweeping dust.
            turns += (levels.reelTurns - turns) * 0.0008
            load += (levels.reelLoad - load) * 0.0008
            if turns > 0.03 {
                gear += 2 * .pi * (70 + 55 * turns) * (1 - 0.25 * load) / sampleRate
                if gear > 2 * .pi { gear -= 2 * .pi }
                let hum = sin(gear) + 0.4 * sin(2 * gear) + 0.3 * load * sin(0.5 * gear)
                sample += min(1, turns / 2.5) * (0.012 + 0.05 * load) * hum
            }
            // Music, counted out in samples so it never drifts.
            if levels.tune != tune {
                tune = levels.tune
                step = 0
                untilStep = 0
            }
            if tune > 0, tune <= Tune.all.count {
                untilStep -= 1
                if untilStep <= 0 {
                    // In a shuffle the sixteenths go long and short by turns.
                    let lilt = Tune.all[tune - 1].swing * (step % 2 == 0 ? 1 : -1)
                    untilStep += sampleRate * 15 / Tune.all[tune - 1].tempo * (1 + lilt)
                    play(Tune.all[tune - 1], step: step, sampleRate: sampleRate)
                    step += 1
                }
            }
            var music: Float = 0
            for i in voices.indices {
                voices[i].lowpassed += (white - voices[i].lowpassed) * voices[i].smooth
                var tone = sin(voices[i].phase)
                if voices[i].bright > 0 {
                    tone = (tone + voices[i].bright * (0.5 * sin(2 * voices[i].phase) + 0.33 * sin(3 * voices[i].phase))) * 0.7
                }
                voices[i].step *= voices[i].sweep
                voices[i].level += (1 - voices[i].level) * voices[i].attack
                let sound = voices[i].gain * voices[i].level * (tone * (1 - voices[i].noise) + voices[i].lowpassed * voices[i].noise)
                if voices[i].music { music += sound } else { sample += sound }
                voices[i].phase += voices[i].step
                voices[i].gain *= voices[i].decay
            }
            for string in 0..<Self.stringCount where stringLength[string] > 0 {
                let base = string * Self.stringRoom, at = stringAt[string], next = at + 1 == stringLength[string] ? 0 : at + 1
                let out = strings[base + at]
                strings[base + at] = 0.5 * (out + strings[base + next]) * stringKeep[string]
                stringAt[string] = next
                music += out * stringLevel[string]
            }
            if tune > Tune.fight.count {
                // Each note comes back, fainter, a little under half a second later, and the top is rounded off.
                // Strings have a room about them, no more.
                let wet = music + (Tune.all[tune - 1].picked ? 0.22 : 0.5) * echo[echoAt]
                echo[echoAt] = wet
                echoAt = (echoAt + 1) % echo.count
                soft += (wet - soft) * (Tune.all[tune - 1].picked ? 0.8 : 0.35)
                sample += 1.3 * soft
            } else {
                sample += 1.6 * music     // the fight tune is up front, over the reel and the sea
            }
            return sample
        }
    }

    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    #if DEBUG
    /// Writes what is played to a file, for a film. Silent meanwhile.
    func film(to url: URL) {
        queue.async { [self] in
            guard let source else { return }
            let format = source.outputFormat(forBus: 0)
            let file = try? AVAudioFile(forWriting: url, settings: format.settings)
            engine.mainMixerNode.outputVolume = 0
            source.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in try? file?.write(from: buffer) }
        }
    }
    #endif
    private let lock = OSAllocatedUnfairLock(initialState: [Voice]())
    private let levels = OSAllocatedUnfairLock(initialState: Levels())
    private let sampleRate: Float = 44_100

    /// Starting and stopping audio can block for a moment, so it happens off the main thread, in order.
    private let queue = DispatchQueue(label: "sound")

    func start() {
        queue.async { [self] in startEngine() }
    }

    private func startEngine() {
        if source == nil {
            guard let format = AVAudioFormat(standardFormatWithSampleRate: Double(sampleRate), channels: 1) else { return }
            let render = RenderState()
            let node = AVAudioSourceNode { [lock, levels, sampleRate] _, _, frameCount, audioBufferList in
                // Take new voices, then render without holding the lock.
                lock.withLock { pending in
                    render.voices.append(contentsOf: pending)
                    pending.removeAll(keepingCapacity: true)
                }
                let now = levels.withLock { $0 }
                let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard let out = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                for frame in 0..<Int(frameCount) {
                    out[frame] = max(-1, min(1, render.next(now, sampleRate: sampleRate) * now.volume))
                }
                render.voices.removeAll { $0.gain < 0.0005 }
                return noErr
            }
            engine.attach(node)
            if #available(iOS 27.0, *) {
                try? engine.connectNode(node, to: engine.mainMixerNode, format: format)
            } else {
                (engine as any EarlierConnecting).connectAsBefore(node, to: engine.mainMixerNode, format: format)
            }
            source = node
        }
        // Mixes with other audio and obeys the silent switch, like most games.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        try? AVAudioSession.sharedInstance().setPreferredIOBufferDuration(0.005)   // a click is heard the moment it is felt
        try? AVAudioSession.sharedInstance().setActive(true)
        try? engine.start()
    }

    func stop() {
        queue.async { [engine] in engine.pause() }
    }

    var volume: Double = 0.7 {
        didSet { levels.withLock { $0.volume = Float(volume) } }
    }

    /// Steady bright noise: line leaving the spool. 0 is off.
    func setHiss(_ level: Double) {
        levels.withLock { $0.hiss = Float(level) }
    }

    /// The wind in the ears, 0...1.
    func setWind(_ level: Double) {
        levels.withLock { $0.wind = Float(level) }
    }

    /// Thunder: a dull crack, then a long roll that swells after it.
    func thunder(near: Double) {
        add(Voice(gain: Float(1.2 * near), decay: decay(over: 0.9), step: 0, noise: 1, smooth: 0.05, attack: 1 / (0.02 * sampleRate)))
        add(Voice(gain: Float(3 + 2 * near), decay: decay(over: 5.5), step: 0, noise: 1, smooth: 0.008, attack: 1 / (0.5 * sampleRate)))
    }

    /// The reel being wound: `turns` handle turns per second against `load` (0...1).
    func setReel(turns: Double, load: Double) {
        levels.withLock {
            $0.reelTurns = Float(turns)
            $0.reelLoad = Float(load)
        }
    }

    static let fightTunes = 1...Tune.fight.count
    static let calmTunes = (Tune.fight.count + 1)...(Tune.fight.count + Tune.calm.count)
    static let guitarTunes = (calmTunes.upperBound + 1)...(calmTunes.upperBound + Tune.guitar.count)
    static let classicalTunes = (guitarTunes.upperBound + 1)...Tune.all.count
    /// A tune as it would sound, played to nobody: so that what the radio plays can be measured.
    static func playing(_ tune: Int, seconds: Double, sampleRate: Float = 44_100) -> [Float] {
        let render = RenderState()
        var levels = Levels()
        levels.tune = tune
        return (0..<Int(seconds * Double(sampleRate))).map { _ in render.next(levels, sampleRate: sampleRate) * levels.volume }
    }
    /// What a tune is called, and how long it takes to come round.
    static func name(of tune: Int) -> String { Tune.all.indices.contains(tune - 1) ? Tune.all[tune - 1].name : "" }
    static func seconds(of tune: Int) -> Double { Tune.all.indices.contains(tune - 1) ? Tune.all[tune - 1].seconds : 0 }

    /// Play a tune from its start, or 0 to stop.
    func setTune(_ tune: Int) {
        levels.withLock { $0.tune = tune }
    }

    /// One click of the drag: a steel pawl snapping off a tooth and ringing. A rough drag rings lower.
    func dragClick(smoothness: Double) {
        let pitch = 3300 + 900 * smoothness
        burst(gain: 0.3, seconds: 0.004, brightness: 1)
        tone(pitch: pitch, gain: 0.26, seconds: 0.035)
        tone(pitch: pitch * 1.71, gain: 0.14, seconds: 0.022)
    }

    /// A pitched tick, like a gear tooth or a drag clicker.
    func click(pitch: Double, gain: Double, seconds: Double = 0.012) {
        add(Voice(gain: Float(gain), decay: decay(over: seconds), step: Float(2 * Double.pi * pitch) / sampleRate,
                  noise: 0.35, smooth: 0.9))
    }

    /// One tooth of the reel's ratchet: a small clear ring, like a fingernail on a steel bell.
    func reelClick() {
        tone(pitch: 4186, gain: 0.06, seconds: 0.045)
        tone(pitch: 4186 * 2.76, gain: 0.02, seconds: 0.02)
    }

    /// A ringing note.
    func tone(pitch: Double, gain: Double, seconds: Double) {
        add(Voice(gain: Float(gain), decay: decay(over: seconds), step: Float(2 * Double.pi * pitch) / sampleRate,
                  noise: 0, smooth: 1))
    }

    /// A burst of noise. `brightness` near 1 is a swish through air, near 0 a splash's body.
    func burst(gain: Double, seconds: Double, brightness: Double) {
        add(Voice(gain: Float(gain), decay: decay(over: seconds), step: 0, noise: 1, smooth: Float(brightness)))
    }

    /// Money changing hands at the market: the till's bell for what is bought, coins counted out for what is sold.
    func till(spent: Bool) {
        if spent {
            burst(gain: 0.25, seconds: 0.03, brightness: 0.9)
            tone(pitch: 2637, gain: 0.16, seconds: 0.5)
            tone(pitch: 3951, gain: 0.1, seconds: 0.7)
        } else {
            for (n, pitch) in [1568.0, 2093, 2637, 3136].enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.07 * Double(n)) { [weak self] in self?.tone(pitch: pitch, gain: 0.12, seconds: 0.18) }
            }
        }
    }

    /// The lure going into the water, heard from where the angler stands: the slap of it on the surface, the hollow
    /// gulp of the hole it leaves closing over, the wash of the water it threw up, and the last drops coming down.
    func plop(weight: Double, distance: Double) {
        let force = min(1.6, max(0.6, (weight / 20).squareRoot())), near = 1 / (1 + distance / 45), loud = force * near
        add(Voice(gain: Float(0.5 * loud), decay: decay(over: 0.035), step: 0, noise: 1, smooth: 0.75))
        let pitch = 210 / force
        add(Voice(gain: Float(0.55 * loud), decay: decay(over: 0.16), step: Float(2 * Double.pi * pitch) / sampleRate, noise: 0.08, smooth: 0.3,
                  sweep: Float(pow(2.4, 1 / (0.11 * Double(sampleRate)))), attack: 1 / (0.012 * sampleRate)))
        add(Voice(gain: Float(0.5 * loud), decay: decay(over: 0.45), step: 0, noise: 1, smooth: 0.11, attack: 1 / (0.03 * sampleRate)))
        for drop in 0..<5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16 + 0.07 * Double(drop) + 0.03 * Double((drop * 7) % 3)) { [weak self] in
                guard let self else { return }
                let note = 900.0 + 260 * Double((drop * 5) % 4)
                self.add(Voice(gain: Float(0.11 * near), decay: self.decay(over: 0.03), step: Float(2 * Double.pi * note) / self.sampleRate,
                               noise: 0.1, smooth: 0.6, sweep: Float(pow(1.5, 1 / (0.03 * Double(self.sampleRate))))))
            }
        }
    }

    /// A rod cutting the air: soft noise that swells in and dies away. Nothing sharp in it, no front edge.
    func swish(gain: Double, seconds: Double) {
        add(Voice(gain: Float(gain), decay: decay(over: seconds), step: 0, noise: 1, smooth: 0.3,
                  attack: 1 / (0.045 * sampleRate)))
    }

    private func add(_ voice: Voice) {
        lock.withLock { pending in
            if pending.count < 32 { pending.append(voice) }
        }
    }

    /// Per-sample multiplier that fades a sound to a thousandth over `seconds`.
    private func decay(over seconds: Double) -> Float {
        Float(pow(0.001, 1 / (seconds * Double(sampleRate))))
    }
}
