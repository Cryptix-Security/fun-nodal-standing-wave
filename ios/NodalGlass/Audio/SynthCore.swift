import Accelerate
import Foundation
import os

/// The sound itself, with no dependence on the phone's audio system, so it can be rendered and measured in tests.
///
/// The chain follows the web app's:
///
///     one oscillator per note ─► low-pass ─┬─► dry ─────┐
///                                         └─► reverb ──┴─► volume ─► compressor ─┐
///     binaural pair (left ear, right ear) ─────────────────────────► volume ────┴─► fade ─► out
///
/// Notes and settings arrive from the main thread through a small queue. `render` runs on the audio
/// thread: it allocates nothing, and it only ever *tries* the lock, so it can never be made to wait.
final class SynthCore {
    static let maxVoices = 32
    private static let chunk = 64
    private static let tableSize = 2048
    private static let queueCapacity = 512

    let sampleRate: Double
    private let invSR: Double

    // MARK: Messages from the main thread

    private struct Command {
        enum Kind: UInt8 { case noteOn, noteOff, setFreq, strike, fade, binOn, binOff, binSet }
        var kind: Kind
        var id: UInt32 = 0
        var a = 0.0, b = 0.0, c = 0.0, d = 0.0
    }

    /// Settings where only the latest value matters.
    private struct Mix {
        var master: Float = 0.8, wet: Float = 0.4, dry: Float = 0.8, binBus: Float = 0.8
        var lowpass: Float = 12000
        var timbre: Int32 = 0
    }

    private let lock: UnsafeMutablePointer<os_unfair_lock>
    private let queue: UnsafeMutablePointer<Command>
    private var queueHead = 0
    private var queueCount = 0
    private var pendingMix = Mix()
    private var mixDirty = false

    // MARK: Audio-thread state

    private struct Voice {
        var active = false
        var releasing = false
        var id: UInt32 = 0
        var phase = 0.0
        var freq = 0.0
        var freqTarget = 0.0
        var freqMul = 1.0
        var glideLeft = 0
        var gain: Float = 0
        var gainTarget: Float = 0
        var gainStep: Float = 0
        var rampLeft = 0
        // A struck note: a fast exponential rise to its peak, then an exponential decay to silence.
        var struck = false
        var level = 0.0
        var riseMul = 1.0, fallMul = 1.0
        var riseLeft = 0, fallLeft = 0
    }

    private let voices: UnsafeMutablePointer<Voice>
    /// One cycle of each tone, each followed by a repeat of its first sample.
    private let tables: UnsafeMutablePointer<Float>
    private let tableStride = SynthCore.tableSize + 1
    private var table = 0
    private var previousTable = 0
    private var tableFade: Float = 0
    private let tableFadeStep: Float

    private var mix = Mix()
    private var mixTarget = Mix()
    private var mixReady = false
    private let gainSmooth: Float
    private let filterSmooth: Float

    // Low-pass filter (the browser's biquad low-pass, Q = 0.3 dB).
    private var lpFreq = 0.0
    private var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    private let convolver: Convolver
    private var compressor: Compressor

    // Binaural pair.
    private var binActive = false
    private var binPhaseL = 0.0, binPhaseR = 0.0
    private var binFreqL = 0.0, binFreqR = 0.0
    private var binTargetL = 0.0, binTargetR = 0.0
    private var binGlide = 1.0
    private var binGain: Float = 0, binGainTarget: Float = 0, binGainStep: Float = 0
    private var binRampLeft = 0
    private var binStopping = false

    // The master fade that recordings use to ease in and out. It is the last thing before the output.
    private var fadeGain: Float = 1, fadeTarget: Float = 1, fadeStep: Float = 0
    private var fadeLeft = 0

