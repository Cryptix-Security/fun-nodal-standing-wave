import Foundation

/// Pitch: which frequency each scale step sounds at. Ported from the web app's `baseFreq`, `degFreq` and `noteName`.
extension Settings {
    /// Semitones from A to the key note, folded into -6...5.
    private var shift: Int { ((root - 9 + 18) % 12) - 6 }

    var referenceA: Double { tuning == .a432 ? 432 : 440 }

    /// Frequency of the lowest scale step: the key note, in the drone's octave.
    var baseFreq: Double {
        if tuning == .freq {
            var b = freq
            while b >= 180 { b /= 2 }
            while b < 90 { b *= 2 }
            return b
        }
        return referenceA * pow(2, Double(45 + shift - 69) / 12)
    }

    /// Frequency of scale step `k` (0...15).
    func degFreq(_ k: Int) -> Double {
        let b = baseFreq
        if let ratios = scale.ratios { return b * ratios[k] }
        let steps = scale.steps!
        let iv = steps[k % steps.count]
        let ratio = intonation == .just ? Tables.just[iv] : pow(2, Double(iv) / 12)
        return b * ratio * pow(2, Double(k / steps.count))
    }

    /// Frequency of note `k` when the notes are spaced like the Riemann zeros, whatever the scale. Primes mode uses these.
    func zeroFreq(_ k: Int) -> Double { baseFreq * Tables.zeros[k] / Tables.zeros[0] }

    /// The binaural pair: the key note an octave above the drone in the left ear, and that plus the beat rate in the right.
    var binauralFreqs: (left: Double, right: Double) {
        let c = baseFreq * 2
        return (c, c + beat)
    }

    /// Note name with octave, plus how many cents off it is when that is 3 or more.
    func noteName(_ f: Double, cents: Bool = true) -> String {
        let ref = tuning == .freq ? 440 : referenceA
        let mf = 69 + 12 * log2(f / ref)
        let r = Int(Fmt.jsRound(mf))
        let c = Int(Fmt.jsRound((mf - Double(r)) * 100))
        var s = Tables.noteNames[((r % 12) + 12) % 12] + String(Int((Double(r) / 12).rounded(.down)) - 1)
        if cents && abs(c) >= 3 { s += (c > 0 ? " +" : " −") + String(abs(c)) + "¢" }
        return s
    }
}

/// Number formatting shared by the controls and the readout.
enum Fmt {
    /// JavaScript's `Math.round`: halves go up.
    static func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

    /// A frequency as a whole number when it is one, otherwise to one decimal place.
    static func hzNum(_ f: Double) -> String {
        let r = jsRound(f)
        return abs(f - r) < 0.05 ? String(Int(r)) : String(format: "%.1f", f)
    }

    static func hz(_ f: Double) -> String { hzNum(f) + " Hz" }

    static func percent(_ v: Double) -> String { String(Int(jsRound(v * 100))) + "%" }
}
