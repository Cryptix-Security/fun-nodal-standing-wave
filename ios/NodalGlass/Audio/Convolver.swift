import Accelerate
import Foundation

/// The reverb: the web app's room sound, made the same way. A 4.2 second burst of darkening, fading
/// noise is the room's echo, and every sound is smeared through it.
///
/// One sound in, left and right out. The work is done a block at a time with FFTs, so the reverb
/// starts one block (about 21 ms) late, which is not audible as a delay on a reverb.
/// `process` is safe to call from the audio thread: it allocates nothing and takes no locks.
final class Convolver {
    /// Samples per block.
    let block: Int
    private let partitions: Int
    private let log2n: vDSP_Length
    private let fft: FFTSetup

    // Echo spectra, per channel and partition: [channel][partition][block] for real and imaginary parts.
    private let hRe: UnsafeMutablePointer<Float>
    private let hIm: UnsafeMutablePointer<Float>
    // Spectra of the most recent input blocks, newest at `head`.
    private let xRe: UnsafeMutablePointer<Float>
    private let xIm: UnsafeMutablePointer<Float>
    private var head = 0

    private let accRe: UnsafeMutablePointer<Float>
    private let accIm: UnsafeMutablePointer<Float>
    private let time: UnsafeMutablePointer<Float>
    private let prev: UnsafeMutablePointer<Float>
    private let cur: UnsafeMutablePointer<Float>
    private let outL: UnsafeMutablePointer<Float>
    private let outR: UnsafeMutablePointer<Float>
    private var pos = 0
    private var quietBlocks: Int

    /// The web app's impulse response: noise through a low-pass that closes over time, under a fading envelope.
    static func makeImpulse(sampleRate: Double, seed: UInt64) -> [Float] {
        let len = Int(sampleRate * 4.2)
        var state = seed
        func random() -> Double {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            z ^= z >> 31
            return Double(z >> 11) / Double(1 << 53)
        }
        var d = [Float](repeating: 0, count: len)
        var lp = 0.0
        for i in 0..<len {
            let t = Double(i) / Double(len), a = 0.55 - 0.45 * t
            lp += ((random() * 2 - 1) - lp) * a
            d[i] = Float(lp * pow(1 - t, 2.4))
        }
        return d
    }

    /// The loudness scale browsers apply to a reverb's impulse response.
    static func normalizationScale(left: [Float], right: [Float], sampleRate: Double) -> Float {
        var sum: Float = 0, part: Float = 0
        vDSP_svesq(left, 1, &part, vDSP_Length(left.count)); sum += part
        vDSP_svesq(right, 1, &part, vDSP_Length(right.count)); sum += part
        var power = (sum / Float(left.count + right.count)).squareRoot()
        if !power.isFinite || power < 0.000125 { power = 0.000125 }
        return 1 / power * pow(10, -58 * 0.05) * Float(44100 / sampleRate)
    }

    convenience init(sampleRate: Double, block: Int = 1024) {
        let l = Self.makeImpulse(sampleRate: sampleRate, seed: 0x6E6F64616C)
        let r = Self.makeImpulse(sampleRate: sampleRate, seed: 0x676C617373)
        let scale = Self.normalizationScale(left: l, right: r, sampleRate: sampleRate)
        self.init(left: l.map { $0 * scale }, right: r.map { $0 * scale }, block: block)
    }

    init(left: [Float], right: [Float], block: Int = 1024) {
        precondition(left.count == right.count && block > 0 && block & (block - 1) == 0)
        self.block = block
        partitions = max(1, (left.count + block - 1) / block)
        log2n = vDSP_Length((2 * block).trailingZeroBitCount)
        fft = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
        quietBlocks = partitions + 1

        func floats(_ n: Int) -> UnsafeMutablePointer<Float> {
            let p = UnsafeMutablePointer<Float>.allocate(capacity: n)
            p.initialize(repeating: 0, count: n)
            return p
        }
        hRe = floats(2 * partitions * block); hIm = floats(2 * partitions * block)
        xRe = floats(partitions * block); xIm = floats(partitions * block)
        accRe = floats(block); accIm = floats(block)
        time = floats(2 * block); prev = floats(block); cur = floats(block)
        outL = floats(block); outR = floats(block)

        // vDSP's transforms come back scaled. Measure the round-trip scale once, and fold the correction into the echo.
        time[0] = 1
        forward(time, accRe, accIm)
        inverse(accRe, accIm, time)
        let roundTrip = time[0]
        let correction = 1 / (2 * roundTrip)
        vDSP_vclr(time, 1, vDSP_Length(2 * block))

        for (ch, ir) in [left, right].enumerated() {
            for p in 0..<partitions {
                vDSP_vclr(time, 1, vDSP_Length(2 * block))
                let start = p * block, n = min(block, ir.count - start)
                for i in 0..<n { time[i] = ir[start + i] * correction }
                let o = (ch * partitions + p) * block
                forward(time, hRe + o, hIm + o)
            }
        }
        vDSP_vclr(time, 1, vDSP_Length(2 * block))
        vDSP_vclr(accRe, 1, vDSP_Length(block)); vDSP_vclr(accIm, 1, vDSP_Length(block))
    }

