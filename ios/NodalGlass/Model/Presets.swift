import Foundation

/// One-tap setups. Each starts from the default settings and changes only what is listed.
struct Preset: Identifiable {
    let id: String
    let label: String
    /// What the About box says about it.
    let help: String
    /// The mode it switches to.
    var mode: Mode = .voices
    let apply: (inout Settings) -> Void

    static let all: [Preset] = [
        Preset(id: "calm", label: "Calm 528 Hz", help: "A 12-fold mandala in the major pentatonic scale, built on 528 Hz with just intonation and a held drone. Slow, slightly turning and very smooth.") { s in
            s.plate = .m12; s.scale = .majorPenta; s.tuning = .freq; s.freq = 528; s.intonation = .just
            s.holdDrone = true; s.pace = 0.7; s.rotation = 6; s.shimmer = 0.6; s.reverb = 0.6
        },
        Preset(id: "classic", label: "Classic plate", help: "The plain square plate with standard tuning. This is the closest to Chladni’s real sand-on-metal experiment.") { s in
            s.plate = .square; s.tuning = .a440
        },
        Preset(id: "blues", label: "Cool blues", help: "An 8-fold mandala with every voice in a shade of blue or violet, stronger glass and finer sand lines.") { s in
            s.plate = .m8; s.glass = 1.3; s.lines = 3.5
            s.colors = ["#6C7BEA", "#4FA8E0", "#9B7BE8", "#5B5FD6", "#B9C4F5"]
        },
        Preset(id: "sand", label: "Real sand", help: "Two voices on a square plate with Real sand switched on. One sand gathers only where both notes leave the plate still, as it would in real life.") { s in
            s.plate = .square; s.tuning = .a440; s.sand = true; s.voices = [true, true, false, false]
        },
        Preset(id: "riemann", label: "Riemann zeros", help: "Three voices drifting through notes spaced like the first Riemann zeros, with a pure tone and a slow pace. Tense and strange.") { s in
            s.scale = .riemann; s.timbre = .sine; s.pace = 0.7; s.reverb = 0.55; s.voices = [true, true, true, false]
        },
        Preset(id: "primes", label: "Hear the primes", help: "Switches to Primes mode. A wave built from 1,000 Riemann zeros counts upward and strikes a note at every prime number and prime power.", mode: .primes) { s in
            s.zeros = 1000
        }
    ]
}
