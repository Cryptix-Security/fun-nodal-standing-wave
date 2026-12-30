#if DEBUG
import Accelerate
import AVFoundation

/// Measuring tools for checking the sound without ears: level, and the strongest frequencies.
/// Used by the tests and by the debug probe. Not part of release builds.
enum Spectrum {
    static func rms(_ x: [Float]) -> Float {
        var v: Float = 0
        vDSP_rmsqv(x, 1, &v, vDSP_Length(x.count))
        return v
    }

    static func peak(_ x: [Float]) -> Float {
        var v: Float = 0
        vDSP_maxmgv(x, 1, &v, vDSP_Length(x.count))
        return v
    }

    /// Amplitude of the sine at exactly `freq` Hz within `x` (Hann window, corrected for its gain).
    static func amplitude(of freq: Double, in x: [Float], sampleRate: Double) -> Double {
        let n = x.count
        var re = 0.0, im = 0.0, wsum = 0.0
        let w = 2 * Double.pi * freq / sampleRate
        for i in 0..<n {
            let win = 0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(n - 1))
            re += Double(x[i]) * win * cos(w * Double(i))
            im -= Double(x[i]) * win * sin(w * Double(i))
            wsum += win
        }
        return 2 * (re * re + im * im).squareRoot() / wsum
    }

    /// The strongest frequencies in `x`, loudest first, as (Hz, amplitude).
    static func peaks(in x: [Float], sampleRate: Double, count: Int, minHz: Double = 30, maxHz: Double = 6000) -> [(hz: Double, amplitude: Double)] {
        let log2n = vDSP_Length(Int(log2(Double(x.count))))
        let n = 1 << Int(log2n), half = n / 2
        guard n >= 1024, let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return [] }
        defer { vDSP_destroy_fftsetup(setup) }
        var window = [Float](repeating: 0, count: n)
        vDSP_hann_window(&window, vDSP_Length(n), Int32(vDSP_HANN_DENORM))
        var windowed = [Float](repeating: 0, count: n)
        vDSP_vmul(x, 1, window, 1, &windowed, 1, vDSP_Length(n))
        var re = [Float](repeating: 0, count: half), im = [Float](repeating: 0, count: half)
        var mags = [Float](repeating: 0, count: half)
        re.withUnsafeMutableBufferPointer { rp in
            im.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                windowed.withUnsafeBufferPointer { wp in
                    wp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) { vDSP_ctoz($0, 2, &split, 1, vDSP_Length(half)) }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))
                vDSP_zvabs(&split, 1, &mags, 1, vDSP_Length(half))
            }
        }
        // zrip doubles the transform, and a Hann window halves a sine's peak: amplitude = |X| / (n / 2).
        let scale = 1 / Double(half)
        let binHz = sampleRate / Double(n)
        var found: [(hz: Double, amplitude: Double)] = []
        let lo = max(2, Int(minHz / binHz)), hi = min(half - 2, Int(maxHz / binHz))
        guard lo < hi else { return [] }
        for i in lo...hi where mags[i] > mags[i - 1] && mags[i] >= mags[i + 1] {
            let a = Double(mags[i - 1]), b = Double(mags[i]), c = Double(mags[i + 1])
            let den = a - 2 * b + c
            let off = den < 0 ? 0.5 * (a - c) / den : 0
            found.append(((Double(i) + off) * binHz, b * scale))
        }
        return Array(found.sorted { $0.amplitude > $1.amplitude }.prefix(count))
    }
}

/// Debug probe: launch with the environment variable `NODAL_AUDIO_PROBE=1` and the app prints, about once
/// a second, the level and strongest frequencies of what the live engine is actually sending to the output.
final class AudioProbe {
    private var left: [Float] = []
    private var right: [Float] = []
    private let window = 32768

    static var isRequested: Bool { ProcessInfo.processInfo.environment["NODAL_AUDIO_PROBE"] == "1" }

    func attach(to engine: AudioEngine) {
        engine.installOutputTap(bufferSize: 8192) { [weak self] buffer, _ in
            guard let self, let data = buffer.floatChannelData else { return }
            let n = Int(buffer.frameLength), sr = buffer.format.sampleRate
            self.left.append(contentsOf: UnsafeBufferPointer(start: data[0], count: n))
            self.right.append(contentsOf: UnsafeBufferPointer(start: data[buffer.format.channelCount > 1 ? 1 : 0], count: n))
            guard self.left.count >= self.window else { return }
            let l = Array(self.left.prefix(self.window)), r = Array(self.right.prefix(self.window))
            self.left.removeAll(keepingCapacity: true); self.right.removeAll(keepingCapacity: true)
            func describe(_ x: [Float]) -> String {
                let top = Spectrum.peaks(in: x, sampleRate: sr, count: 6)
                    .filter { $0.amplitude > 0.0005 }
                    .map { String(format: "%.1fHz@%.4f", $0.hz, $0.amplitude) }
                    .joined(separator: " ")
                return String(format: "rms=%.5f peak=%.5f top=[%@]", Spectrum.rms(x), Spectrum.peak(x), top)
            }
            print("AUDIOPROBE sr=\(Int(sr)) L \(describe(l)) | R \(describe(r))")
        }
    }
}
#endif
