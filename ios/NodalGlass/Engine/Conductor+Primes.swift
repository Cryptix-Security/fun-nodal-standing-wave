import Foundation

/// Where Primes mode's count has got to.
struct PrimesState {
    var wave: Primes.Wave?
    /// The marker's place on the number line.
    var x = Primes.x0
    /// The next peak the marker will reach.
    var nextPeak = 0
    /// Peaks struck so far, which decides the note each one rings.
    var strikes = 0
    /// After reaching 100 the count rests until this time, then starts again.
    var restartAt: Double?
    /// Peaks so far, and how many of them landed on a prime or a prime power.
    var peaks = 0, onTarget = 0
    /// The latest peak: where it was, the nearest whole number, whether it landed on it, and when it struck.
    var last: (x: Double, n: Int, near: Bool, at: Double)?
    /// The primes and prime powers found so far.
    var found = Set<Int>()
    /// When the count was last moved on.
    var clock = 0.0

    mutating func restart() {
        x = Primes.x0; nextPeak = 0; strikes = 0; restartAt = nil
        peaks = 0; onTarget = 0; last = nil
        found.removeAll()
    }
}

/// Primes mode: a marker counts up from 2 along a wave built from the Riemann zeros. Each peak it
/// passes rings one of the 16 zero notes, climbing and falling, and lights that note's pattern.
extension Conductor {
    func primesEnter() {
        if primes.wave?.zeroCount != s.zeros { primes.wave = Primes.Wave(zeroCount: s.zeros) }
        primes.restart()
        primes.clock = now()
    }

    /// After the number of zeros changed: build the new wave and start the count again.
    func primesRecompute() {
        guard mode == .primes, primes.wave?.zeroCount != s.zeros else { return }
        primes.wave = Primes.Wave(zeroCount: s.zeros)
        primes.restart()
        refreshPrimesText()
    }

    /// Moves the count on to time `t`, striking every peak the marker passes.
    func advancePrimes(to t: Double) {
        let dt = min(max(t - primes.clock, 0), 0.25)
        primes.clock = t
        guard mode == .primes, running, let wave = primes.wave else { return }
        if let at = primes.restartAt {
            if t >= at { primes.restart() }
            return
        }
        primes.x += dt * 0.9 * s.pace
        while primes.nextPeak < wave.peaks.count && wave.peaks[primes.nextPeak].x <= primes.x {
            strike(wave.peaks[primes.nextPeak], at: t)
            primes.nextPeak += 1
        }
        if primes.x >= Primes.x1 - 0.4 { primes.restartAt = t + 5 }
    }

    private func strike(_ peak: Primes.Peak, at t: Double) {
        let on = peak.isOnPrimePower
        primes.peaks += 1
        if on { primes.onTarget += 1; primes.found.insert(peak.nearest) }
        primes.last = (peak.x, peak.nearest, peak.isNearWhole, t)

        // The notes climb the 16 zero notes and come back down.
        let i = primes.strikes % 30
        primes.strikes += 1
        let deg = i < 16 ? i : 30 - i
        let amp = min(1, max(0.3, Double(peak.height))), ring = 2.8
        // With Reduce Motion on, the pattern eases in rather than flashing.
        let rise = reduceMotion ? 0.5 : 0.08, hold = reduceMotion ? 0.5 : 0.12
        layers.append(Layer(kind: .hit(min(3, deg >> 2)), deg: deg, zero: true, gain: 0, amp: amp, t0: t, fadeIn: rise,
                            releasedAt: t + hold, fadeOut: ring, phi: 0, detune: 0))
        if audioOK && running { audio.core.strike(freq: s.zeroFreq(deg), gain: 0.11 * amp, ring: ring) }
    }

    func refreshPrimesText() {
        guard mode == .primes, let wave = primes.wave else { return }
        let live: String
        if !running {
            live = started ? "Stopped. Tap Start to carry on counting." : "Tap Start to begin counting."
        } else {
            var text = "Now at " + (primes.restartAt != nil ? "100" : String(format: "%.1f", primes.x)) + ". "
            if let last = primes.last {
                text += "Last peak: " + (last.near ? Primes.numberLabel(last.n) : "at " + String(format: "%.1f", last.x) + ", not on a whole number") + ". "
            }
            live = text + "\(primes.peaks) \(primes.peaks == 1 ? "peak" : "peaks") so far, \(primes.onTarget) on primes or their powers."
        }
        if live != primesLive { primesLive = live }
        let summary = wave.summary
        if summary != primesSummary { primesSummary = summary }
    }
}
