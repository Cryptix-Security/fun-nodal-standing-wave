import Foundation
import Observation
import QuartzCore
import SwiftUI
import UIKit

/// One sounding (or fading) note, and the pattern it draws.
struct Layer {
    enum Kind: Equatable {
        /// One of the four drifting voices.
        case voice(Int)
        /// The single note of Patterns mode, or the quiet drone under Primes mode.
        case solo
        /// A note held on one of the eight play-along keys.
        case play(Int)
        /// A flash of pattern at a peak in Primes mode, in the color of the given voice.
        case hit(Int)
    }

    var kind: Kind
    /// Scale step, which is also the plate mode.
    var deg: Int
    /// Pitched by the spacing of the Riemann zeros, whatever the scale. Primes mode uses this.
    var zero = false
    var gain: Double
    /// How strongly it shows, on top of its fades. Only Primes mode's flashes are below 1.
    var amp = 1.0
    /// When it started, and how long its fade-in takes.
    var t0: Double
    var fadeIn: Double
    /// When it was released, and how long its fade-out takes.
    var releasedAt: Double?
    var fadeOut = 0.0
    /// Phase of its slow visual pulse.
    var phi: Double
    /// Random detune, -0.5...0.5, worth up to 3.5 cents in equal temperament.
    var detune: Double
    /// The synth note that is playing it, if it is sounding.
    var sound: UInt32?

    /// Which of the five colors it draws in: a voice's own, or the played-note color.
    var colorIndex: Int {
        switch kind {
        case .voice(let i), .hit(let i): i
        case .solo, .play: 4
        }
    }

    /// How fast its colored panes pulse, at shimmer 1.
    var shimmerRate: Double {
        switch kind {
        case .voice(let i), .hit(let i): VoiceSpec.all[i].shimmerRate
        case .solo, .play: Tables.playedShimmerRate
        }
    }

    var isPlayed: Bool { if case .play = kind { true } else { false } }
    var isLive: Bool { releasedAt == nil }
}

/// A line of the on-stage note readout.
struct ReadoutRow: Equatable, Identifiable {
    let id: Int
    let color: String
    let note: String
    let detail: String
}

/// Runs the instrument: the four drifting voices of Music mode, the single pattern of Patterns mode,
/// the counting wave of Primes mode, the notes you hold yourself, and what the plate shows.
/// A port of the web app's scheduling logic, with the same timings.
@MainActor @Observable
final class Conductor {
    // MARK: State the interface watches

    /// The current settings. Change them through `set`, `binding` or `apply`, so sound and picture follow.
    private(set) var s: Settings
    private(set) var running = false
    /// True once the sound has been started at least once since launch.
    private(set) var started = false
    /// The scale step each voice is on.
    private(set) var voiceDeg: [Int]
    private(set) var readout: [ReadoutRow] = []
    private(set) var toast: String?
    private(set) var mode: Mode = .voices
    /// The pattern showing in Patterns mode, 0...15.
    private(set) var pattern = 0
    /// The play-along keys being held, 0...7.
    private(set) var heldKeys: Set<Int> = []
    /// Primes mode: where the count is, and how well this many zeros find the primes.
    var primesLive = ""
    var primesSummary = ""
    /// What the About box explains.
    var helpKey: HelpKey = .idle
    /// Recording a video: under way, fading out and finishing, the running time, and the finished file.
    var recording = false
    var recStopping = false
    var recClock = "00:00"
    var recResult: VideoRecorder.Result?

    // MARK: Internals

    @ObservationIgnored let audio: AudioEngine
    @ObservationIgnored private let store: SettingsStore?
    @ObservationIgnored let defaults: Settings
    @ObservationIgnored let reduceMotion: Bool
    @ObservationIgnored let now: () -> Double
    @ObservationIgnored private var random: () -> Double
    @ObservationIgnored private let nowPlaying = NowPlaying()

    @ObservationIgnored var layers: [Layer] = []
    @ObservationIgnored private var voiceNext = [Double](repeating: .infinity, count: 4)
    @ObservationIgnored private var nextSound: UInt32 = 1
    @ObservationIgnored var audioOK = false
    @ObservationIgnored private var binauralSounding = false
    @ObservationIgnored private var fills = [RGB](repeating: RGB(r: 1, g: 1, b: 1), count: 5)
    @ObservationIgnored private var rotation = 0.0
    @ObservationIgnored private var lastRefresh = 0.0
    @ObservationIgnored private var timer: DispatchSourceTimer?
    @ObservationIgnored private var toastToken = 0

