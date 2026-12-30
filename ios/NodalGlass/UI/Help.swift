import SwiftUI

/// Something the About box can explain: whatever was last tapped or changed.
enum HelpKey: Equatable {
    /// Nothing in particular: the box describes what is playing.
    case idle
    case start, preset(String), share, openLink, reset, mode, pattern, primes, zeros
    case voice(Int), resetColors, key(Int), playColor
    case scale, tone, pace, volume, reverb, binaural, beat, beatLevel
    case tuning, root, freq, solfeggio, intonation, hold
    case plate, zoom, rotation, shimmer, glass, lines, sand, readout, keepAwake
    case frame, fps, quality, autostop, fade, record

    /// Changing one of these settings brings up its explanation.
    static let forSetting: [PartialKeyPath<Settings>: HelpKey] = [
        \Settings.scale: .scale, \Settings.timbre: .tone, \Settings.pace: .pace, \Settings.volume: .volume,
        \Settings.reverb: .reverb, \Settings.binaural: .binaural, \Settings.beat: .beat, \Settings.beatLevel: .beatLevel,
        \Settings.tuning: .tuning, \Settings.root: .root, \Settings.freq: .freq, \Settings.intonation: .intonation,
        \Settings.holdDrone: .hold, \Settings.plate: .plate, \Settings.zoom: .zoom, \Settings.rotation: .rotation,
        \Settings.shimmer: .shimmer, \Settings.glass: .glass, \Settings.lines: .lines, \Settings.sand: .sand,
        \Settings.readout: .readout, \Settings.keepAwake: .keepAwake, \Settings.zeros: .zeros,
        \Settings.frame: .frame, \Settings.fps: .fps, \Settings.quality: .quality, \Settings.autostop: .autostop,
        \Settings.fade: .fade
    ]
}

/// The explanations themselves. Ported from the web app's About box, reworded where the phone differs.
@MainActor
enum Help {
    private static let voiceWords = ["the lowest and slowest voice", "the second voice, a little higher and quicker",
                                     "the third voice, higher and quicker again", "the highest and quickest voice"]

    private static func scaleHelp(_ s: ScaleID) -> String {
        switch s {
        case .minorPenta: "Minor pentatonic has five notes in each octave and a gentle, inward feel. None of its notes clash, so wherever the voices drift it sounds settled."
        case .majorPenta: "Major pentatonic has five notes in each octave and an open, bright, peaceful feel. None of its notes clash."
        case .dorian: "Dorian has seven notes in each octave. It is a minor scale with one brighter note, so it sounds thoughtful with a little more movement. Now and then two neighboring notes rub."
        case .lydian: "Lydian has seven notes in each octave. It is a major scale with one raised note, which gives it a dreamy, floating feel."
        case .hirajoshi: "Hirajōshi is a Japanese five-note scale with two very small steps. It sounds spare and slightly melancholy."
        case .plate: "Plate resonances plays each pattern at the pitch it would really ring at on an ideal square plate, which rises with m² + n². This is the physics rather than a musical scale, so it sounds otherworldly."
        case .riemann: "Riemann zeros spaces the notes like the first 16 Riemann zeros, numbers deeply tied to the primes. The spacing is real mathematics. The starting pitch and the patterns are artistic choices. It sounds tense and some notes clash. To hear the link to the primes, set Mode to Primes."
        }
    }

    private static func toneHelp(_ t: TimbreID) -> String {
        switch t {
        case .organ: "Soft organ is a pure tone with a few quiet overtones on top. Smooth and full."
        case .sine: "Pure sine is a single tone with no overtones at all. It is the cleanest way to hear the difference between tunings."
        case .hollow: "Hollow has only the odd overtones, like a clarinet or a blown bottle."
        case .reed: "Warm reed has many overtones, softened so it stays warm. It is the richest tone, and the one where clashing notes stand out most."
        }
    }

    private static func tuningHelp(_ t: TuningID) -> String {
        switch t {
        case .a440: "Standard tuning is what almost all modern music uses: the A above middle C vibrates 440 times a second."
        case .a432: "A = 432 Hz sits about a third of a semitone below standard pitch, so everything sounds slightly deeper. It is a popular alternative. Whether it feels different is a matter of taste."
        case .freq: "Built on a frequency makes any number you type, from 20 to 2,000 Hz, the home note of the scale. The number is moved down by whole octaves to sit in the drone’s range, and the hint under the tuning controls says where the exact frequency is played."
        }
    }

    private static func times(_ n: Int) -> String { n == 1 ? "once" : n == 2 ? "twice" : "\(n) times" }

    /// The name used in brain-wave charts for a rate. The names only label the rate.
    static func band(_ hz: Double) -> String {
        hz < 4 ? "delta" : hz < 8 ? "theta" : hz < 13 ? "alpha" : hz < 30 ? "beta" : "gamma"
    }

