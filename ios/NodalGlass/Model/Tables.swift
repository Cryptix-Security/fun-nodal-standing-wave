import Foundation

/// The musical and visual tables, ported from the web app's `index.html`.
/// The web app is the spec: keep these values in step with it.
enum Tables {
    /// One plate vibration mode (m, n) and the sign of its quarter-turned copy, per scale step.
    static let modes: [(m: Int, n: Int, sign: Int)] = [
        (1, 2, 1), (1, 3, -1), (2, 3, 1), (1, 4, -1), (2, 4, 1), (3, 4, -1), (1, 5, 1), (2, 5, -1),
        (3, 5, 1), (1, 6, -1), (2, 6, 1), (4, 5, -1), (3, 6, 1), (1, 7, -1), (4, 6, 1), (2, 7, -1)
    ]

    /// Heights of the first 16 nontrivial zeros of the Riemann zeta function, one per mode.
    static let zeros: [Double] = [
        14.134725, 21.022040, 25.010858, 30.424876, 32.935062, 37.586178, 40.918719, 43.327073,
        48.005151, 49.773832, 52.970321, 56.446248, 59.347044, 60.831779, 65.112544, 67.079811
    ]

    static let noteNames = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]

    static let solfeggio: [Double] = [174, 285, 396, 417, 528, 639, 741, 852, 963]

    /// Just intonation: whole-number ratios for each semitone step above the key note.
    static let just: [Double] = [1, 16.0 / 15, 9.0 / 8, 6.0 / 5, 5.0 / 4, 4.0 / 3, 45.0 / 32, 3.0 / 2, 8.0 / 5, 5.0 / 3, 9.0 / 5, 15.0 / 8]

    static func modeLabel(_ k: Int) -> String { "(\(modes[k].m),\(modes[k].n))" }

    /// The scale step each of the eight play-along keys holds.
    static let keyDegrees = [4, 5, 6, 7, 8, 9, 10, 11]

    /// Notes you play yourself: their level and how fast their panes pulse. Their color is the fifth in `Settings.colors`.
    static let playedGain = 0.055
    static let playedShimmerRate = 0.6

    /// Level of the single note in Patterns mode, and of the quiet drone under Primes mode.
    static let soloGain = 0.075
    static let primesDroneGain = 0.04

    /// How many Riemann zeros Primes mode can add together.
    static let zeroStops = [1, 3, 10, 30, 100, 300, 1000]

    /// Minutes a recording can be set to stop after. 0 means when you press stop.
    static let autoStops = [0, 1, 3, 5, 10, 20, 30]
}

/// What the app is doing: the four drifting voices, one pattern at a time, or the prime-number wave.
enum Mode: String, CaseIterable, Identifiable, Codable {
    case voices, explore, primes

    var id: String { rawValue }

    var label: String {
        switch self {
        case .voices: "Music"
        case .explore: "Patterns"
        case .primes: "Primes"
        }
    }
}

/// The shape and size of a recorded video.
enum FrameID: String, CaseIterable, Identifiable, Codable {
    case p1080 = "1080p", p1440 = "1440p", p720 = "720p", shorts, square

    var id: String { rawValue }

    var label: String {
        switch self {
        case .p1080: "1920 × 1080, YouTube 16:9"
        case .p1440: "2560 × 1440, YouTube 16:9"
        case .p720: "1280 × 720, lighter 16:9"
        case .shorts: "1080 × 1920, Shorts 9:16"
        case .square: "1080 × 1080, square"
        }
    }

    var width: Int {
        switch self {
        case .p1080: 1920
        case .p1440: 2560
        case .p720: 1280
        case .shorts, .square: 1080
        }
    }

    var height: Int {
        switch self {
        case .p1080, .square: 1080
        case .p1440: 1440
        case .p720: 720
        case .shorts: 1920
        }
    }

    /// Video bits per second at 30 fps and standard quality.
    var bitrate: Double {
        switch self {
        case .p1080, .shorts: 8e6
        case .p1440: 16e6
        case .p720: 5e6
        case .square: 6e6
        }
    }
}

enum Quality: String, CaseIterable, Identifiable, Codable {
    case std, high

    var id: String { rawValue }
    var label: String { self == .std ? "Standard, YouTube's recommended rate" : "High, larger file" }
}

/// A scale has either `steps` (semitone steps, repeated each octave) or `ratios` (one fixed ratio to the key note per mode).
enum ScaleID: String, CaseIterable, Identifiable, Codable {
    case minorPenta = "minor-penta"
    case majorPenta = "major-penta"
    case dorian, lydian, hirajoshi, plate, riemann

    var id: String { rawValue }

    var label: String {
        switch self {
        case .minorPenta: "Minor pentatonic"
        case .majorPenta: "Major pentatonic"
        case .dorian: "Dorian"
        case .lydian: "Lydian"
        case .hirajoshi: "Hirajōshi"
        case .plate: "Plate resonances (m² + n²)"
        case .riemann: "Riemann zeros (prime numbers)"
        }
    }