    deinit {
        vDSP_destroy_fftsetup(fft)
        for p in [hRe, hIm, xRe, xIm, accRe, accIm, time, prev, cur, outL, outR] { p.deallocate() }
    }

    func reset() {
        vDSP_vclr(xRe, 1, vDSP_Length(partitions * block)); vDSP_vclr(xIm, 1, vDSP_Length(partitions * block))
        for p in [prev, cur, outL, outR] { vDSP_vclr(p, 1, vDSP_Length(block)) }
        head = 0; pos = 0; quietBlocks = partitions + 1
    }

    /// Takes `n` input samples and gives back `n` reverberated samples per ear, one block behind the input.
    func process(_ input: UnsafePointer<Float>, _ n: Int, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>) {
        var i = 0
        while i < n {
            let m = min(n - i, block - pos)
            memcpy(cur + pos, input + i, m * MemoryLayout<Float>.size)
            memcpy(left + i, outL + pos, m * MemoryLayout<Float>.size)
            memcpy(right + i, outR + pos, m * MemoryLayout<Float>.size)
            pos += m; i += m
            if pos == block { computeBlock(); pos = 0 }
        }
    }

    private func forward(_ src: UnsafePointer<Float>, _ re: UnsafeMutablePointer<Float>, _ im: UnsafeMutablePointer<Float>) {
        var split = DSPSplitComplex(realp: re, imagp: im)
        src.withMemoryRebound(to: DSPComplex.self, capacity: block) { vDSP_ctoz($0, 2, &split, 1, vDSP_Length(block)) }
        vDSP_fft_zrip(fft, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))
    }

    private func inverse(_ re: UnsafeMutablePointer<Float>, _ im: UnsafeMutablePointer<Float>, _ dst: UnsafeMutablePointer<Float>) {
        var split = DSPSplitComplex(realp: re, imagp: im)
        vDSP_fft_zrip(fft, &split, 1, log2n, FFTDirection(kFFTDirection_Inverse))
        dst.withMemoryRebound(to: DSPComplex.self, capacity: block) { vDSP_ztoc(&split, 1, $0, 2, vDSP_Length(block)) }
    }

    private func computeBlock() {
        let n = vDSP_Length(block)
        var peak: Float = 0
        vDSP_maxmgv(cur, 1, &peak, n)
        quietBlocks = peak > 1e-9 ? 0 : min(quietBlocks + 1, partitions + 1)

        // The newest spectrum covers the previous block and this one.
        head = (head + 1) % partitions
        memcpy(time, prev, block * MemoryLayout<Float>.size)
        memcpy(time + block, cur, block * MemoryLayout<Float>.size)
        forward(time, xRe + head * block, xIm + head * block)
        memcpy(prev, cur, block * MemoryLayout<Float>.size)

        if quietBlocks > partitions {
            // Nothing has sounded for longer than the echo lasts, so the reverb is silent too.
            vDSP_vclr(outL, 1, n); vDSP_vclr(outR, 1, n)
            return
        }
        for ch in 0..<2 {
            vDSP_vclr(accRe, 1, n); vDSP_vclr(accIm, 1, n)
            for p in 0..<partitions {
                let xo = ((head - p + partitions) % partitions) * block
                let ho = (ch * partitions + p) * block
                // In vDSP's packed layout the first slot holds two real values (DC and the top frequency), not one complex value.
                accRe[0] += xRe[xo] * hRe[ho]
                accIm[0] += xIm[xo] * hIm[ho]
                var x = DSPSplitComplex(realp: xRe + xo + 1, imagp: xIm + xo + 1)
                var h = DSPSplitComplex(realp: hRe + ho + 1, imagp: hIm + ho + 1)
                var acc = DSPSplitComplex(realp: accRe + 1, imagp: accIm + 1)
                vDSP_zvma(&x, 1, &h, 1, &acc, 1, &acc, 1, n - 1)
            }
            inverse(accRe, accIm, time)
            // The first half of the result is wrapped-around overlap, so only the second half is kept.
            memcpy(ch == 0 ? outL : outR, time + block, block * MemoryLayout<Float>.size)
        }
    }
}