    private static func playingNow(_ c: Conductor) -> String {
        let tip = " Tap any control and this box explains it."
        if !c.started { return "Tap Start to hear the pattern." + tip }
        if !c.running && c.heldKeys.isEmpty { return "Stopped. Tap Start to carry on." + tip }
        let parts = (0..<4).filter { c.s.voices[$0] && c.running }.map {
            VoiceSpec.all[$0].name + " on " + c.s.noteName(c.voiceFreq($0), cents: false) + ", pattern " + Tables.modeLabel(c.voiceDeg[$0])
        }
        let held = c.heldKeys.count
        let voices = !c.running ? "The voices are stopped." : parts.isEmpty ? "All four voices are switched off." : parts.joined(separator: ". ") + "."
        return voices + (held > 0 ? " You are holding " + (held == 1 ? "one note." : "\(held) notes.") : "")
            + " Each one draws its own pattern in its own color." + tip
    }

    private static func patternText(_ c: Conductor) -> String {
        let k = c.pattern, mode = Tables.modes[k], m = mode.m, n = mode.n, sign = mode.sign
        let f = c.s.degFreq(k), ratio = Double(m * m + n * n) / 5
        // The main diagonal is still when the copy is subtracted; the other one when the two halves cancel there.
        let diagonals = (sign < 0 ? 1 : 0) + ((m % 2 == 1 ? -1 : 1) + sign * (n % 2 == 1 ? -1 : 1) == 0 ? 1 : 0)
        var text = "It ripples \(times(m)) one way and \(times(n)) the other, blended with a quarter-turned copy of itself (\(sign > 0 ? "added" : "subtracted") here). "
        text += ["With these numbers neither diagonal stays still.", "That leaves a still line along one diagonal.", "That leaves still lines along both diagonals."][diagonals]
        text += k == 0 ? " It is the simplest pattern here, so on a real plate it has the lowest pitch."
            : " On a real plate it rings at \(SetupLink.js((ratio * 100).rounded() / 100)) times the pitch of pattern 1: more ripples need a higher pitch."
        text += c.s.scale == .plate ? " That is the pitch you hear now, \(c.s.noteName(f)), \(Fmt.hz(f))."
            : " You hear it at \(c.s.noteName(f)), \(Fmt.hz(f)). The Plate resonances scale plays its real pitch."
        if c.s.plate.symmetry > 0 { text += " Choose Square plate to see it unfolded." }
        return text
    }

    private static func primesText(_ c: Conductor) -> String {
        let waves = c.s.zeros == 1 ? "one wave, from the first Riemann zero" : Primes.grouped(c.s.zeros) + " waves, one for each Riemann zero"
        return "The line on the picture adds up \(waves), while a marker counts up from 2. Nobody told the wave what a prime is. With enough zeros it jumps exactly at the primes and, more gently, at their powers such as 4, 8 and 9. Each jump strikes a note and lights a pattern. The wave is real mathematics. The notes, patterns and counting speed are artistic choices."
    }

    static func title(_ key: HelpKey, _ c: Conductor) -> String {
        switch key {
        case .idle: c.mode == .explore ? title(.pattern, c) : c.mode == .primes ? "Hear the primes" : c.running ? "Playing now" : "Nodal Glass"
        case .start: "Start and stop"
        case .preset(let id): "Preset: " + (Preset.all.first { $0.id == id }?.label ?? "")
        case .share: "Share this setup"
        case .openLink: "Open a copied link"
        case .reset: "Reset all"
        case .mode: "Mode"
        case .pattern: "Pattern \(c.pattern + 1) of 16: \(Tables.modeLabel(c.pattern))"
        case .primes: "Hear the primes"
        case .zeros: "Zeros in the sum"
        case .voice(let i): VoiceSpec.all[i].name + " voice"
        case .resetColors: "Reset colors"
        case .key(let k): "Play-along key \(k + 1)"
        case .playColor: "Color for notes you play"
        case .scale: "Scale: " + c.s.scale.label
        case .tone: "Tone: " + c.s.timbre.label
        case .pace: "Pace"
        case .volume: "Volume"
        case .reverb: "Reverb"
        case .binaural: "Binaural beat"
        case .beat: "Beat rate: " + Fmt.hzNum(c.s.beat) + " Hz"
        case .beatLevel: "Beat level"
        case .tuning: "Reference: " + c.s.tuning.label
        case .root: "Key"
        case .freq: "Frequency"
        case .solfeggio: "The Solfeggio set"
        case .intonation: "Intonation"
        case .hold: "Hold the drone"
        case .plate: "Plate: " + c.s.plate.label
        case .zoom: "Zoom"
        case .rotation: "Rotation"
        case .shimmer: "Shimmer"
        case .glass: "Glass"
        case .lines: "Sand lines"
        case .sand: "Real sand"
        case .readout: "Note readout"
        case .keepAwake: "Keep the screen on"
        case .frame: "Frame"
        case .fps: "Frame rate"
        case .quality: "Quality"
        case .autostop: "Stop after"
        case .fade: "Fade in and out"
        case .record: "Record"
        }
    }