    // Primes mode (see Conductor+Primes.swift).
    @ObservationIgnored var primes = PrimesState()

    // Recording (see Conductor+Recording.swift).
    @ObservationIgnored let recorder = VideoRecorder()
    @ObservationIgnored var rec = RecordingState()

    static let binauralMax = 0.12

    /// - Parameters:
    ///   - store: where settings are kept between launches. Pass nil to keep nothing.
    ///   - autoTick: run the note scheduler on a timer. Tests turn this off and call `tick` themselves.
    init(audio: AudioEngine = AudioEngine(),
         store: SettingsStore? = SettingsStore(),
         reduceMotion: Bool? = nil,
         now: @escaping () -> Double = CACurrentMediaTime,
         random: @escaping () -> Double = { Double.random(in: 0..<1) },
         autoTick: Bool = true) {
        self.audio = audio
        self.store = store
        let reduceMotion = reduceMotion ?? UIAccessibility.isReduceMotionEnabled
        self.reduceMotion = reduceMotion
        self.now = now
        self.random = random
        defaults = Settings.defaults(reduceMotion: reduceMotion)
        s = store?.load(fallback: defaults) ?? defaults
        voiceDeg = VoiceSpec.all.map(\.startDegree)
        rebuildColors()

        // Before the first Start the voices are already on the plate, silently.
        if s.holdDrone { voiceDeg[0] = 0 }
        for i in 0..<4 where s.voices[i] { voiceDeg[i] = freeDeg(i) }
        modeLayers(fadeIn: 0)
        applyMix()

        audio.onInterrupted = { [weak self] in MainActor.assumeIsolated { self?.interrupted() } }
        audio.onResume = { [weak self] in MainActor.assumeIsolated { if self?.running == false { self?.start() } } }
        audio.onConfigurationChange = { [weak self] in MainActor.assumeIsolated { self?.resound() } }

        if autoTick {
            // The scheduler runs on a timer, not on screen frames, so notes keep changing with the screen locked.
            let t = DispatchSource.makeTimerSource(queue: .main)
            t.schedule(deadline: .now() + 0.1, repeating: 0.1)
            t.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.tick() } }
            t.resume()
            timer = t
        }
    }

    // MARK: Changing settings

    /// Changes one setting and lets sound and picture follow.
    func set<T: Equatable>(_ key: WritableKeyPath<Settings, T>, to value: T) {
        if let help = HelpKey.forSetting[key] { helpKey = help }
        guard s[keyPath: key] != value else { return }
        let old = s
        s[keyPath: key] = value
        s.sanitize()
        settingsChanged(from: old)
    }

    func binding<T: Equatable>(_ key: WritableKeyPath<Settings, T>) -> Binding<T> {
        Binding(get: { self.s[keyPath: key] }, set: { self.set(key, to: $0) })
    }

    private func settingsChanged(from old: Settings) {
        if s.colors != old.colors { rebuildColors(); lastRefresh = 0 }
        if s.timbre != old.timbre || s.volume != old.volume || s.reverb != old.reverb { applyMix() }
        let pitchChanged = s.scale != old.scale || s.root != old.root || s.tuning != old.tuning
            || s.freq != old.freq || s.intonation != old.intonation
        if pitchChanged { retune() }
        else if s.binaural != old.binaural || s.beat != old.beat || s.beatLevel != old.beatLevel { applyBinaural() }
        if s.holdDrone != old.holdDrone { applyHold() }
        if s.keepAwake != old.keepAwake { updateIdleTimer() }
        if s.readout != old.readout { lastRefresh = 0; if !s.readout { readout = [] } }
        if s.zeros != old.zeros { primesRecompute() }
        if pitchChanged { updateNowPlaying() }
        store?.save(s)
    }

    /// Makes a whole setup current: used by the presets, share links and Reset all.
    func apply(_ new: Settings) {
        let wantVoices = new.voices
        var n = new
        n.voices = s.voices
        n.sanitize()
        s = n
        rebuildColors(); lastRefresh = 0
        for i in 0..<4 where s.voices[i] != wantVoices[i] { toggleVoice(i) }
        applyMix(); retune(); applyHold(); updateIdleTimer(); updateNowPlaying()
        primesRecompute()
        store?.save(s)
    }

    func usePreset(_ preset: Preset) {
        var n = s.base(defaults: defaults)
        preset.apply(&n)
        if reduceMotion { n.shimmer = defaults.shimmer; n.rotation = 0 }
        apply(n)
        setMode(preset.mode, autoStart: false)
        if !running { start() }
        helpKey = .preset(preset.id)
        show(toast: preset.label + " loaded.")
    }

    func resetAll() {
        apply(s.base(defaults: defaults))
        setMode(.voices, autoStart: false)
        helpKey = .reset
        show(toast: "Everything is back to the starting setup.")
    }

    // MARK: Share links

    /// A link that holds the current sound, tuning, colors, visuals and mode. It opens the same setup on the website.
    var shareURL: URL { SetupLink.url(settings: s, defaults: defaults, mode: mode, pattern: pattern) }

    /// Opens a setup from a link someone shared. Returns false if the text has no Nodal Glass setup in it.
    @discardableResult
    func open(link text: String) -> Bool {
        guard let setup = SetupLink.read(text, base: s.base(defaults: defaults)) else {
            show(toast: "That doesn’t look like a Nodal Glass link.")
            return false
        }
        apply(setup.settings)
        pattern = setup.pattern
        if setup.mode == mode && mode == .explore { goPattern(pattern) } else { setMode(setup.mode, autoStart: false) }
        show(toast: "Opened a shared setup.")
        return true
    }

    func resetColors() {
        set(\.colors, to: Settings.defaultColors)
        helpKey = .resetColors
        show(toast: "Colors reset.")
    }

    func setColor(_ i: Int, hex: String) {
        guard RGB.isHex(hex), s.colors[i].lowercased() != hex.lowercased() else { return }
        var c = s.colors
        c[i] = hex
        set(\.colors, to: c)
        helpKey = i < 4 ? .voice(i) : .playColor
    }

    /// Saves at once, for when the app is about to leave the screen.
    func saveNow() { store?.save(s, after: 0) }

    private func rebuildColors() {
        fills = s.colors.enumerated().map { RGB(hex: $1) ?? RGB(hex: Settings.defaultColors[$0])! }
    }

    // MARK: What each voice is doing, for the interface

    func voiceFreq(_ i: Int) -> Double { s.degFreq(voiceDeg[i]) }

    // MARK: Layers

    private func layerWeight(_ l: Layer, _ t: Double) -> Double {
        var w = l.fadeIn > 0 ? min(1, max(0, (t - l.t0) / l.fadeIn)) : 1
        if let off = l.releasedAt { w *= 1 - min(1, max(0, (t - off) / max(l.fadeOut, 1e-6))) }
        return w
    }

    /// The pitch a layer stands for.
    func layerFreq(_ l: Layer) -> Double { l.zero ? s.zeroFreq(l.deg) : s.degFreq(l.deg) }

    private func soundFreq(_ l: Layer) -> Double {
        // A few cents of random detune keep equal-tempered notes from sounding static. Just intonation stays exact.
        layerFreq(l) * (s.intonation == .just ? 1 : pow(2, l.detune * 7 / 1200))
    }

    private func soundOn(_ i: Int, fadeIn: Double) {
        guard audioOK, layers[i].sound == nil else { return }
        let id = nextSound
        nextSound &+= 1
        audio.core.noteOn(id: id, freq: soundFreq(layers[i]), gain: layers[i].gain, fadeIn: max(0.05, fadeIn))
        layers[i].sound = id
    }

    private func addLayer(_ kind: Layer.Kind, deg: Int, zero: Bool = false, gain: Double, fadeIn: Double) {
        layers.append(Layer(kind: kind, deg: deg, zero: zero, gain: gain, t0: now(), fadeIn: fadeIn,
                            phi: random() * 6.283, detune: random() - 0.5))
        // Notes you play yourself sound even while the voices are stopped.
        if running || layers[layers.count - 1].isPlayed { soundOn(layers.count - 1, fadeIn: fadeIn) }
    }

    private func addVoiceLayer(_ i: Int, fadeIn: Double) {
        addLayer(.voice(i), deg: voiceDeg[i], gain: VoiceSpec.all[i].gain, fadeIn: fadeIn)
    }

    private func release(_ i: Int, over seconds: Double) {
        guard layers[i].releasedAt == nil else { return }
        layers[i].releasedAt = now()
        layers[i].fadeOut = seconds
        if let id = layers[i].sound { audio.core.noteOff(id: id, fade: seconds) }
        layers[i].sound = nil
    }

    private func liveLayers(of voice: Int) -> [Int] {
        layers.indices.filter { layers[$0].kind == .voice(voice) && layers[$0].isLive }
    }

    private func liveLayers(_ kind: Layer.Kind) -> [Int] {
        layers.indices.filter { layers[$0].kind == kind && layers[$0].isLive }
    }

    private func prune(_ t: Double) {
        layers.removeAll { l in
            if let off = l.releasedAt { return t > off + l.fadeOut + 0.05 }
            return false
        }
    }

    // MARK: The drifting voices

    private func takenDegs(except i: Int) -> Set<Int> {
        Set((0..<4).filter { $0 != i && s.voices[$0] }.map { voiceDeg[$0] })
    }

    /// The voice's own step if no other voice is on it, otherwise the nearest free step in its range.
    private func freeDeg(_ i: Int) -> Int {
        let v = VoiceSpec.all[i], taken = takenDegs(except: i), deg = voiceDeg[i]
        if !taken.contains(deg) { return deg }
        for d in 1...(v.hi - v.lo) {
            for step in [deg + d, deg - d] where step >= v.lo && step <= v.hi && !taken.contains(step) { return step }
        }
        return deg
    }

    /// Moves a voice to `target`, or to a random nearby free step, crossfading from its old note.
    private func change(_ i: Int, to target: Int? = nil) {
        let v = VoiceSpec.all[i]
        let next: Int
        if let target {
            if target == voiceDeg[i] && !liveLayers(of: i).isEmpty { return }
            next = target
        } else {
            let taken = takenDegs(except: i)
            let candidates = [-2, -1, -1, 1, 1, 2].map { voiceDeg[i] + $0 }.filter { $0 >= v.lo && $0 <= v.hi && !taken.contains($0) }
            guard !candidates.isEmpty else { return }
            next = candidates[min(candidates.count - 1, Int(random() * Double(candidates.count)))]
        }
        let crossfade = v.crossfade / s.pace
        for l in liveLayers(of: i) { release(l, over: crossfade) }
        voiceDeg[i] = next
        addVoiceLayer(i, fadeIn: crossfade)
    }

    /// Makes sure the phone is giving us sound. Returns false, with a note on screen, if it will not.
    @discardableResult
    private func ensureAudio(orSay message: String) -> Bool {
        audioOK = audio.start()
        if !audioOK { show(toast: message) }
        #if DEBUG
        if audioOK, AudioProbe.isRequested, probe == nil { probe = AudioProbe(); probe?.attach(to: audio) }
        #endif
        applyMix()
        return audioOK
    }

    func start() {
        ensureAudio(orSay: "Sound is not available right now, but the pattern still runs.")
        running = true
        started = true
        let t = now()
        if mode == .voices {
            for i in 0..<4 where s.voices[i] {
                let live = liveLayers(of: i)
                if live.isEmpty { addVoiceLayer(i, fadeIn: 3) }
                else { for l in live { soundOn(l, fadeIn: 2.5) } }
                voiceNext[i] = t + VoiceSpec.all[i].firstChange / s.pace
            }
        } else {
            let live = liveLayers(.solo)
            if live.isEmpty { modeLayers(fadeIn: 1.5) }
            else { for l in live { soundOn(l, fadeIn: 1.5) } }
        }
        binauralOn(fadeIn: 3)
        registerRemoteCommands()
        updateIdleTimer(); updateNowPlaying(); refreshPrimesText()
    }

    func stop() {
        running = false
        for i in layers.indices where layers[i].isLive { release(i, over: 3) }
        heldKeys = []
        binauralOff(over: 3)
        voiceNext = [Double](repeating: .infinity, count: 4)
        audio.stopWhenQuiet()
        if recording { requestStopRecording() }
        updateIdleTimer(); updateNowPlaying(); refreshPrimesText()
    }

    func toggleRun() { helpKey = .start; if running { stop() } else { start() } }

    /// The phone took the sound away: a call came in, or the headphones were pulled out.
    private func interrupted() {
        if running { stop() } else { releaseKeys() }
    }

    // MARK: Modes

    /// The layers a mode starts with.
    private func modeLayers(fadeIn: Double) {
        switch mode {
        case .voices: for i in 0..<4 where s.voices[i] { addVoiceLayer(i, fadeIn: fadeIn) }
        case .explore: addLayer(.solo, deg: pattern, gain: Tables.soloGain, fadeIn: fadeIn)
        case .primes: addLayer(.solo, deg: 0, zero: true, gain: Tables.primesDroneGain, fadeIn: fadeIn)
        }
    }

    /// Switches between Music, Patterns and Primes. Notes you are holding carry on.
    func setMode(_ m: Mode, autoStart: Bool) {
        guard m != mode else { return }
        for i in layers.indices where layers[i].isLive && !layers[i].isPlayed { release(i, over: 1.5) }
        voiceNext = [Double](repeating: .infinity, count: 4)
        mode = m
        if m == .primes { primesEnter() }
        if autoStart && !running {
            start()
        } else if running || !started {
            modeLayers(fadeIn: 1.5)
            if m == .voices && running {
                let t = now()
                for i in 0..<4 where s.voices[i] { voiceNext[i] = t + VoiceSpec.all[i].firstChange / s.pace }
            }
        }
        helpKey = .idle
        refreshPrimesText(); updateNowPlaying()
    }

    /// Patterns mode: shows pattern `k`, wrapping around at either end, and starts the sound if it is off.
    func goPattern(_ k: Int) {
        pattern = ((k % 16) + 16) % 16
        guard mode == .explore else { return }
        for l in liveLayers(.solo) { release(l, over: 1.2) }
        if running { addLayer(.solo, deg: pattern, gain: Tables.soloGain, fadeIn: 1.2) } else { start() }
        helpKey = .pattern
        updateNowPlaying()
    }

    /// "3 of 16 · (2,3) · C3, 130.8 Hz"
    var patternLabel: String {
        let f = s.degFreq(pattern)
        return "\(pattern + 1) of 16 · \(Tables.modeLabel(pattern)) · \(s.noteName(f, cents: false)), \(Fmt.hz(f))"
    }

    // MARK: Notes you play yourself

    /// Holds the note on play-along key `k` (0...7), or lets it fade if it is already held. Up to four at once.
    func toggleKey(_ k: Int) {
        helpKey = .key(k)
        let held = liveLayers(.play(k))
        if !held.isEmpty {
            for l in held { release(l, over: 2.5) }
        } else {
            ensureAudio(orSay: "Sound is not available right now.")
            let playing = layers.indices.filter { layers[$0].isPlayed && layers[$0].isLive }
            if playing.count >= 4 { release(playing[0], over: 2.5) }
            addLayer(.play(k), deg: Tables.keyDegrees[k], gain: Tables.playedGain, fadeIn: 0.7)
            started = true
        }
        refreshHeldKeys()
        // With the voices stopped, the engine only runs for these notes: let the last one ring out, then shut it down.
        if !running && heldKeys.isEmpty { audio.stopWhenQuiet() }
    }

    private func releaseKeys() {
        for i in layers.indices where layers[i].isPlayed && layers[i].isLive { release(i, over: 2.5) }
        refreshHeldKeys()
        if !running { audio.stopWhenQuiet() }
    }

    private func refreshHeldKeys() {
        var held = Set<Int>()
        for l in layers where l.isLive { if case .play(let k) = l.kind { held.insert(k) } }
        if held != heldKeys { heldKeys = held }
    }

    func keyFreq(_ k: Int) -> Double { s.degFreq(Tables.keyDegrees[k]) }

    func toggleVoice(_ i: Int) {
        let on = !s.voices[i]
        s.voices[i] = on
        if !on {
            for l in liveLayers(of: i) { release(l, over: 3) }
        } else {
            voiceDeg[i] = freeDeg(i)
            if mode == .voices && (running || !started) {
                addVoiceLayer(i, fadeIn: running ? 3 : 1.2)
                voiceNext[i] = running ? now() + VoiceSpec.all[i].period * 0.5 / s.pace : .infinity
            }
        }
        helpKey = .voice(i)
        store?.save(s)
    }

    /// Slides every sounding note to its pitch under the current scale and tuning.
    private func retune() {
        for l in layers { if let id = l.sound { audio.core.setFreq(id: id, freq: soundFreq(l), glide: 1.5) } }
        applyBinaural(glide: 0.5)
    }

    private func applyHold() {
        if s.holdDrone {
            if voiceDeg[0] != 0 {
                if s.voices[0] && mode == .voices && (running || !started) { change(0, to: 0) } else { voiceDeg[0] = 0 }
            }
        } else if running && mode == .voices && s.voices[0] {
            voiceNext[0] = now() + VoiceSpec.all[0].period * 0.5 / s.pace
        }
    }

    func applyMix() {
        audio.core.setMix(master: s.volume * s.timbre.gain, wet: s.reverb * 0.9, dry: 1 - s.reverb * 0.45,
                          binBus: s.volume, lowpass: s.timbre.lowpass, timbre: s.timbre.index)
    }

    /// The note scheduler. Called ten times a second; `time` is only passed by tests.
    func tick(at time: Double? = nil) {
        let t = time ?? now()
        if running && mode == .voices {
            for i in 0..<4 where s.voices[i] && t >= voiceNext[i] && !(i == 0 && s.holdDrone) {
                change(i)
                voiceNext[i] = t + (VoiceSpec.all[i].period / s.pace) * (0.8 + 0.4 * random())
            }
        }
        // The screen's frames also advance the count. This keeps it going when no frames are drawn, as with the phone locked.
        advancePrimes(to: t)
        checkAutoStop(t)
        prune(t)
        refresh(t)
    }

    /// After the audio hardware changed and the engine restarted from silence: bring every live note back.
    private func resound() {
        guard running || !heldKeys.isEmpty, !audio.isRunning else { return }
        for i in layers.indices { layers[i].sound = nil }
        binauralSounding = false
        audioOK = audio.start()
        applyMix()
        for i in layers.indices where layers[i].isLive && (running || layers[i].isPlayed) { soundOn(i, fadeIn: 0.5) }
        if running { binauralOn(fadeIn: 0.5) }
    }

    // MARK: Binaural beat

    private var binauralGain: Double { Self.binauralMax * s.beatLevel }

    private func binauralOn(fadeIn: Double) {
        guard audioOK, !binauralSounding, s.binaural else { return }
        let f = s.binauralFreqs
        audio.core.binauralOn(left: f.left, right: f.right, gain: binauralGain, fadeIn: max(0.05, fadeIn))
        binauralSounding = true
    }

    private func binauralOff(over seconds: Double) {
        guard binauralSounding else { return }
        audio.core.binauralOff(fade: seconds)
        binauralSounding = false
    }

    /// Brings the two tones in line with the current settings: on or off, rate, level and key note.
    private func applyBinaural(glide: Double = 0.05) {
        if !s.binaural || !running { binauralOff(over: 1.5); return }
        if !binauralSounding { binauralOn(fadeIn: 2); return }
        let f = s.binauralFreqs
        audio.core.binauralSet(left: f.left, right: f.right, gain: binauralGain, glide: glide)
    }

    // MARK: The picture

    /// Advances the animation by `dt` seconds and writes what the shader needs into `u`
    /// (see `Plate.metal.txt` for the layout). `centerUp` shifts the plate's center up, in pixels.
    func fillFrame(t: Double, dt: Double, width: Float, height: Float, centerUp: Float, into u: inout [Float]) {
        rotation = (rotation + dt * s.rotation * .pi / 180 / 60).truncatingRemainder(dividingBy: 2 * .pi)
        prune(t)
        advancePrimes(to: t)
        var active: [(index: Int, weight: Double)] = []
        for i in layers.indices {
            layers[i].phi += dt * layers[i].shimmerRate * s.shimmer
            let w = layerWeight(layers[i], t) * layers[i].amp
            if w > 0.002 { active.append((i, w)) }
        }
        if active.count > 12 {
            active.sort { $0.weight > $1.weight }
            active.removeLast(active.count - 12)
        }
        var sum = 0.0, ar = 0.0, ag = 0.0, ab = 0.0
        for j in 0..<12 {
            let a = 16 + j * 4, b = 64 + j * 4, d = 112 + j * 4
            guard j < active.count else {
                for k in 0..<4 { u[a + k] = 0; u[b + k] = 0; u[d + k] = 0 }
                continue
            }
            let l = layers[active[j].index], w = active[j].weight
            let mode = Tables.modes[l.deg], fill = fills[l.colorIndex], line = fill.line
            u[a] = Float(mode.m); u[a + 1] = Float(mode.n); u[a + 2] = Float(mode.sign); u[a + 3] = Float(w)
            u[b] = fill.r; u[b + 1] = fill.g; u[b + 2] = fill.b; u[b + 3] = Float(cos(l.phi))
            u[d] = line.r; u[d + 1] = line.g; u[d + 2] = line.b; u[d + 3] = 0
            sum += w; ar += Double(fill.r) * w; ag += Double(fill.g) * w; ab += Double(fill.b) * w
        }
        let ak = sum > 0 ? 0.06 * min(1, sum) / sum : 0
        u[0] = width; u[1] = height; u[2] = 0; u[3] = centerUp
        u[4] = Float(s.zoom); u[5] = Float(rotation); u[6] = Float(0.0004 * s.lines); u[7] = Float(s.glass)
        u[8] = Float(fadeValue(t)); u[9] = Float(s.plate.symmetry); u[10] = min(width, height) * Float(s.zoom) * 0.55; u[11] = s.sand ? 1 : 0
        u[12] = Float(ar * ak); u[13] = Float(ag * ak); u[14] = Float(ab * ak); u[15] = Float(active.count)

        refresh(t)
    }

    /// Four times a second: brings the note readout, the Primes text and the recording clock up to date.
    private func refresh(_ t: Double) {
        guard t - lastRefresh > 0.25 || t < lastRefresh else { return }
        lastRefresh = t
        if s.readout {
            // The four voices first, then the pattern or drone, then the notes you hold.
            func order(_ l: Layer) -> Int {
                switch l.kind {
                case .voice(let i): i
                case .solo, .hit: 10
                case .play(let k): 20 + k
                }
            }
            let rows = layers.filter(\.isLive).sorted { order($0) < order($1) }.enumerated().map { n, l in
                let f = layerFreq(l)
                return ReadoutRow(id: n, color: s.colors[l.colorIndex], note: s.noteName(f),
                                  detail: Fmt.hz(f) + " · " + Tables.modeLabel(l.deg))
            }
            if rows != readout { readout = rows }
        }
        refreshHeldKeys()
        if mode == .primes { refreshPrimesText() }
        if recording { refreshRecordingClock(t) }
    }

    // MARK: The phone

    func updateIdleTimer() {
        // A recording needs the screen on: no frames are drawn once the phone locks.
        UIApplication.shared.isIdleTimerDisabled = recording || (running && s.keepAwake)
    }

    private func registerRemoteCommands() {
        nowPlaying.register(play: { [weak self] in if self?.running == false { self?.start() } },
                            pause: { [weak self] in if self?.running == true { self?.stop() } },
                            toggle: { [weak self] in self?.toggleRun() })
    }

    private func updateNowPlaying() {
        guard started else { return }
        let tuning = s.tuning == .freq ? "built on " + Fmt.hz(s.freq) : s.tuning == .a432 ? "A = 432 Hz" : "A = 440 Hz"
        let what = mode == .primes ? "Hear the primes" : mode == .explore ? "Pattern \(pattern + 1) of 16" : s.scale.label
        nowPlaying.update(playing: running, subtitle: what + ", " + tuning)
    }

    func show(toast text: String) {
        toast = text
        toastToken += 1
        let token = toastToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
            MainActor.assumeIsolated { if self?.toastToken == token { self?.toast = nil } }
        }
    }

    #if DEBUG
    @ObservationIgnored private var probe: AudioProbe?
    #endif
}
