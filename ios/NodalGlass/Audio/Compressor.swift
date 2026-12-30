import Foundation

/// A gentle safety compressor on the music, after the web app's DynamicsCompressorNode
/// (threshold -18 dB, knee 30 dB, ratio 3, attack 20 ms, release 400 ms).
///
/// The level curve and the make-up gain follow the browser's own formula, so loudness matches the web app.
/// The timing is a plain attack and release, simpler than the browser's adaptive release.
struct Compressor {
    private let linearThreshold: Float
    private let kneeThreshold: Float
    private let kneeThresholdDb: Float
    private let yKneeThresholdDb: Float
    private let k: Float
    private let slope: Float
    private let attackCoef: Float
    private let releaseCoef: Float
    /// Fixed gain applied after compression, as the browser does.
    let makeup: Float
    private var gain: Float = 1

    init(sampleRate: Double, thresholdDb: Float = -18, kneeDb: Float = 30, ratio: Float = 3, attack: Double = 0.02, release: Double = 0.4) {
        let lt = Self.lin(thresholdDb)
        linearThreshold = lt
        kneeThresholdDb = thresholdDb + kneeDb
        kneeThreshold = Self.lin(thresholdDb + kneeDb)
        slope = 1 / ratio

        // Find the knee sharpness that makes the curve leave the knee at the wanted slope.
        func kneeCurve(_ x: Float, _ k: Float) -> Float { x < lt ? x : lt + (1 - exp(-k * (x - lt))) / k }
        func slopeAt(_ x: Float, _ k: Float) -> Float {
            if x < lt { return 1 }
            let x2 = x * 1.001
            return (Self.db(kneeCurve(x2, k)) - Self.db(kneeCurve(x, k))) / (Self.db(x2) - Self.db(x))
        }
        var minK: Float = 0.1, maxK: Float = 10000, kk: Float = 5
        for _ in 0..<15 {
            if slopeAt(kneeThreshold, kk) < slope { maxK = kk } else { minK = kk }
            kk = (minK * maxK).squareRoot()
        }
        k = kk
        yKneeThresholdDb = Self.db(kneeCurve(kneeThreshold, kk))

        attackCoef = Float(1 - exp(-1 / (sampleRate * attack)))
        releaseCoef = Float(1 - exp(-1 / (sampleRate * release)))

        // Make-up gain: part of the way back to full scale.
        let fullRange = 1 < kneeThreshold ? kneeCurve(1, kk)
            : Self.lin(yKneeThresholdDb + slope * (0 - kneeThresholdDb))
        makeup = pow(1 / fullRange, 0.6)
    }

    private static func lin(_ db: Float) -> Float { pow(10, db / 20) }
    private static func db(_ x: Float) -> Float { 20 * log10(x) }

    /// The level that an input level `x` (linear, at or above the threshold) comes out at.
    @inline(__always)
    func saturate(_ x: Float) -> Float {
        if x < kneeThreshold { return linearThreshold + (1 - exp(-k * (x - linearThreshold))) / k }
        return Self.lin(yKneeThresholdDb + slope * (Self.db(x) - kneeThresholdDb))
    }

    mutating func reset() { gain = 1 }

    mutating func process(_ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>, _ n: Int) {
        var g = gain
        for i in 0..<n {
            let x = max(abs(l[i]), abs(r[i]))
            let target: Float = x > linearThreshold ? saturate(x) / x : 1
            g += (target - g) * (target < g ? attackCoef : releaseCoef)
            let m = g * makeup
            l[i] *= m
            r[i] *= m
        }
        gain = g
    }
}