    var steps: [Int]? {
        switch self {
        case .minorPenta: [0, 3, 5, 7, 10]
        case .majorPenta: [0, 2, 4, 7, 9]
        case .dorian: [0, 2, 3, 5, 7, 9, 10]
        case .lydian: [0, 2, 4, 6, 7, 9, 11]
        case .hirajoshi: [0, 2, 3, 7, 8]
        case .plate, .riemann: nil
        }
    }

    var ratios: [Double]? {
        switch self {
        case .plate: Tables.modes.map { Double($0.m * $0.m + $0.n * $0.n) / 5 }
        case .riemann: Tables.zeros.map { $0 / Tables.zeros[0] }
        default: nil
        }
    }
}

/// The four tones. `harmonics[k]` is the level of the k-th harmonic (index 0 is unused), `lowpass` the
/// cutoff of the filter every note passes through, and `gain` a loudness trim.
enum TimbreID: String, CaseIterable, Identifiable, Codable {
    case organ, sine, hollow, reed

    var id: String { rawValue }

    var label: String {
        switch self {
        case .organ: "Soft organ"
        case .sine: "Pure sine"
        case .hollow: "Hollow"
        case .reed: "Warm reed"
        }
    }

    var harmonics: [Double] {
        switch self {
        case .organ: [0, 1, 0.22, 0.07, 0.025]
        case .sine: [0, 1]
        case .hollow: [0, 1, 0, 0.32, 0, 0.13, 0, 0.05]
        case .reed: [0, 1, 0.55, 0.35, 0.22, 0.14, 0.09, 0.06]
        }
    }

    var lowpass: Double {
        switch self {
        case .organ: 12000
        case .sine: 14000
        case .hollow: 6000
        case .reed: 1800
        }
    }

    var gain: Double {
        switch self {
        case .organ: 1
        case .sine: 1.1
        case .hollow: 0.95
        case .reed: 0.9
        }
    }

    var index: Int { Self.allCases.firstIndex(of: self)! }
}

enum PlateID: String, CaseIterable, Identifiable, Codable {
    case m12, m8, m6, square

    var id: String { rawValue }

    var label: String {
        switch self {
        case .m12: "Mandala, 12-fold"
        case .m8: "Mandala, 8-fold"
        case .m6: "Mandala, 6-fold"
        case .square: "Square plate"
        }
    }

    /// How many times one slice is mirrored around the circle. 0 is the plain square plate.
    var symmetry: Int {
        switch self {
        case .m12: 12
        case .m8: 8
        case .m6: 6
        case .square: 0
        }
    }
}

enum TuningID: String, CaseIterable, Identifiable, Codable {
    case a440, a432, freq

    var id: String { rawValue }

    var label: String {
        switch self {
        case .a440: "Standard, A = 440 Hz"
        case .a432: "A = 432 Hz"
        case .freq: "Built on a frequency"
        }
    }
}

enum Intonation: String, CaseIterable, Identifiable, Codable {
    case equal, just

    var id: String { rawValue }
    var label: String { self == .equal ? "Equal" : "Just" }
}

/// One of the four drifting voices: its range of scale steps, its clock and its level.
struct VoiceSpec {
    let name: String
    /// Lowest and highest scale step the voice may drift to.
    let lo: Int, hi: Int
    /// Seconds between note changes, and seconds each crossfade takes, both at pace 1.
    let period: Double, crossfade: Double
    let gain: Double
    /// How fast the voice's colored panes pulse, at shimmer 1.
    let shimmerRate: Double
    /// Scale step the voice starts on.
    let startDegree: Int
    /// Seconds after Start before the voice's first change, at pace 1.
    let firstChange: Double

    static let all: [VoiceSpec] = [
        VoiceSpec(name: "Drone", lo: 0, hi: 4, period: 21, crossfade: 8, gain: 0.085, shimmerRate: 0.35, startDegree: 0, firstChange: 9),
        VoiceSpec(name: "Low", lo: 3, hi: 8, period: 13, crossfade: 6, gain: 0.065, shimmerRate: 0.5, startDegree: 5, firstChange: 4),
        VoiceSpec(name: "Middle", lo: 6, hi: 11, period: 8, crossfade: 4.5, gain: 0.05, shimmerRate: 0.65, startDegree: 8, firstChange: 2.5),
        VoiceSpec(name: "High", lo: 10, hi: 15, period: 5.2, crossfade: 3, gain: 0.035, shimmerRate: 0.85, startDegree: 12, firstChange: 1.2)
    ]
}

/// A color as three 0...1 components, read from a `#RRGGBB` string.
struct RGB: Equatable {
    var r: Float, g: Float, b: Float

    init(r: Float, g: Float, b: Float) { self.r = r; self.g = g; self.b = b }

    init?(hex: String) {
        guard Self.isHex(hex), let v = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        r = Float((v >> 16) & 255) / 255
        g = Float((v >> 8) & 255) / 255
        b = Float(v & 255) / 255
    }

    static func isHex(_ s: String) -> Bool {
        s.count == 7 && s.hasPrefix("#") && s.dropFirst().allSatisfy(\.isHexDigit)
    }

    /// A voice's sand-line color: its fill color mixed most of the way to white.
    var line: RGB { RGB(r: r + (1 - r) * 0.68, g: g + (1 - g) * 0.68, b: b + (1 - b) * 0.68) }
}
