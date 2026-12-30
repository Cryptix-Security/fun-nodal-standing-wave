import XCTest
@testable import NodalGlass

/// Music mode end to end: the conductor drives the real AVAudioEngine graph, rendering into memory
/// instead of to the speaker, and the result is measured.
@MainActor
final class ConductorTests: XCTestCase {
    private let sr = AudioEngine.sampleRate

    private final class Clock { var t = 100.0 }

    private func makeConductor(clock: Clock, store: SettingsStore? = nil) -> Conductor {
        var seed: UInt64 = 7
        let random: () -> Double = {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        return Conductor(audio: AudioEngine(offline: true), store: store, reduceMotion: false,
                         now: { clock.t }, random: random, autoTick: false)
    }

    private func tail(_ x: [Float]) -> [Float] { Array(x.suffix(32768)) }

    /// True if `x` has a clear tone within 0.5% of `hz` (the voices are detuned by up to 3.5 cents).
    private func hasTone(_ hz: Double, in x: [Float]) -> Bool {
        Spectrum.peaks(in: x, sampleRate: sr, count: 12).contains { abs($0.hz - hz) / hz < 0.005 && $0.amplitude > 0.003 }
    }

    func testStartPlaysTheFourVoicesAtTheirPitches() {
        let clock = Clock()
        let c = makeConductor(clock: clock)
        XCTAssertFalse(c.running)
        c.start()
        XCTAssertTrue(c.running)
        let out = c.audio.renderOffline(seconds: 6)
        let x = tail(out.left)
        XCTAssertGreaterThan(Spectrum.rms(x), 0.02, "the engine's output is not silent")
        XCTAssertLessThan(Spectrum.peak(out.left), 0.9, "and nowhere near clipping")
        // Default setup: A = 432 Hz, minor pentatonic, voices on steps 0, 5, 8 and 12.
        for (i, deg) in [0, 5, 8, 12].enumerated() {
            XCTAssertEqual(c.voiceDeg[i], deg)
            XCTAssertTrue(hasTone(c.s.degFreq(deg), in: x), "voice \(i) at \(c.s.degFreq(deg)) Hz")
        }
        XCTAssertEqual(c.s.degFreq(0), 108, accuracy: 1e-9)
        XCTAssertEqual(c.s.degFreq(12), 108 * 4 * pow(2, 5.0 / 12), accuracy: 1e-9)
    }

    func testStopFadesToSilence() {
        let clock = Clock()
        let c = makeConductor(clock: clock)
        c.start()
        _ = c.audio.renderOffline(seconds: 4)
        c.stop()
        XCTAssertFalse(c.running)
        let out = c.audio.renderOffline(seconds: 9)
        XCTAssertLessThan(Spectrum.peak(Array(out.left.suffix(Int(sr)))), 1e-4, "silent after the 3 second fade and the reverb")
    }

    func testRetuningSlidesTheNotes() {
        let clock = Clock()
        let c = makeConductor(clock: clock)
        c.set(\.voices, to: [true, false, false, false])
        c.set(\.reverb, to: 0)
        c.start()
        _ = c.audio.renderOffline(seconds: 4)
        c.set(\.tuning, to: .freq)
        c.set(\.freq, to: 528)
        c.set(\.intonation, to: .just)
        let out = c.audio.renderOffline(seconds: 4)
        let top = Spectrum.peaks(in: tail(out.left), sampleRate: sr, count: 1)
        XCTAssertEqual(top.first?.hz ?? 0, 132, accuracy: 0.3, "528 Hz folded down two octaves, with no detune in just intonation")
    }

    func testBinauralBeatThroughTheEngine() {
        let clock = Clock()
        let c = makeConductor(clock: clock)
        c.set(\.voices, to: [false, false, false, false])
        c.set(\.beat, to: 7)
        c.start()
        c.set(\.binaural, to: true)
        // A long stretch, so the measurement can tell two tones 7 Hz apart cleanly from each other.
        let out = c.audio.renderOffline(seconds: 6)
        let l = Array(out.left.suffix(131072)), r = Array(out.right.suffix(131072))
        let level = Conductor.binauralMax * c.s.beatLevel * c.s.volume
        XCTAssertEqual(Spectrum.amplitude(of: 216, in: l, sampleRate: sr), level, accuracy: level * 0.03, "left ear: the key note")
        XCTAssertEqual(Spectrum.amplitude(of: 223, in: r, sampleRate: sr), level, accuracy: level * 0.03, "right ear: 7 Hz higher")
        XCTAssertLessThan(Spectrum.amplitude(of: 223, in: l, sampleRate: sr), 1e-5)
        XCTAssertLessThan(Spectrum.amplitude(of: 216, in: r, sampleRate: sr), 1e-5)
        c.set(\.binaural, to: false)
        let off = c.audio.renderOffline(seconds: 2.5)
        XCTAssertLessThan(Spectrum.peak(Array(off.left.suffix(4800))), 1e-6, "switching it off fades it out")
    }

    func testVoicesDriftWithinTheirRangesAndNeverShareAStep() {
        let clock = Clock()
        let c = makeConductor(clock: clock)
        c.start()
        var seen = [Set<Int>](repeating: [], count: 4)
        var uniforms = [Float](repeating: 0, count: 160)
        // Ten minutes of the scheduler's ticks, with the picture drawn alongside.
        for _ in 0..<6000 {
            clock.t += 0.1
            c.tick()
            c.fillFrame(t: clock.t, dt: 0.1, width: 1206, height: 2622, centerUp: 0, into: &uniforms)
            for i in 0..<4 {
                let v = VoiceSpec.all[i]
                XCTAssertTrue((v.lo...v.hi).contains(c.voiceDeg[i]))
                seen[i].insert(c.voiceDeg[i])
            }
            XCTAssertEqual(Set(c.voiceDeg).count, 4, "no two voices on the same step")
            XCTAssertLessThanOrEqual(c.layers.count, 12, "faded notes are cleared away")
            XCTAssertTrue((4...12).contains(Int(uniforms[15])), "every voice is on the plate, with crossfades overlapping")
        }
        for i in 0..<4 { XCTAssertGreaterThan(seen[i].count, 2, "voice \(i) moved around") }
    }

    func testHoldingTheDrone() {
        let clock = Clock()
        let c = makeConductor(clock: clock)
        c.start()
        for _ in 0..<1200 { clock.t += 0.1; c.tick() }
        c.set(\.holdDrone, to: true)
        XCTAssertEqual(c.voiceDeg[0], 0)
        for _ in 0..<3000 {
            clock.t += 0.1; c.tick()
            XCTAssertEqual(c.voiceDeg[0], 0, "the drone stays on the key note")
        }
    }

    func testPresetsSetEverythingButLeaveVolumeAlone() {
        let clock = Clock()
        let c = makeConductor(clock: clock)
        c.set(\.volume, to: 0.33)
        c.set(\.sand, to: true)
        c.usePreset(Preset.all.first { $0.id == "calm" }!)
        XCTAssertTrue(c.running, "a preset starts the sound")
        XCTAssertEqual(c.s.volume, 0.33)
        XCTAssertFalse(c.s.sand, "settings the preset does not list go back to the defaults")
        XCTAssertEqual(c.s.scale, .majorPenta)
        XCTAssertEqual(c.s.tuning, .freq)
        XCTAssertEqual(c.s.freq, 528)
        XCTAssertEqual(c.s.intonation, .just)
        XCTAssertTrue(c.s.holdDrone)
        XCTAssertEqual(c.voiceDeg[0], 0)
        XCTAssertEqual(c.s.rotation, 6)

        c.usePreset(Preset.all.first { $0.id == "sand" }!)
        XCTAssertEqual(c.s.voices, [true, true, false, false])
        XCTAssertEqual(c.s.plate, .square)
        XCTAssertTrue(c.s.sand)
        XCTAssertEqual(c.layers.filter { $0.releasedAt == nil }.count, 2)

        c.resetAll()
        XCTAssertEqual(c.s.voices, [true, true, true, true])
        XCTAssertEqual(c.s.volume, 0.33)
        var expected = Settings()
        expected.volume = 0.33
        XCTAssertEqual(c.s, expected)
    }

    // MARK: Patterns mode

    func testPatternsModePlaysOnePatternAtATime() {
        let clock = Clock()
        let c = makeConductor(clock: clock)
        c.set(\.reverb, to: 0)
        // A pure tone, so the only pitch in the air is the pattern's own, with no overtones to mistake for voices.
        c.set(\.timbre, to: .sine)
        c.setMode(.explore, autoStart: true)
        XCTAssertTrue(c.running, "choosing Patterns starts the sound")
        XCTAssertEqual(c.mode, .explore)
        var x = tail(c.audio.renderOffline(seconds: 4).left)
        XCTAssertEqual(Spectrum.peaks(in: x, sampleRate: sr, count: 1).first?.hz ?? 0, c.s.degFreq(0), accuracy: 0.5, "pattern 1 alone")
        XCTAssertFalse(hasTone(c.s.degFreq(5), in: x), "the four voices are paused")
        XCTAssertEqual(c.layers.filter(\.isLive).map(\.kind), [.solo])
        XCTAssertTrue(c.patternLabel.hasPrefix("1 of 16 · (1,2) · A2, 108 Hz"))

        c.goPattern(3)
        clock.t += 3
        x = tail(c.audio.renderOffline(seconds: 4).left)
        XCTAssertEqual(Spectrum.peaks(in: x, sampleRate: sr, count: 1).first?.hz ?? 0, c.s.degFreq(3), accuracy: 0.5, "then pattern 4 alone")
        var uniforms = [Float](repeating: 0, count: 160)
        c.fillFrame(t: clock.t, dt: 0.016, width: 1206, height: 2622, centerUp: 0, into: &uniforms)
        XCTAssertEqual(Int(uniforms[15]), 1, "one pattern on the plate")
        XCTAssertEqual([uniforms[16], uniforms[17], uniforms[18]], [1, 4, -1], "and it is mode (1,4)")

        c.goPattern(-1)
        XCTAssertEqual(c.pattern, 15, "stepping back from the first pattern wraps to the last")
        c.goPattern(16)
        XCTAssertEqual(c.pattern, 0)

        c.setMode(.voices, autoStart: false)
        clock.t += 3
        x = tail(c.audio.renderOffline(seconds: 5).left)
        for i in 0..<4 { XCTAssertTrue(hasTone(c.voiceFreq(i), in: x), "back in Music mode, voice \(i) plays again") }
    }

    // MARK: Primes mode

    func testPrimesModeStrikesAtThePrimes() {
        let clock = Clock()
        let c = makeConductor(clock: clock)
        c.usePreset(Preset.all.first { $0.id == "primes" }!)
        XCTAssertEqual(c.mode, .primes)
        XCTAssertTrue(c.running)
        XCTAssertEqual(c.s.zeros, 1000)
        // Twenty seconds of counting at 0.9 a second: from 1.5 to 19.5.
        var uniforms = [Float](repeating: 0, count: 160)
        var flashes = 0
        for step in 0..<200 {
            clock.t += 0.1
            c.tick(at: clock.t)
            if step % 2 == 0 { c.fillFrame(t: clock.t, dt: 0.1, width: 1206, height: 2622, centerUp: 0, into: &uniforms) }
            flashes = max(flashes, c.layers.filter { if case .hit = $0.kind { true } else { false } }.count)
        }
        XCTAssertEqual(c.primes.x, 19.5, accuracy: 0.01)
        XCTAssertEqual(c.primes.found, [2, 3, 4, 5, 7, 8, 9, 11, 13, 16, 17, 19], "every prime and prime power up to 19.5, and nothing else")
        XCTAssertEqual(c.primes.peaks, 12)
        XCTAssertEqual(c.primes.onTarget, 12)
        XCTAssertGreaterThan(flashes, 1, "each strike lights a pattern")
        // The text is brought up to date four times a second, so it may be a tick behind the count.
        XCTAssertTrue(c.primesLive.hasPrefix("Now at 19."), c.primesLive)
        XCTAssertTrue(c.primesLive.hasSuffix("Last peak: 19, a prime. 12 peaks so far, 12 on primes or their powers."), c.primesLive)
        XCTAssertTrue(c.primesSummary.contains("1,000 Riemann zeros"))

        // The strikes can be heard: the 12th rang the 12th zero note, a moment ago.
        let out = c.audio.renderOffline(seconds: 1)
        XCTAssertTrue(hasTone(c.s.zeroFreq(11), in: Array(out.left.prefix(32768))), "the latest strike is ringing at \(c.s.zeroFreq(11)) Hz")

        // Fewer zeros: the count starts again with a blurrier wave.
        c.set(\.zeros, to: 10)
        XCTAssertEqual(c.primes.x, Primes.x0)
        XCTAssertEqual(c.primes.wave?.zeroCount, 10)
        XCTAssertTrue(c.primes.found.isEmpty)

        // At 100 the count rests for five seconds and starts over.
        c.set(\.pace, to: 2)
        for _ in 0..<700 { clock.t += 0.1; c.tick(at: clock.t) }
        XCTAssertLessThan(c.primes.x, 60, "it has been round once and is counting again")

        c.stop()
        XCTAssertEqual(c.primesLive, "Stopped. Tap Start to carry on counting.")
    }

    // MARK: Play-along keys

    func testHoldingNotesWithTheVoicesStopped() {
        let clock = Clock()
        let c = makeConductor(clock: clock)
        c.set(\.reverb, to: 0)
        XCTAssertFalse(c.running)
        c.toggleKey(0)
        XCTAssertEqual(c.heldKeys, [0])
        XCTAssertFalse(c.running, "holding a note does not start the voices")
        XCTAssertTrue(c.started)
        var x = tail(c.audio.renderOffline(seconds: 3).left)
        XCTAssertEqual(Spectrum.peaks(in: x, sampleRate: sr, count: 1).first?.hz ?? 0, c.keyFreq(0), accuracy: 0.8, "key 1 is the fifth step of the scale")
        XCTAssertEqual(c.keyFreq(0), c.s.degFreq(4))

        c.toggleKey(0)
        XCTAssertTrue(c.heldKeys.isEmpty)
        clock.t += 3
        x = Array(c.audio.renderOffline(seconds: 4).left.suffix(4800))
        XCTAssertLessThan(Spectrum.peak(x), 1e-5, "tapping again lets it fade")
    }

    func testUpToFourHeldNotesOnTopOfTheVoices() {
        let clock = Clock()
        let c = makeConductor(clock: clock)
        c.start()
        for k in 0..<5 { c.toggleKey(k) }
        XCTAssertEqual(c.heldKeys, [1, 2, 3, 4], "the fifth note takes the place of the first")
        XCTAssertEqual(c.layers.filter(\.isLive).count, 8, "four voices and four held notes")
        let x = tail(c.audio.renderOffline(seconds: 5).left)
        XCTAssertTrue(hasTone(c.keyFreq(4), in: x))
        var uniforms = [Float](repeating: 0, count: 160)
        clock.t += 5
        c.fillFrame(t: clock.t, dt: 0.016, width: 1206, height: 2622, centerUp: 0, into: &uniforms)
        XCTAssertEqual(Int(uniforms[15]), 8, "all eight draw their patterns")
        c.stop()
        XCTAssertTrue(c.heldKeys.isEmpty, "Stop lets go of everything")
    }

    // MARK: Share links

    func testASharedSetupOpensTheSameSetup() {
        let clock = Clock()
        let first = makeConductor(clock: clock)
        first.usePreset(Preset.all.first { $0.id == "blues" }!)
        first.toggleVoice(3)
        first.set(\.binaural, to: true)
        first.setMode(.explore, autoStart: false)
        first.goPattern(9)
        let link = first.shareURL.absoluteString
        XCTAssertTrue(link.hasPrefix("https://cryptix-security.github.io/fun-nodal-standing-wave/#"))

        let second = makeConductor(clock: clock)
        second.set(\.volume, to: 0.4)
        XCTAssertTrue(second.open(link: link))
        XCTAssertEqual(second.mode, .explore)
        XCTAssertEqual(second.pattern, 9)
        XCTAssertEqual(second.s.plate, .m8)
        XCTAssertEqual(second.s.colors.map { $0.lowercased() }, first.s.colors.map { $0.lowercased() })
        XCTAssertEqual(second.s.voices, [true, true, true, false])
        XCTAssertTrue(second.s.binaural)
        XCTAssertEqual(second.s.volume, 0.4, "the listener's own volume is kept")
        XCTAssertEqual(second.shareURL, first.shareURL)

        XCTAssertFalse(second.open(link: "not a link"))
        XCTAssertEqual(second.mode, .explore, "a bad link changes nothing")
    }

    func testSettingsPersistBetweenLaunches() {
        let suite = "nodal-glass-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let clock = Clock()
        let first = makeConductor(clock: clock, store: SettingsStore(defaults: defaults))
        first.set(\.scale, to: .lydian)
        first.set(\.zoom, to: 1.75)
        first.set(\.binaural, to: true)
        first.setColor(2, hex: "#123ABC")
        first.toggleVoice(3)
        first.saveNow()

        let second = makeConductor(clock: clock, store: SettingsStore(defaults: defaults))
        XCTAssertEqual(second.s.scale, .lydian)
        XCTAssertEqual(second.s.zoom, 1.75)
        XCTAssertTrue(second.s.binaural)
        XCTAssertEqual(second.s.colors[2], "#123ABC")
        XCTAssertEqual(second.s.voices, [true, true, true, false])
        XCTAssertEqual(second.s, first.s)
    }
}
