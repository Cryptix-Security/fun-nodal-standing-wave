import Foundation

/// Everything the user can set. Field names and values match the web app's saved settings
/// (`nodal-glass-v1`), so share links can be read by both later.
struct Settings: Equatable, Codable {
    var scale: ScaleID = .minorPenta
    /// Key note as a pitch class, 0 = C ... 9 = A.
    var root = 9
    var timbre: TimbreID = .organ
    var pace = 1.0
    var volume = 0.8
    var reverb = 0.45
    var plate: PlateID = .m12
    var zoom = 1.0
    /// Degrees per minute.
    var rotation = 0.0
    var shimmer = 1.0
    var glass = 1.0
    var lines = 5.0
    var readout = false
    var voices = [true, true, true, true]
    var tuning: TuningID = .a432
    var freq = 528.0
    var intonation: Intonation = .equal
    var holdDrone = false
    var sand = false
    var binaural = false
    /// Binaural beat rate in Hz.
    var beat = 10.0
    var beatLevel = 0.4
    /// How many Riemann zeros Primes mode adds together.
    var zeros = 1000
    /// Recording: frame, frames per second, quality, minutes before it stops by itself (0 = never), and the 3-second fades.
    var frame: FrameID = .p1080
    var fps = 30
    var quality: Quality = .std
    var autostop = 0
    var fade = true
    /// Whether the About box at the bottom of the controls is open.
    var help = false
    /// Four voice colors, then the color for notes you play.
    var colors = Settings.defaultColors
    /// Phone only: keep the screen from locking by itself while the sound runs.
    var keepAwake = true

    static let defaultColors = ["#8B83E8", "#4FC39C", "#F2C66B", "#E0605A", "#D9CBB0"]

    static let ranges: [(WritableKeyPath<Settings, Double>, ClosedRange<Double>)] = [
        (\.pace, 0.5...2), (\.volume, 0...1), (\.reverb, 0...1), (\.zoom, 0.6...2.5), (\.rotation, -60...60),
        (\.shimmer, 0...3), (\.glass, 0...1.6), (\.lines, 1...12), (\.beat, 1...40), (\.beatLevel, 0...1)
    ]

    /// The starting setup. With Reduce Motion on, the panes pulse more slowly.
    static func defaults(reduceMotion: Bool) -> Settings {
        var s = Settings()
        if reduceMotion { s.shimmer = 0.4 }
        return s
    }

    init() {}

    /// Reads saved settings leniently: a missing or unreadable field keeps its default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, into value: inout T) {
            if let v = try? c.decodeIfPresent(T.self, forKey: key) { value = v }
        }
        read(.scale, into: &scale); read(.root, into: &root); read(.timbre, into: &timbre)
        read(.pace, into: &pace); read(.volume, into: &volume); read(.reverb, into: &reverb)
        read(.plate, into: &plate); read(.zoom, into: &zoom); read(.rotation, into: &rotation)
        read(.shimmer, into: &shimmer); read(.glass, into: &glass); read(.lines, into: &lines)
        read(.readout, into: &readout); read(.voices, into: &voices); read(.tuning, into: &tuning)
        read(.freq, into: &freq); read(.intonation, into: &intonation); read(.holdDrone, into: &holdDrone)
        read(.sand, into: &sand); read(.binaural, into: &binaural); read(.beat, into: &beat)
        read(.beatLevel, into: &beatLevel); read(.colors, into: &colors); read(.keepAwake, into: &keepAwake)
        read(.zeros, into: &zeros); read(.frame, into: &frame); read(.fps, into: &fps)
        read(.quality, into: &quality); read(.autostop, into: &autostop); read(.fade, into: &fade)
        read(.help, into: &help)
        sanitize()
    }

    /// Pulls every value back into its allowed range.
    mutating func sanitize() {
        let d = Settings()
        if !(0...11).contains(root) { root = d.root }
        if !(freq >= 20 && freq <= 2000) { freq = d.freq }
        for (key, range) in Self.ranges {
            let v = self[keyPath: key]
            self[keyPath: key] = v.isFinite ? min(range.upperBound, max(range.lowerBound, v)) : d[keyPath: key]
        }
        if colors.count != 5 { colors = Self.defaultColors }
        colors = colors.enumerated().map { RGB.isHex($1) ? $1 : Self.defaultColors[$0] }
        if voices.count != 4 { voices = d.voices }
        if !Tables.zeroStops.contains(zeros) { zeros = d.zeros }
        if fps != 30 && fps != 60 { fps = 30 }
        if !Tables.autoStops.contains(autostop) { autostop = 0 }
    }

    /// The setup that presets, share links and Reset all start from: everything back to `defaults`,
    /// except the listening levels, the recording settings and the phone's own switches, which are left alone.
    func base(defaults d: Settings) -> Settings {
        var o = d
        o.volume = volume
        o.beatLevel = beatLevel
        o.readout = readout
        o.keepAwake = keepAwake
        o.frame = frame; o.fps = fps; o.quality = quality; o.autostop = autostop; o.fade = fade
        o.help = help
        return o
    }
}

/// Saves the settings on this device only, a moment after the last change.
final class SettingsStore {
    static let key = "nodal-glass-v1"
    private let defaults: UserDefaults
    private var pending: DispatchWorkItem?

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func load(fallback: Settings) -> Settings {
        guard let data = defaults.data(forKey: Self.key),
              let s = try? JSONDecoder().decode(Settings.self, from: data) else { return fallback }
        return s
    }

    func save(_ s: Settings, after delay: TimeInterval = 0.3) {
        pending?.cancel()
        let work = DispatchWorkItem { [defaults] in
            if let data = try? JSONEncoder().encode(s) { defaults.set(data, forKey: Self.key) }
        }
        pending = work
        if delay <= 0 { work.perform() } else { DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work) }
    }
}
