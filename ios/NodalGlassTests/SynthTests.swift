import XCTest
@testable import NodalGlass

/// Listens to the synth with numbers instead of ears: renders sound into memory and measures
/// which frequencies are in it and how loud they are.
final class SynthTests: XCTestCase {
    private let sr = 48000.0

    private func render(_ core: SynthCore, seconds: Double) -> (left: [Float], right: [Float]) {
        let n = Int(seconds * sr)
        var l = [Float](repeating: 0, count: n), r = [Float](repeating: 0, count: n)
        // Odd-sized requests, as the phone makes, to exercise the block handling.
        var done = 0
        while done < n {
            let m = min(471, n - done)
            l.withUnsafeMutableBufferPointer { lp in
                r.withUnsafeMutableBufferPointer { rp in
                    core.render(frames: m, left: lp.baseAddress! + done, right: rp.baseAddress! + done)
                }
            }
            done += m
        }
        return (l, r)
    }

    private func tail(_ x: [Float], _ n: Int = 32768) -> [Float] { Array(x.suffix(n)) }

    private func makeCore(timbre: TimbreID = .sine, wet: Double = 0, dry: Double = 1, master: Double = 1) -> SynthCore {
        let core = SynthCore(sampleRate: sr)
        core.setMix(master: master, wet: wet, dry: dry, binBus: master, lowpass: timbre.lowpass, timbre: timbre.index)
        return core
    }

    func testAStruckNoteRingsAndDiesAway() {
        let core = makeCore()
        core.strike(freq: 440, gain: 0.1, ring: 2.8)
        let out = render(core, seconds: 3.2)
        let makeup = Double(Compressor(sampleRate: sr).makeup)
        // It reaches its peak within a few hundredths of a second...
        let attack = Array(out.left[0..<Int(0.05 * sr)])
        XCTAssertEqual(Double(Spectrum.peak(attack)), 0.1 * makeup, accuracy: 0.1 * makeup * 0.08)
        // ...at the right pitch...
        let early = Array(out.left[Int(0.05 * sr)..<Int(0.05 * sr) + 16384])
        XCTAssertEqual(Spectrum.peaks(in: early, sampleRate: sr, count: 1).first?.hz ?? 0, 440, accuracy: 2)
        // ...then falls away steadily: a thousandth of its peak by the end of the ring, so about a thirtieth halfway.
        let middle = Array(out.left[Int(1.4 * sr)..<Int(1.45 * sr)])
        XCTAssertEqual(Double(Spectrum.peak(middle)), 0.1 * makeup * pow(0.0001 / 0.1, 1.388 / 2.788), accuracy: 0.001)
        XCTAssertLessThan(Spectrum.peak(Array(out.left.suffix(Int(0.3 * sr)))), 1e-6, "silent once it has rung out")
        XCTAssertEqual(core.activeVoiceCount, 0, "and its slot is free again")
    }

    func testTheMasterFadeSilencesEverythingAndBringsItBack() {
        let core = makeCore()
        core.noteOn(id: 1, freq: 220, gain: 0.1, fadeIn: 0.05)
        core.binauralOn(left: 300, right: 310, gain: 0.05, fadeIn: 0.05)
        _ = render(core, seconds: 0.5)
        let full = Spectrum.rms(tail(render(core, seconds: 0.5).left, 8192))
        core.setFade(to: 0, over: 1)
        let fading = render(core, seconds: 1.2)
        let halfway = Spectrum.rms(Array(fading.left[Int(0.45 * sr)..<Int(0.55 * sr)]))
        XCTAssertEqual(Double(halfway), Double(full) * 0.5, accuracy: Double(full) * 0.06, "halfway through, half as loud")
        XCTAssertEqual(Spectrum.peak(tail(fading.left, 4800)), 0, "music and binaural beat are both silent")
        XCTAssertEqual(Spectrum.peak(tail(fading.right, 4800)), 0)
        core.setFade(to: 1, over: 0.5)
        let back = Spectrum.rms(tail(render(core, seconds: 1).left, 8192))
        XCTAssertEqual(Double(back), Double(full), accuracy: Double(full) * 0.02)
    }

