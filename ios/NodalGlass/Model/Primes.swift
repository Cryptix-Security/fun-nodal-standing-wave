import Foundation

/// The mathematics of Primes mode: a sum of waves, one per Riemann zero, that peaks at the prime numbers.
/// A port of the web app's `rsZ`, `computeZeros` and `computeWave`.
enum Primes {
    /// The wave is sampled evenly in ln x from 1.5 to 100.5.
    static let x0 = 1.5, x1 = 100.5
    static let samples = 6400
    static let u0 = log(x0)
    static let du = (log(x1) - u0) / Double(samples - 1)
    /// A peak counts when it stands this far clear of the dips on both sides.
    static let prominence: Float = 0.13

    /// The Riemann-Siegel Z function: real on the critical line, and it changes sign at each zero.
    static func rsZ(_ t: Double) -> Double {
        let th = t / 2 * log(t / (2 * .pi)) - t / 2 - .pi / 8 + 1 / (48 * t)
        let a = (t / (2 * .pi)).squareRoot(), n = Int(a), p = a - Double(n)
        var s = 0.0
        if n >= 1 { for k in 1...n { s += cos(th - t * log(Double(k))) / Double(k).squareRoot() } }
        let c = cos(2 * .pi * p)
        let r = abs(c) > 1e-6 ? cos(2 * .pi * (p * p - p - 1.0 / 16)) / c : 0.5
        return 2 * s + (n % 2 == 1 ? 1 : -1) * pow(2 * .pi / t, 0.25) * r
    }

    /// The heights of the first 1,000 zeros. The first 16 come from the table; the rest are found by watching Z change sign.
    static let zeros: [Double] = {
        var z = Tables.zeros
        z.reserveCapacity(1000)
        let h = 0.02
        var t = 68.0, f = rsZ(t)
        while z.count < 1000 && t < 1500 {
            let g = rsZ(t + h)
            if f * g < 0 {
                var a = t, b = t + h, fa = f
                for _ in 0..<40 {
                    let m = (a + b) / 2, fm = rsZ(m)
                    if fa * fm <= 0 { b = m } else { a = m; fa = fm }
                }
                z.append((a + b) / 2)
            }
            t += h; f = g
        }
        return z
    }()

    /// If `n` is a prime or a power of one, which prime and which power.
    static func primePower(_ n: Int) -> (p: Int, k: Int)? {
        guard n >= 2 else { return nil }
        var p = 2
        while p * p <= n {
            if n % p == 0 {
                var k = 0, m = n
                while m % p == 0 { m /= p; k += 1 }
                return m == 1 ? (p, k) : nil
            }
            p += 1
        }
        return (n, 1)
    }

    private static let superscripts = Array("⁰¹²³⁴⁵⁶⁷⁸⁹")

    /// "7, a prime", "8 = 2³, a power of the prime 2", or "6, which is not a prime or a prime power".
    static func numberLabel(_ n: Int) -> String {
        guard let q = primePower(n) else { return "\(n), which is not a prime or a prime power" }
        return q.k == 1 ? "\(n), a prime" : "\(n) = \(q.p)\(superscripts[q.k]), a power of the prime \(q.p)"
    }

    static func zerosWord(_ count: Int) -> String {
        count == 1 ? "one Riemann zero" : grouped(count) + " Riemann zeros"
    }

    /// 1000 as "1,000".
    static func grouped(_ n: Int) -> String {
        var s = String(n), out = ""
        while s.count > 3 { out = "," + s.suffix(3) + out; s.removeLast(3) }
        return s + out
    }

    struct Peak: Equatable {
        /// Where it is on the number line, and how far it stands clear.
        var x: Double
        var height: Float

        var nearest: Int { Int(x.rounded()) }
        /// Close enough to a whole number to count as landing on it.
        var isNearWhole: Bool { abs(x - Double(nearest)) <= 0.2 }
        var isOnPrimePower: Bool { isNearWhole && Primes.primePower(nearest) != nil }
    }

