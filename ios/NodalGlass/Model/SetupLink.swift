import Foundation

/// Share links: the settings that make up a setup travel in a web address, after the #.
/// The format is the web app's, so a link made here opens the same setup on the website, and a link
/// copied from the website can be opened here.
enum SetupLink {
    static let site = "https://cryptix-security.github.io/fun-nodal-standing-wave/"

    struct Setup: Equatable {
        var settings: Settings
        var mode: Mode
        /// The pattern showing in Patterns mode, 0...15.
        var pattern: Int
    }

    /// One setting that travels in a link: its name, how to write it, and how to read it back.
    private struct Field {
        let name: String
        let write: (Settings) -> String
        let read: (inout Settings, String) -> Void
    }

    private static func number(_ name: String, _ key: WritableKeyPath<Settings, Double>) -> Field {
        Field(name: name, write: { js($0[keyPath: key]) }, read: { s, v in if let x = Double(v), x.isFinite { s[keyPath: key] = x } })
    }

    private static func whole(_ name: String, _ key: WritableKeyPath<Settings, Int>) -> Field {
        Field(name: name, write: { String($0[keyPath: key]) }, read: { s, v in if let x = Double(v), x.isFinite, abs(x) < 1e9 { s[keyPath: key] = Int(x) } })
    }

    private static func flag(_ name: String, _ key: WritableKeyPath<Settings, Bool>) -> Field {
        Field(name: name, write: { $0[keyPath: key] ? "true" : "false" }, read: { s, v in s[keyPath: key] = v == "true" })
    }

    private static func choice<T: RawRepresentable>(_ name: String, _ key: WritableKeyPath<Settings, T>) -> Field where T.RawValue == String {
        Field(name: name, write: { $0[keyPath: key].rawValue }, read: { s, v in if let x = T(rawValue: v) { s[keyPath: key] = x } })
    }

    /// The same settings, in the same order, as the web app's `SHARE_KEYS`.
    private static let fields: [Field] = [
        choice("scale", \.scale), whole("root", \.root), choice("timbre", \.timbre), number("pace", \.pace),
        number("reverb", \.reverb), choice("tuning", \.tuning), number("freq", \.freq), choice("intonation", \.intonation),
        flag("holdDrone", \.holdDrone), choice("plate", \.plate), number("zoom", \.zoom), number("rotation", \.rotation),
        number("shimmer", \.shimmer), number("glass", \.glass), number("lines", \.lines), flag("sand", \.sand),
        whole("zeros", \.zeros), flag("binaural", \.binaural), number("beat", \.beat)
    ]

    /// A number written the way JavaScript writes it: 528, 0.7, -6.
    static func js(_ v: Double) -> String {
        v == v.rounded() && abs(v) < 1e15 ? String(Int(v)) : "\(v)"
    }

    /// The link for a setup. Only what differs from the starting setup is written, so most links are short.
    static func url(settings s: Settings, defaults d: Settings, mode: Mode, pattern: Int) -> URL {
        var parts: [String] = []
        for f in fields where f.write(s) != f.write(d) { parts.append(f.name + "=" + f.write(s)) }
        if s.voices.contains(false) { parts.append("voices=" + s.voices.map { $0 ? "1" : "0" }.joined()) }
        if zip(s.colors, d.colors).contains(where: { $0.lowercased() != $1.lowercased() }) {
            parts.append("colors=" + s.colors.map { $0.dropFirst().lowercased() }.joined(separator: "-"))
        }
        if mode != .voices { parts.append("mode=" + mode.rawValue) }
        if mode == .explore { parts.append("pattern=" + String(pattern + 1)) }
        return URL(string: site + (parts.isEmpty ? "" : "#" + parts.joined(separator: "&")))!
    }

    /// Reads a link, or any text that has one in it. `base` is the setup the link's changes are applied to.
    /// Returns nil if the text holds no settings.
    static func read(_ text: String, base: Settings) -> Setup? {
        guard let hash = text.firstIndex(of: "#") else { return nil }
        // The link ends at the first space or line break, in case it was copied along with other words.
        let fragment = text[text.index(after: hash)...].prefix { !$0.isWhitespace }
        var values: [String: String] = [:]
        for pair in fragment.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard kv.count == 2 else { continue }
            let value = kv[1].replacingOccurrences(of: "+", with: " ")
            values[String(kv[0])] = value.removingPercentEncoding ?? value
        }
        var s = base, found = 0
        for f in fields {
            guard let v = values[f.name] else { continue }
            f.read(&s, v)
            found += 1
        }
        if let v = values["voices"], v.count == 4, v.allSatisfy({ $0 == "0" || $0 == "1" }) {
            s.voices = v.map { $0 == "1" }
            found += 1
        }
        if let v = values["colors"] {
            let list = v.split(separator: "-").map { "#" + $0 }
            if list.count == 5, list.allSatisfy(RGB.isHex) { s.colors = list; found += 1 }
        }
        let mode = values["mode"].flatMap { Mode(rawValue: $0) } ?? .voices
        if mode != .voices { found += 1 }
        let n = values["pattern"].flatMap { Int($0) } ?? 0
        guard found > 0 else { return nil }
        s.sanitize()
        return Setup(settings: s, mode: mode, pattern: (1...16).contains(n) ? n - 1 : 0)
    }
}