    func testANoteSoundsAtItsFrequencyAndLevel() {
        let core = makeCore()
        core.noteOn(id: 1, freq: 220, gain: 0.1, fadeIn: 0.05)
        let out = render(core, seconds: 1.5)
        let top = Spectrum.peaks(in: tail(out.left), sampleRate: sr, count: 1)
        XCTAssertEqual(top.first?.hz ?? 0, 220, accuracy: 0.3)
        // Below the compressor's threshold the only gain is its fixed make-up gain.
        let expected = 0.1 * Double(Compressor(sampleRate: sr).makeup)
        XCTAssertEqual(Spectrum.amplitude(of: 220, in: tail(out.left), sampleRate: sr), expected, accuracy: expected * 0.02)
        XCTAssertEqual(out.left, out.right, "with no reverb the music is the same in both ears")
    }

    func testCompressorMakeupMatchesTheBrowsersFormula() {
        // Threshold -18 dB, knee 30 dB, ratio 3 gives a make-up gain a little under 1 dB.
        let makeup = Double(Compressor(sampleRate: sr).makeup)
        XCTAssertEqual(20 * log10(makeup), 0.9, accuracy: 0.25)
    }

    func testReleasedNoteFadesToSilenceAndFreesItsSlot() {
        let core = makeCore()
        core.noteOn(id: 7, freq: 330, gain: 0.08, fadeIn: 0.05)
        _ = render(core, seconds: 0.5)
        XCTAssertEqual(core.activeVoiceCount, 1)
        core.noteOff(id: 7, fade: 0.5)
        let out = render(core, seconds: 1.0)
        XCTAssertEqual(core.activeVoiceCount, 0)
        XCTAssertLessThan(Spectrum.peak(Array(out.left.suffix(4800))), 1e-5)
    }

    func testTonesHaveTheirHarmonicRecipes() {
        for timbre in TimbreID.allCases {
            let core = makeCore(timbre: timbre)
            core.noteOn(id: 1, freq: 110, gain: 0.05, fadeIn: 0.05)
            let x = tail(render(core, seconds: 1.5).left)
            let fundamental = Spectrum.amplitude(of: 110, in: x, sampleRate: sr)
            XCTAssertGreaterThan(fundamental, 0.01)
            for (k, h) in timbre.harmonics.enumerated() where k >= 2 {
                let measured = Spectrum.amplitude(of: 110 * Double(k), in: x, sampleRate: sr) / fundamental
                // The low-pass takes a little off the upper harmonics of the darker tones, so allow for that.
                let f = 110 * Double(k), rolloff = 1 / (1 + pow(f / timbre.lowpass, 4)).squareRoot()
                XCTAssertEqual(measured, h * rolloff, accuracy: 0.02, "\(timbre.label), harmonic \(k)")
            }
        }
    }

    func testFrequencyGlide() {
        let core = makeCore()
        core.noteOn(id: 1, freq: 220, gain: 0.1, fadeIn: 0.05)
        _ = render(core, seconds: 0.3)
        core.setFreq(id: 1, freq: 330, glide: 0.5)
        let out = render(core, seconds: 1.5)
        XCTAssertEqual(Spectrum.peaks(in: tail(out.left), sampleRate: sr, count: 1).first?.hz ?? 0, 330, accuracy: 0.3)
    }