    private let mono: UnsafeMutablePointer<Float>
    private let wetL: UnsafeMutablePointer<Float>
    private let wetR: UnsafeMutablePointer<Float>

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        invSR = 1 / sampleRate
        lock = .allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())
        queue = .allocate(capacity: Self.queueCapacity)
        queue.initialize(repeating: Command(kind: .noteOff), count: Self.queueCapacity)
        voices = .allocate(capacity: Self.maxVoices)
        voices.initialize(repeating: Voice(), count: Self.maxVoices)
        mono = .allocate(capacity: Self.chunk); mono.initialize(repeating: 0, count: Self.chunk)
        wetL = .allocate(capacity: Self.chunk); wetL.initialize(repeating: 0, count: Self.chunk)
        wetR = .allocate(capacity: Self.chunk); wetR.initialize(repeating: 0, count: Self.chunk)

        // Each tone is a sum of harmonics, scaled so its peak is 1, as the browser's PeriodicWave does.
        let timbres = TimbreID.allCases
        tables = .allocate(capacity: timbres.count * (Self.tableSize + 1))
        for (ti, timbre) in timbres.enumerated() {
            let t = tables + ti * (Self.tableSize + 1)
            var peak = 0.0
            var cycle = [Double](repeating: 0, count: Self.tableSize)
            for i in 0..<Self.tableSize {
                let th = 2 * Double.pi * Double(i) / Double(Self.tableSize)
                var v = 0.0
                for (k, h) in timbre.harmonics.enumerated() where k > 0 && h != 0 { v += h * sin(Double(k) * th) }
                cycle[i] = v
                peak = max(peak, abs(v))
            }
            for i in 0..<Self.tableSize { t[i] = Float(cycle[i] / peak) }
            t[Self.tableSize] = t[0]
        }
        tableFadeStep = Float(1 / (0.1 * sampleRate))
        gainSmooth = Float(1 - exp(-Double(Self.chunk) / (sampleRate * 0.05)))
        filterSmooth = Float(1 - exp(-Double(Self.chunk) / (sampleRate * 0.1)))

        convolver = Convolver(sampleRate: sampleRate)
        compressor = Compressor(sampleRate: sampleRate)
    }

    deinit {
        lock.deallocate(); queue.deallocate(); voices.deallocate(); tables.deallocate()
        mono.deallocate(); wetL.deallocate(); wetR.deallocate()
    }

    // MARK: Main-thread interface

    private func push(_ c: Command) {
        os_unfair_lock_lock(lock)
        if queueCount < Self.queueCapacity {
            queue[(queueHead + queueCount) % Self.queueCapacity] = c
            queueCount += 1
        }
        os_unfair_lock_unlock(lock)
    }

    /// Starts a note at `freq` Hz that fades in to `gain` over `fadeIn` seconds.
    func noteOn(id: UInt32, freq: Double, gain: Double, fadeIn: Double) {
        push(Command(kind: .noteOn, id: id, a: freq, b: gain, c: fadeIn))
    }

    /// Fades a note out over `fade` seconds and then frees it.
    func noteOff(id: UInt32, fade: Double) {
        push(Command(kind: .noteOff, id: id, a: fade))
    }

    /// Slides a sounding note to a new frequency over `glide` seconds.
    func setFreq(id: UInt32, freq: Double, glide: Double) {
        push(Command(kind: .setFreq, id: id, a: freq, b: glide))
    }

    /// Strikes a note: it jumps to `gain` in a few milliseconds and rings away over `ring` seconds by itself.
    func strike(freq: Double, gain: Double, ring: Double) {
        push(Command(kind: .strike, a: freq, b: gain, c: ring))
    }

    /// Moves the master fade to `level` (0...1) over `seconds`. Everything that sounds goes through it.
    func setFade(to level: Double, over seconds: Double) {
        push(Command(kind: .fade, a: level, b: seconds))
    }

    /// Starts the binaural pair, or brings it back if it was fading out.
    func binauralOn(left: Double, right: Double, gain: Double, fadeIn: Double) {
        push(Command(kind: .binOn, a: left, b: right, c: gain, d: fadeIn))
    }

    func binauralOff(fade: Double) {
        push(Command(kind: .binOff, a: fade))
    }

    /// Moves the sounding pair to new frequencies and a new level.
    func binauralSet(left: Double, right: Double, gain: Double, glide: Double) {
        push(Command(kind: .binSet, a: left, b: right, c: gain, d: glide))
    }

    func setMix(master: Double, wet: Double, dry: Double, binBus: Double, lowpass: Double, timbre: Int) {
        os_unfair_lock_lock(lock)
        pendingMix = Mix(master: Float(master), wet: Float(wet), dry: Float(dry), binBus: Float(binBus), lowpass: Float(lowpass), timbre: Int32(timbre))
        mixDirty = true
        os_unfair_lock_unlock(lock)
    }

    /// Silences everything at once. Only call while nothing is rendering.
    func reset() {
        os_unfair_lock_lock(lock)
        queueHead = 0; queueCount = 0
        os_unfair_lock_unlock(lock)
        for i in 0..<Self.maxVoices { voices[i] = Voice() }
        x1 = 0; x2 = 0; y1 = 0; y2 = 0
        convolver.reset(); compressor.reset()
        binActive = false; binGain = 0; binRampLeft = 0; binStopping = false
        tableFade = 0
        fadeGain = fadeTarget; fadeLeft = 0
    }

    // MARK: Rendering (audio thread)

    func render(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        drain()
        var done = 0
        while done < frames {
            let n = min(Self.chunk, frames - done)
            renderChunk(n, left + done, right + done)
            done += n
        }
    }

    private func drain() {
        guard os_unfair_lock_trylock(lock) else { return }
        if mixDirty {
            mixTarget = pendingMix
            mixDirty = false
            if !mixReady {
                mix = mixTarget; mixReady = true
                table = Int(mixTarget.timbre); previousTable = table
            }
        }
        while queueCount > 0 {
            let c = queue[queueHead]
            queueHead = (queueHead + 1) % Self.queueCapacity
            queueCount -= 1
            apply(c)
        }
        os_unfair_lock_unlock(lock)
    }

    private func voiceIndex(id: UInt32) -> Int? {
        for i in 0..<Self.maxVoices where voices[i].active && voices[i].id == id { return i }
        return nil
    }

    private func apply(_ c: Command) {
        switch c.kind {
        case .noteOn:
            let slot = freeSlot()
            var v = Voice()
            v.active = true; v.id = c.id
            v.freq = c.a; v.freqTarget = c.a
            v.gainTarget = Float(c.b)
            v.rampLeft = max(1, Int(c.c * sampleRate))
            v.gainStep = v.gainTarget / Float(v.rampLeft)
            voices[slot] = v
        case .noteOff:
            guard let i = voiceIndex(id: c.id) else { return }
            voices[i].releasing = true
            voices[i].gainTarget = 0
            voices[i].rampLeft = max(1, Int(c.a * sampleRate))
            voices[i].gainStep = -voices[i].gain / Float(voices[i].rampLeft)
        case .setFreq:
            guard let i = voiceIndex(id: c.id), c.a > 0, voices[i].freq > 0 else { return }
            voices[i].freqTarget = c.a
            voices[i].glideLeft = max(1, Int(c.b * sampleRate))
            voices[i].freqMul = pow(c.a / voices[i].freq, 1 / Double(voices[i].glideLeft))
        case .strike:
            let slot = freeSlot()
            let floor = 0.0001, peak = max(floor * 2, c.b)
            var v = Voice()
            v.active = true; v.releasing = true; v.struck = true
            v.freq = c.a; v.freqTarget = c.a
            v.level = floor; v.gain = Float(floor)
            v.riseLeft = max(1, Int(0.012 * sampleRate))
            v.riseMul = pow(peak / floor, 1 / Double(v.riseLeft))
            v.fallLeft = max(1, Int((c.c - 0.012) * sampleRate))
            v.fallMul = pow(floor / peak, 1 / Double(v.fallLeft))
            voices[slot] = v
        case .fade:
            fadeTarget = Float(min(1, max(0, c.a)))
            fadeLeft = Int(c.b * sampleRate)
            if fadeLeft <= 0 { fadeGain = fadeTarget; fadeLeft = 0 } else { fadeStep = (fadeTarget - fadeGain) / Float(fadeLeft) }
        case .binOn:
            if !binActive {
                binActive = true
                binFreqL = c.a; binFreqR = c.b
                binPhaseL = 0; binPhaseR = 0
                binGain = 0
            }
            binStopping = false
            binTargetL = c.a; binTargetR = c.b
            binGlide = 1 - exp(-Double(Self.chunk) / (sampleRate * 0.05))
            binRamp(to: Float(c.c), over: c.d)
        case .binOff:
            guard binActive else { return }
            binStopping = true
            binRamp(to: 0, over: c.a)
        case .binSet:
            guard binActive, !binStopping else { return }
            binTargetL = c.a; binTargetR = c.b
            binGlide = 1 - exp(-Double(Self.chunk) / (sampleRate * max(0.01, c.d)))
            binRamp(to: Float(c.c), over: 0.25)
        }
    }

    /// A free note slot. If every one is busy: the quietest note that is already fading out, or failing that the quietest.
    private func freeSlot() -> Int {
        for i in 0..<Self.maxVoices where !voices[i].active { return i }
        var slot = 0
        var best: Float = .infinity
        for i in 0..<Self.maxVoices where voices[i].releasing && voices[i].gain < best { best = voices[i].gain; slot = i }
        if best == .infinity { for i in 0..<Self.maxVoices where voices[i].gain < best { best = voices[i].gain; slot = i } }
        return slot
    }

    private func binRamp(to target: Float, over seconds: Double) {
        binGainTarget = target
        binRampLeft = max(1, Int(seconds * sampleRate))
        binGainStep = (target - binGain) / Float(binRampLeft)
    }

    private func renderChunk(_ n: Int, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>) {
        // 1. Oscillators.
        vDSP_vclr(mono, 1, vDSP_Length(n))
        if Int(mixTarget.timbre) != table {
            previousTable = table; table = Int(mixTarget.timbre); tableFade = 1
        }
        for i in 0..<Self.maxVoices where voices[i].active { renderVoice(voices + i, n) }
        if tableFade > 0 { tableFade = max(0, tableFade - tableFadeStep * Float(n)) }

        // 2. Low-pass.
        let lpTarget = Double(mixTarget.lowpass)
        if lpFreq == 0 { lpFreq = lpTarget; updateFilter() }
        else if abs(lpTarget - lpFreq) > 0.5 { lpFreq += (lpTarget - lpFreq) * Double(filterSmooth); updateFilter() }
        for i in 0..<n {
            let x = Double(mono[i])
            let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            mono[i] = Float(y)
        }
        if abs(y1) < 1e-20 && abs(y2) < 1e-20 { y1 = 0; y2 = 0 }

        // 3. Reverb, then dry and reverb together at the master volume.
        convolver.process(mono, n, wetL, wetR)
        let inv = 1 / Float(n)
        var dry = mix.dry, wet = mix.wet, master = mix.master, bus = mix.binBus
        let dDry = (mixTarget.dry - dry) * gainSmooth * inv, dWet = (mixTarget.wet - wet) * gainSmooth * inv
        let dMaster = (mixTarget.master - master) * gainSmooth * inv, dBus = (mixTarget.binBus - bus) * gainSmooth * inv
        for i in 0..<n {
            dry += dDry; wet += dWet; master += dMaster
            let d = mono[i] * dry
            left[i] = (d + wetL[i] * wet) * master
            right[i] = (d + wetR[i] * wet) * master
        }
        mix.dry = dry; mix.wet = wet; mix.master = master

        // 4. Compressor.
        compressor.process(left, right, n)

        // 5. The binaural pair skips the reverb and the compressor, so each ear's tone stays clean and separate.
        if binActive {
            binFreqL += (binTargetL - binFreqL) * binGlide
            binFreqR += (binTargetR - binFreqR) * binGlide
            let incL = binFreqL * invSR, incR = binFreqR * invSR
            for i in 0..<n {
                bus += dBus
                if binRampLeft > 0 {
                    binGain += binGainStep
                    binRampLeft -= 1
                    if binRampLeft == 0 { binGain = binGainTarget }
                }
                let g = binGain * bus
                left[i] += Float(sin(2 * Double.pi * binPhaseL)) * g
                right[i] += Float(sin(2 * Double.pi * binPhaseR)) * g
                binPhaseL += incL; if binPhaseL >= 1 { binPhaseL -= 1 }
                binPhaseR += incR; if binPhaseR >= 1 { binPhaseR -= 1 }
            }
            if binStopping && binRampLeft == 0 { binActive = false; binStopping = false; binGain = 0 }
        } else {
            bus += dBus * Float(n)
        }
        mix.binBus = bus

        // 6. The master fade.
        if fadeLeft > 0 || fadeGain != 1 {
            for i in 0..<n {
                if fadeLeft > 0 {
                    fadeGain += fadeStep
                    fadeLeft -= 1
                    if fadeLeft == 0 { fadeGain = fadeTarget }
                }
                left[i] *= fadeGain
                right[i] *= fadeGain
            }
        }
    }

    private func renderVoice(_ vp: UnsafeMutablePointer<Voice>, _ n: Int) {
        var v = vp.pointee
        let size = Double(Self.tableSize)
        let tA = tables + table * tableStride
        let tB = tables + previousTable * tableStride
        var fade = tableFade
        for i in 0..<n {
            let pos = v.phase * size
            let idx = Int(pos)
            let frac = Float(pos - Double(idx))
            var s = tA[idx] + (tA[idx + 1] - tA[idx]) * frac
            if fade > 0 {
                // A tone change crossfades over a tenth of a second rather than clicking.
                let old = tB[idx] + (tB[idx + 1] - tB[idx]) * frac
                s += (old - s) * fade
                fade = max(0, fade - tableFadeStep)
            }
            mono[i] += s * v.gain
            v.phase += v.freq * invSR
            if v.phase >= 1 { v.phase -= 1 }
            if v.glideLeft > 0 {
                v.freq *= v.freqMul
                v.glideLeft -= 1
                if v.glideLeft == 0 { v.freq = v.freqTarget }
            }
            if v.struck {
                if v.riseLeft > 0 { v.level *= v.riseMul; v.riseLeft -= 1 }
                else {
                    v.level *= v.fallMul
                    v.fallLeft -= 1
                    if v.fallLeft <= 0 { v.active = false; break }
                }
                v.gain = Float(v.level)
            } else if v.rampLeft > 0 {
                v.gain += v.gainStep
                v.rampLeft -= 1
                if v.rampLeft == 0 {
                    v.gain = v.gainTarget
                    if v.releasing { v.active = false; break }
                }
            }
        }
        vp.pointee = v
    }

    private func updateFilter() {
        let w0 = 2 * Double.pi * min(lpFreq, sampleRate * 0.49) * invSR
        let alpha = sin(w0) / (2 * pow(10, 0.3 / 20))
        let cosw = cos(w0), a0 = 1 + alpha
        b0 = (1 - cosw) / 2 / a0; b1 = (1 - cosw) / a0; b2 = b0
        a1 = -2 * cosw / a0; a2 = (1 - alpha) / a0
    }

    /// How many notes are sounding or fading. For tests; call only while nothing is rendering.
    var activeVoiceCount: Int { (0..<Self.maxVoices).filter { voices[$0].active }.count }
}