    /// The summed wave for a given number of zeros, and the peaks in it.
    struct Wave {
        let zeroCount: Int
        /// The wave at each sample. Scaled so it reads about 1 at a prime, 1/k at a k-th power of a prime, and about 0 elsewhere.
        let values: [Float]
        let peaks: [Peak]
        /// How many peaks land on a prime or prime power, how many different ones they find, and how many exist from 2 to 100.
        let onTarget: Int, found: Int, total: Int

        init(zeroCount requested: Int) {
            let all = Primes.zeros
            let n = min(requested, all.count), top = all[n - 1], count = Primes.samples
            var acc = [Double](repeating: 0, count: count)
            acc.withUnsafeMutableBufferPointer { acc in
                for j in 0..<n {
                    let g = all[j], w = 2 * exp(-2 * (g / top) * (g / top))
                    let cd = cos(g * Primes.du), sd = sin(g * Primes.du)
                    var c = cos(g * Primes.u0), s = sin(g * Primes.u0)
                    for i in 0..<count {
                        acc[i] -= w * c
                        let c2 = c * cd - s * sd
                        s = s * cd + c * sd
                        c = c2
                    }
                }
            }
            let k = (2 * Double.pi).squareRoot() / (top / 2)
            var v = [Float](repeating: 0, count: count)
            for i in 0..<count {
                let u = Primes.u0 + Double(i) * Primes.du, rx = exp(u / 2)
                v[i] = Float((acc[i] + rx) * k * rx / u)
            }

            var peaks: [Peak] = []
            v.withUnsafeBufferPointer { v in
                for i in 1..<(count - 1) {
                    let h = v[i]
                    guard h > v[i - 1] && h >= v[i + 1] else { continue }
                    var lm = h, rm = h
                    var j = i - 1
                    while j >= 0 && v[j] <= h { if v[j] < lm { lm = v[j] }; j -= 1 }
                    j = i + 1
                    while j < count && v[j] <= h { if v[j] < rm { rm = v[j] }; j += 1 }
                    let prom = h - max(lm, rm)
                    if prom < Primes.prominence { continue }
                    let den = Double(v[i - 1]) - 2 * Double(h) + Double(v[i + 1])
                    let off = den < 0 ? 0.5 * Double(v[i - 1] - v[i + 1]) / den : 0
                    peaks.append(Peak(x: exp(Primes.u0 + (Double(i) + off) * Primes.du), height: prom))
                }
            }
            var got = Set<Int>(), on = 0
            for p in peaks where p.isOnPrimePower { on += 1; got.insert(p.nearest) }
            zeroCount = n
            values = v
            self.peaks = peaks
            onTarget = on
            found = got.count
            total = (2...100).filter { Primes.primePower($0) != nil }.count
        }

        /// The highest value of the wave between `a` and `b` on the number line, or nil outside its range.
        func maxValue(from a: Double, to b: Double) -> Float? {
            guard b > Primes.x0, a < Primes.x1 else { return nil }
            let i1 = max(0, Int(((log(max(a, Primes.x0)) - Primes.u0) / Primes.du).rounded(.down)))
            let i2 = min(Primes.samples - 1, Int(((log(min(b, Primes.x1)) - Primes.u0) / Primes.du).rounded(.up)))
            guard i1 <= i2 else { return nil }
            var m = -Float.greatestFiniteMagnitude
            values.withUnsafeBufferPointer { v in for i in i1...i2 where v[i] > m { m = v[i] } }
            return m
        }

        var summary: String {
            let word = Primes.zerosWord(zeroCount)
            if peaks.isEmpty { return "From 2 to 100, the wave from \(word) has no clear peaks. It is still a smooth wave." }
            return "From 2 to 100, the wave from \(word) has \(peaks.count) clear \(peaks.count == 1 ? "peak" : "peaks"). "
                + "\(onTarget) \(onTarget == 1 ? "lands" : "land") on a prime or prime power, and it finds \(found) of the \(total) that exist."
        }
    }
}