    static func body(_ key: HelpKey, _ c: Conductor) -> String {
        let s = c.s
        switch key {
        case .idle:
            return c.mode == .explore ? patternText(c) : c.mode == .primes ? primesText(c) : playingNow(c)
        case .start:
            return "Starts or stops the sound. Stopping lets every note fade out over a few seconds. The sound carries on when you lock the phone, and with the ring switch on silent."
        case .preset(let id):
            return (Preset.all.first { $0.id == id }?.help ?? "") + " One tap sets everything up and starts the sound. Your volume and recording settings are left alone."
        case .share:
            return "Makes a link that holds your current sound, tuning, colors, visuals and mode. It opens the same setup on the Nodal Glass website, on any device. The link holds settings only, so nothing you play or record is sent anywhere."
        case .openLink:
            return "Opens a setup from a Nodal Glass link you have copied, such as one a friend sent you. It replaces the current sound, tuning, colors, visuals and mode. Your volume and recording settings are left alone."
        case .reset:
            return "Puts every sound, tuning, color and visual setting back to how it was when you first opened Nodal Glass, and returns to Music mode. Volume and recording settings are left alone."
        case .mode:
            return "Music plays the four drifting voices. Patterns steps through the 16 plate patterns one at a time, each with its sound and an explanation here. Primes adds up waves from the Riemann zeros and strikes a note wherever the sum jumps, which happens at the prime numbers. The four voices pause in Patterns and Primes."
        case .pattern:
            return patternText(c)
        case .primes:
            return primesText(c)
        case .zeros:
            return "How many Riemann zeros are added together, one wave each. One zero gives a single smooth wave that only hints at the first few primes. Ten give bumps. A few hundred give a flat line that jumps right at the primes and their powers. Slide it down and back up to hear the rhythm blur and sharpen."
        case .voice(let i):
            let v = VoiceSpec.all[i], f = c.voiceFreq(i)
            return "\(v.name) is \(voiceWords[i]). It drifts to a nearby note about every \(Int((v.period / s.pace).rounded())) seconds. "
                + (s.voices[i] ? "Right now it is on \(s.noteName(f)), \(Fmt.hz(f)), drawing pattern \(Tables.modeLabel(c.voiceDeg[i]))." : "It is switched off.")
                + " The switch turns it on or off and the color dot changes its color. Try switching voices off to see how each one adds its own lines to the picture."
        case .resetColors:
            return "Puts the four voice colors and the played-note color back to the originals."
        case .key(let k):
            let f = c.keyFreq(k)
            return "Tap to hold \(s.noteName(f)), \(Fmt.hz(f)), and tap again to let it fade. It draws pattern \(Tables.modeLabel(Tables.keyDegrees[k])) on top of the voices, in the played-note color. You can hold up to four at once, with the voices running or stopped. The notes follow the scale and tuning you choose."
        case .playColor:
            return "Sets the color of the patterns drawn by the play-along keys, so you can tell your own notes from the four voices."
        case .scale:
            return "The scale is the set of notes the voices choose from. " + scaleHelp(s.scale)
        case .tone:
            return "Tone is the character of each note. " + toneHelp(s.timbre) + " The tone changes the sound only. The patterns stay the same."
        case .pace:
            return "How often the voices move to a new note, and how long each note takes to fade into the next. Lower is slower and calmer. In Primes mode it sets the counting speed."
        case .volume:
            return "The listening level, on top of the phone’s own volume buttons. It also sets the level of any video you record, so check it before a long take."
        case .reverb:
            return "Adds a sense of space, like a large quiet room. Higher settings let notes hang in the air and blur into each other."
        case .binaural:
            return "Plays a quiet pure tone in each ear, a few hertz apart. Through headphones your hearing combines the two into a slow pulse that is in neither ear alone. Through the phone’s speaker the tones meet in the air and you hear an ordinary wobble instead. Some people find the pulse relaxing or good for focus. Studies disagree on whether it changes brain waves, so Nodal Glass doesn’t claim that it does. It plays whenever the sound is running, in every mode, and it is part of any video you record."
        case .beat:
            let f = s.binauralFreqs, rate = Fmt.hzNum(s.beat)
            return "How many times a second the pulse comes, which is the gap between the two tones. The left ear gets the key note, \(Fmt.hz(f.left)), and the right ear gets \(Fmt.hz(f.right)). Slow rates feel like a swell. Above about 30 Hz the pulse turns into a roughness, and past 40 you would only hear two notes, so the slider stops there. \(rate) Hz falls in the range named \(band(s.beat)) in brain-wave charts: delta is below 4 Hz, theta 4 to 8, alpha 8 to 13, beta 13 to 30 and gamma above. The names only label the rate."
        case .beatLevel:
            return "How loud the two tones are next to the music. The pulse works at low levels, so set it just loud enough to hear. Volume still sets the overall level."
        case .tuning:
            return "The reference decides what the whole instrument is tuned to. " + tuningHelp(s.tuning)
        case .root:
            return "The home note the scale is built on. Changing it moves every note up or down together. The mood of the scale stays the same, only higher or lower."
        case .freq:
            return tuningHelp(.freq)
        case .solfeggio:
            return "Nine frequencies that are popular in meditation music. Tap one to build the scale on it. They are here because many people enjoy them. Nodal Glass doesn’t claim that any frequency treats or cures anything."
        case .intonation:
            return s.scale.ratios != nil ? "This scale has its own fixed note spacing, so intonation has no effect on it."
                : "Equal is the tuning of a piano, where every step is the same size. Just tunes each note to a simple ratio of the key note, such as 3:2. Hold two notes and listen: with Just many pairs blend smoothly, where Equal can have a slow wobble. This is real acoustics, but which one sounds better is up to you. \(s.intonation == .just ? "Just" : "Equal") is on now."
        case .hold:
            return "Keeps the lowest voice on the home note as a steady anchor while the others wander. Good for meditation, and for hearing how each other note sits against home."
        case .plate:
            return s.plate.symmetry > 0
                ? "A mandala folds the square plate’s pattern like a kaleidoscope, mirroring one slice \(s.plate.symmetry) times around a circle. The pattern inside each slice is real plate physics. The folding is an artistic choice, not a simulation of a round plate."
                : "The plain square plate. This is the closest to Chladni’s real experiment, where sand on a metal plate gathers along the lines that stay still."
        case .zoom:
            return "Moves the pattern closer or farther away. Zoom in on a mandala to fill the screen with its center. You can also pinch the picture."
        case .rotation:
            return "Slowly turns the pattern, in degrees per minute. Set it to 0 to keep it still. A real plate doesn’t turn, so this one is purely for the eye."
        case .shimmer:
            return "How fast the colored panes pulse. The pulse stands for the plate’s back-and-forth movement, slowed from hundreds of times a second to a few seconds so you can see it. Neighboring panes always move in opposite directions."
        case .glass:
            return "How strongly the moving parts of the plate are colored. At 0 you see only the sand lines, as on a real plate."
        case .lines:
            return "How thick the bright lines are. The lines mark the places that stay still, where sand would gather."
        case .sand:
            return "A real plate has only one sand. It can rest only where every sounding note leaves the plate still, so with several notes the lines break up into a few spots and a faint haze. Turn this on to see that, then switch voices off one at a time and watch the lines come back. With it off, each voice keeps its own lines in its own color, which is the artistic part."
        case .readout:
            return "Adds a list of the sounding notes, with their frequencies and pattern numbers, in the corner of the picture. It never appears in recordings."
        case .keepAwake:
            return "Stops the phone from dimming and locking by itself while the sound is running, so the picture stays up. You can still lock it yourself, and the sound carries on."
        case .frame:
            return "The shape and size of any video you record. 1920 × 1080 is standard YouTube HD, and the tall 1080 × 1920 frame is for Shorts. The video is drawn at this size whatever shape the phone’s screen is."
        case .fps:
            return "30 fps is plenty for slow music. 60 fps is extra smooth, but it makes bigger files and works the phone harder."
        case .quality:
            return "Standard uses YouTube’s recommended upload bitrate. High makes larger files with a little more detail."
        case .autostop:
            return "Records for a set time and then stops by itself, so you can leave a long take running."
        case .fade:
            return "Eases the picture and the sound in over 3 seconds at the start of a recording, and out again at the end."
        case .record:
            return "Records the pattern and the sound together into one video file, at the frame size you choose. The controls, the note readout and the number strip in Primes mode are left out. Keep Nodal Glass on screen and the phone unlocked while recording: the picture cannot be drawn in the background, so the recording ends if you leave."
        }
    }
}

/// Makes a control report itself to the About box when it is tapped.
private struct HelpTap: ViewModifier {
    @Environment(Conductor.self) private var c
    let key: HelpKey

    func body(content: Content) -> some View {
        content.simultaneousGesture(TapGesture().onEnded { c.helpKey = key })
    }
}

extension View {
    /// Tapping this explains it in the About box.
    func helps(_ key: HelpKey) -> some View { modifier(HelpTap(key: key)) }
}