    func testBinauralPairKeepsOneToneInEachEar() {
        // Reverb on, to show the pair does not pass through it: reverb would spread each tone to both ears.
        let core = makeCore(wet: 0.9, dry: 0.6, master: 0.8)
        core.binauralOn(left: 216, right: 226, gain: 0.048, fadeIn: 0.05)
        // A long stretch, so the measurement can tell two tones 10 Hz apart cleanly from each other.
        let out = render(core, seconds: 3.5)
        let l = tail(out.left, 131072), r = tail(out.right, 131072)
        let expected = 0.048 * 0.8
        XCTAssertEqual(Spectrum.amplitude(of: 216, in: l, sampleRate: sr), expected, accuracy: expected * 0.02)
        XCTAssertEqual(Spectrum.amplitude(of: 226, in: r, sampleRate: sr), expected, accuracy: expected * 0.02)
        XCTAssertLessThan(Spectrum.amplitude(of: 226, in: l, sampleRate: sr), 1e-5, "the right ear's tone must not leak into the left")
        XCTAssertLessThan(Spectrum.amplitude(of: 216, in: r, sampleRate: sr), 1e-5, "the left ear's tone must not leak into the right")

        core.binauralSet(left: 216, right: 220, gain: 0.048, glide: 0.05)
        let moved = render(core, seconds: 1.5)
        XCTAssertEqual(Spectrum.peaks(in: tail(moved.right), sampleRate: sr, count: 1).first?.hz ?? 0, 220, accuracy: 0.3)

        core.binauralOff(fade: 0.3)
        let off = render(core, seconds: 0.6)
        XCTAssertLessThan(Spectrum.peak(Array(off.left.suffix(4800))), 1e-6)
    }

    func testReverbRingsOnAfterTheNoteAndThenDies() {
        let core = makeCore(wet: 0.9, dry: 0)
        core.noteOn(id: 1, freq: 220, gain: 0.1, fadeIn: 0.05)
        let during = render(core, seconds: 1.5)
        XCTAssertGreaterThan(Spectrum.rms(tail(during.left)), 0.002, "the reverb alone carries the note")
        XCTAssertNotEqual(tail(during.left), tail(during.right), "the reverb is different in each ear")
        core.noteOff(id: 1, fade: 0.05)
        let after = render(core, seconds: 6)
        let early = Array(after.left[Int(0.5 * sr)..<Int(1.0 * sr)])
        XCTAssertGreaterThan(Spectrum.rms(early), 1e-4, "still ringing half a second after the note ended")
        XCTAssertLessThan(Spectrum.peak(Array(after.left.suffix(Int(0.5 * sr)))), 1e-5, "silent once the 4.2 second echo has passed")
    }

    func testConvolverReproducesItsImpulseResponse() {
        // Play a single click through a reverb and you should get the echo itself back, one block late.
        var seed: UInt64 = 42
        func random() -> Float {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float(seed >> 40) / Float(1 << 24) * 2 - 1
        }
        let irL = (0..<300).map { _ in random() }, irR = (0..<300).map { _ in random() }
        let block = 64
        let conv = Convolver(left: irL, right: irR, block: block)
        var input = [Float](repeating: 0, count: 600)
        input[0] = 1
        input[10] = 0.5
        var outL = [Float](repeating: 0, count: 600), outR = [Float](repeating: 0, count: 600)
        var done = 0
        while done < 600 {
            let m = min(50, 600 - done)
            input.withUnsafeBufferPointer { ip in
                outL.withUnsafeMutableBufferPointer { lp in
                    outR.withUnsafeMutableBufferPointer { rp in
                        conv.process(ip.baseAddress! + done, m, lp.baseAddress! + done, rp.baseAddress! + done)
                    }
                }
            }
            done += m
        }
        for i in 0..<(600 - block) {
            let wantL = (i < 300 ? irL[i] : 0) + (i >= 10 && i - 10 < 300 ? 0.5 * irL[i - 10] : 0)
            let wantR = (i < 300 ? irR[i] : 0) + (i >= 10 && i - 10 < 300 ? 0.5 * irR[i - 10] : 0)
            XCTAssertEqual(outL[i + block], wantL, accuracy: 1e-4, "left, sample \(i)")
            XCTAssertEqual(outR[i + block], wantR, accuracy: 1e-4, "right, sample \(i)")
        }
    }
}
