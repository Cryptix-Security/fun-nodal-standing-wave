import SwiftUI

/// The controls, in a bottom sheet. Sections follow the web app's control rail.
struct ControlsSheet: View {
    @Environment(Conductor.self) private var c
    /// Told how much of the bottom of the screen the sheet covers, whenever that changes.
    var onCover: (_ covered: CGFloat, _ screen: CGFloat) -> Void = { _, _ in }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                TransportBar()
                List {
                    PresetsSection()
                    ModeSection()
                    VoicesSection()
                    PlayAlongSection()
                    SoundSection()
                    TuningSection()
                    VisualsSection()
                    RecordSection()
                    AboutSection()
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
                // Pulled down to its smallest size the sheet has room for the title and Start only.
                .opacity(geo.size.height > 220 ? 1 : 0)
                if geo.size.height > 220 { AboutBox() }
            }
        }
        .background(SheetTopProbe(onCover: onCover))
    }
}

/// Finds where the top of the sheet really is on screen. The system decides the sheet's exact
/// height and margins, and they differ between versions of iOS, so this measures instead of guessing.
private struct SheetTopProbe: UIViewRepresentable {
    var onCover: (CGFloat, CGFloat) -> Void

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        view.onCover = onCover
        return view
    }

    func updateUIView(_ view: Probe, context: Context) { view.onCover = onCover }

    final class Probe: UIView {
        var onCover: ((CGFloat, CGFloat) -> Void)?
        private var last: CGFloat = -1

        override func layoutSubviews() { super.layoutSubviews(); report() }
        override func didMoveToWindow() { super.didMoveToWindow(); report() }

        private func report() {
            guard let window else { return }
            let screen = window.bounds.height
            let covered = screen - convert(bounds, to: window).minY
            guard abs(covered - last) > 0.5 else { return }
            last = covered
            DispatchQueue.main.async { [weak self] in self?.onCover?(covered, screen) }
        }
    }
}

/// Title and the Start/Stop button. This is all that shows when the sheet is pulled down to its smallest size.
struct TransportBar: View {
    @Environment(Conductor.self) private var c

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Nodal Glass").font(.title3.weight(.bold))
                Text("Slow tones, drawn as standing waves on a plate.")
                    .font(.caption).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            Button { c.toggleRun() } label: {
                Label(c.running ? "Stop" : "Start", systemImage: c.running ? "stop.fill" : "play.fill")
                    .font(.headline)
                    .padding(.horizontal, 6)
                    .frame(minHeight: 30)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .foregroundStyle(Theme.sandInk)
            .accessibilityIdentifier("transport")
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 12)
    }
}

struct PresetsSection: View {
    @Environment(Conductor.self) private var c

    @State private var sharingSetup = false

    var body: some View {
        Section {
            FlowLayout {
                ForEach(Preset.all) { preset in
                    Chip(title: preset.label) { c.usePreset(preset) }
                        .accessibilityIdentifier("preset-" + preset.id)
                }
            }
            .padding(.vertical, 4)
            Button { c.helpKey = .share; sharingSetup = true } label: { Label("Share this setup", systemImage: "square.and.arrow.up") }
                .accessibilityIdentifier("shareSetup")
                .sheet(isPresented: $sharingSetup) {
                    ActivitySheet(items: [c.shareURL])
                        .presentationDetents([.medium, .large])
                        .ignoresSafeArea()
                }
            HStack {
                Label("Open a copied link", systemImage: "link")
                Spacer(minLength: 8)
                PasteButton(payloadType: String.self) { strings in
                    c.helpKey = .openLink
                    if let text = strings.first { c.open(link: text) }
                }
                .labelStyle(.titleOnly)
                .buttonBorderShape(.capsule)
            }
            Button("Reset all") { c.resetAll() }
        } header: {
            Text("Presets")
        } footer: {
            Text("One tap on a preset sets everything up and starts the sound. A shared link opens the same setup on the Nodal Glass website, and holds settings only.")
        }
    }
}

/// Music, Patterns or Primes, with the controls that belong to the mode.
struct ModeSection: View {
    @Environment(Conductor.self) private var c

    var body: some View {
        Section {
            Picker("Mode", selection: Binding(get: { c.mode }, set: { c.setMode($0, autoStart: $0 != .voices) })) {
                ForEach(Mode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .helps(.mode)
            .accessibilityIdentifier("modePicker")
            if c.mode == .explore {
                HStack(spacing: 8) {
                    Button { c.goPattern(c.pattern - 1) } label: {
                        Image(systemName: "arrowtriangle.left.fill").frame(width: 40, height: 36)
                    }
                    .accessibilityLabel("Previous pattern")
                    Text(c.patternLabel)
                        .font(.footnote.monospaced())
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("patternLabel")
                    Button { c.goPattern(c.pattern + 1) } label: {
                        Image(systemName: "arrowtriangle.right.fill").frame(width: 40, height: 36)
                    }
                    .accessibilityLabel("Next pattern")
                    .accessibilityIdentifier("nextPattern")
                }
                .buttonStyle(.bordered)
                .helps(.pattern)
            }
            if c.mode == .primes {
                SliderRow(title: "Zeros", value: Binding(
                    get: { Double(Tables.zeroStops.firstIndex(of: c.s.zeros) ?? 6) },
                    set: { c.set(\.zeros, to: Tables.zeroStops[min(6, max(0, Int($0.rounded())))]) }),
                    range: 0...6, step: 1) { Primes.grouped(Tables.zeroStops[min(6, max(0, Int($0.rounded())))]) }
                    .helps(.zeros)
                VStack(alignment: .leading, spacing: 6) {
                    Text(c.primesLive).accessibilityIdentifier("primesLive")
                    Text(c.primesSummary).accessibilityIdentifier("primesSummary")
                }
                .font(.footnote).foregroundStyle(Theme.muted)
                .helps(.primes)
            }
        } header: {
            Text("Mode")
        } footer: {
            Text(hint)
        }
    }

    private var hint: String {
        switch c.mode {
        case .voices: "Music plays the four drifting voices. Patterns and Primes are for exploring the science."
        case .explore: "The four voices pause while you step through the patterns with the arrows."
        case .primes: "The four voices pause in this mode. Pace sets the counting speed and Tone sets the sound of the strikes."
        }
    }
}

struct VoicesSection: View {
    @Environment(Conductor.self) private var c

    var body: some View {
        Section {
            ForEach(0..<4, id: \.self) { i in
                VoiceRow(index: i)
                    .helps(.voice(i))
                    // The voices pause in Patterns and Primes, so they are shown dimmed there.
                    .opacity(c.mode == .voices ? 1 : 0.45)
            }
            Button("Reset colors") { c.resetColors() }
        } header: {
            Text("Voices")
        } footer: {
            Text("Each voice drifts to a nearby note on its own clock, so the four never line up the same way twice. Tap a color dot to change that voice's color.")
        }
    }
}

/// Eight notes of the scale to hold yourself, on top of whatever is playing.
struct PlayAlongSection: View {
    @Environment(Conductor.self) private var c

    var body: some View {
        Section {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(0..<8, id: \.self) { k in
                    KeyButton(index: k)
                }
            }
            .padding(.vertical, 4)
            ColorPicker("Color for notes you play", selection: Binding(
                get: { Color(hex: c.s.colors[4]) },
                set: { c.setColor(4, hex: $0.hex) }), supportsOpacity: false)
                .helps(.playColor)
        } header: {
            Text("Play along")
        } footer: {
            Text("Tap a note to hold it and tap again to let it fade. Up to four at once.")
        }
    }
}

struct KeyButton: View {
    @Environment(Conductor.self) private var c
    let index: Int

    var body: some View {
        let f = c.keyFreq(index), held = c.heldKeys.contains(index)
        let color = Color(hex: c.s.colors[4])
        Button { c.toggleKey(index) } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(String(index + 1)).font(.caption2.monospaced()).foregroundStyle(held ? Theme.sandInk.opacity(0.7) : Theme.muted)
                Text(c.s.tuning == .freq ? Fmt.hzNum(f) : c.s.noteName(f, cents: false))
                    .font(.footnote.monospaced().weight(.medium))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(held ? color : Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(held ? color : Color.white.opacity(0.18)))
            .foregroundStyle(held ? Theme.sandInk : Theme.text)
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel((held ? "Release " : "Hold ") + c.s.noteName(f) + ", " + Fmt.hz(f))
        .accessibilityAddTraits(held ? .isSelected : [])
        .accessibilityIdentifier("key-\(index + 1)")
    }
}

struct VoiceRow: View {
    @Environment(Conductor.self) private var c
    let index: Int

    var body: some View {
        let spec = VoiceSpec.all[index]
        let on = c.s.voices[index]
        let f = c.voiceFreq(index)
        let color = Color(hex: c.s.colors[index])
        HStack(spacing: 12) {
            ColorPicker(spec.name + " voice color", selection: Binding(
                get: { color },
                set: { c.setColor(index, hex: $0.hex) }), supportsOpacity: false)
                .labelsHidden()
                .opacity(on ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 1) {
                Text(spec.name).fontWeight(.medium)
                Text(Fmt.hz(f) + " · " + Tables.modeLabel(c.voiceDeg[index]) + (index == 0 && c.s.holdDrone ? " · held" : ""))
                    .font(.caption.monospaced()).foregroundStyle(Theme.muted).lineLimit(1)
            }
            .foregroundStyle(on ? Theme.text : Theme.muted)
            Spacer(minLength: 4)
            Text(on ? c.s.noteName(f) : "off")
                .font(.subheadline.monospaced().weight(.medium))
                .foregroundStyle(on ? Theme.text : Theme.muted)
                .lineLimit(1)
            Toggle(spec.name + " voice", isOn: Binding(get: { on }, set: { _ in c.toggleVoice(index) }))
                .labelsHidden()
                .tint(color)
        }
    }
}

struct SoundSection: View {
    @Environment(Conductor.self) private var c

    var body: some View {
        Section {
            Picker("Scale", selection: c.binding(\.scale)) {
                ForEach(ScaleID.allCases) { Text($0.label).tag($0) }
            }
            .helps(.scale)
            Picker("Tone", selection: c.binding(\.timbre)) {
                ForEach(TimbreID.allCases) { Text($0.label).tag($0) }
            }
            .helps(.tone)
            SliderRow(title: "Pace", value: c.binding(\.pace), range: 0.5...2, step: 0.1) { String(format: "%.1f×", $0) }
                .helps(.pace)
            SliderRow(title: "Volume", value: c.binding(\.volume), range: 0...1, step: 0.01, format: Fmt.percent)
                .helps(.volume)
            SliderRow(title: "Reverb", value: c.binding(\.reverb), range: 0...1, step: 0.01, format: Fmt.percent)
                .helps(.reverb)
        } header: {
            Text("Sound")
        }
        Section {
            Toggle("Binaural beat, for headphones", isOn: c.binding(\.binaural))
                .helps(.binaural)
            if c.s.binaural {
                SliderRow(title: "Beat rate", value: c.binding(\.beat), range: 1...40, step: 0.5) { Fmt.hzNum($0) + " Hz" }
                    .helps(.beat)
                SliderRow(title: "Beat level", value: c.binding(\.beatLevel), range: 0...1, step: 0.01, format: Fmt.percent)
                    .helps(.beatLevel)
            }
        } footer: {
            let f = c.s.binauralFreqs
            VStack(alignment: .leading, spacing: 6) {
                if c.s.binaural {
                    Text("Left ear \(Fmt.hz(f.left)), right ear \(Fmt.hz(f.right)). The \(Fmt.hzNum(c.s.beat)) Hz pulse between them is made by your hearing. Needs headphones.")
                }
                Text("A quiet pure tone in each ear, a few hertz apart. Studies disagree on whether binaural beats change brain waves, so Nodal Glass doesn't claim that they do.")
            }
        }
    }
}

struct TuningSection: View {
    @Environment(Conductor.self) private var c
    @State private var freqText = ""
    @State private var freqInvalid = false
    @FocusState private var freqFocused: Bool

    var body: some View {
        let fixed = c.s.scale.ratios != nil
        Section {
            Picker("Reference", selection: c.binding(\.tuning)) {
                ForEach(TuningID.allCases) { Text($0.label).tag($0) }
            }
            .helps(.tuning)
            if c.s.tuning == .freq {
                HStack {
                    Text("Frequency")
                    Spacer()
                    TextField("528", text: $freqText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .font(.body.monospacedDigit())
                        .frame(maxWidth: 110)
                        .focused($freqFocused)
                        .onSubmit(commitFrequency)
                        .accessibilityLabel("Frequency in hertz")
                    Text("Hz").foregroundStyle(Theme.muted)
                }
                .helps(.freq)
                if freqInvalid {
                    Text("Enter a frequency between 20 and 2,000 Hz.").font(.footnote).foregroundStyle(.red)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Solfeggio set").font(.subheadline).foregroundStyle(Theme.muted)
                    FlowLayout(spacing: 6) {
                        ForEach(Tables.solfeggio, id: \.self) { f in
                            Chip(title: String(Int(f)), selected: c.s.freq == f, monospaced: true) {
                                freqFocused = false
                                c.set(\.freq, to: f)
                            }
                            .accessibilityLabel("\(Int(f)) hertz")
                        }
                    }
                    Text("Nine frequencies that are popular in meditation music. They are here because many people enjoy them. Nodal Glass doesn't claim that any frequency treats or cures anything.")
                        .font(.footnote).foregroundStyle(Theme.muted)
                }
                .padding(.vertical, 4)
                .helps(.solfeggio)
            } else {
                Picker("Key", selection: c.binding(\.root)) {
                    ForEach(0..<12, id: \.self) { Text(Tables.noteNames[$0]).tag($0) }
                }
                .helps(.root)
            }
            HStack {
                Text("Intonation")
                Spacer(minLength: 16)
                Picker("Intonation", selection: c.binding(\.intonation)) {
                    ForEach(Intonation.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 190)
            }
            .disabled(fixed)
            .opacity(fixed ? 0.55 : 1)
            .helps(.intonation)
            Toggle("Hold the drone on the key note", isOn: c.binding(\.holdDrone))
                .helps(.hold)
        } header: {
            Text("Tuning")
        } footer: {
            Text(tuningHint)
        }
        .onAppear { freqText = Fmt.trimmed(c.s.freq) }
        .onChange(of: c.s.freq) { _, new in if !freqFocused { freqText = Fmt.trimmed(new); freqInvalid = false } }
        .onChange(of: freqFocused) { _, focused in if !focused { commitFrequency() } }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { freqFocused = false }
            }
        }
    }

    private func commitFrequency() {
        let v = Double(freqText.replacingOccurrences(of: ",", with: ".")) ?? .nan
        guard v >= 20 && v <= 2000 else { freqInvalid = true; return }
        freqInvalid = false
        let rounded = (v * 100).rounded() / 100
        c.set(\.freq, to: rounded)
        freqText = Fmt.trimmed(rounded)
    }

    /// What the current tuning means in plain words. A port of the web app's hint under the tuning controls.
    private var tuningHint: String {
        let s = c.s
        var parts: [String] = []
        if s.tuning == .a432 { parts.append("Every note sits about 32 cents below standard pitch.") }
        if s.tuning == .freq {
            let b = s.baseFreq
            let oct = Int((log2(s.freq / b)).rounded())
            let words = oct == 1 ? "an octave" : oct == 2 ? "two octaves" : oct == 3 ? "three octaves" : "\(oct) octaves"
            parts.append(oct == 0 ? "The key note is \(Fmt.hz(b))." : "The key note sounds at \(Fmt.hz(b)), \(words) below \(Fmt.hz(s.freq)).")
            if let d = (0..<16).first(where: { abs(s.degFreq($0) - s.freq) < 0.01 }) {
                let names = VoiceSpec.all.filter { d >= $0.lo && d <= $0.hi }.map(\.name)
                var text = "\(Fmt.hz(s.freq)) itself comes up in the \(names.joined(separator: " and ")) \(names.count > 1 ? "voices" : "voice")"
                if let key = Tables.keyDegrees.firstIndex(of: d) { text += " and on key \(key + 1)" }
                parts.append(text + ".")
            }
        }
        if s.scale == .plate { parts.append("Plate resonances already use whole-number ratios, so intonation has no effect.") }
        else if s.scale == .riemann { parts.append("Riemann zeros have their own fixed spacing, so intonation has no effect. The starting pitch is an artistic choice.") }
        else if s.intonation == .just { parts.append("Intervals use whole-number ratios, so held notes blend without a slow wobble.") }
        if s.holdDrone { parts.append("The drone stays on \(Fmt.hz(s.degFreq(0))).") }
        return parts.joined(separator: " ")
    }
}

struct VisualsSection: View {
    @Environment(Conductor.self) private var c

    var body: some View {
        Section {
            Picker("Plate", selection: c.binding(\.plate)) {
                ForEach(PlateID.allCases) { Text($0.label).tag($0) }
            }
            .helps(.plate)
            SliderRow(title: "Zoom", value: c.binding(\.zoom), range: 0.6...2.5, step: 0.05) { String(format: "%.2f×", $0) }
                .helps(.zoom)
            SliderRow(title: "Rotation", value: c.binding(\.rotation), range: -60...60, step: 1) {
                ($0 > 0 ? "+" : $0 < 0 ? "−" : "") + String(Int(abs($0))) + "°/min"
            }
            .helps(.rotation)
            SliderRow(title: "Shimmer", value: c.binding(\.shimmer), range: 0...3, step: 0.1) { String(format: "%.1f×", $0) }
                .helps(.shimmer)
            SliderRow(title: "Glass", value: c.binding(\.glass), range: 0...1.6, step: 0.05, format: Fmt.percent)
                .helps(.glass)
            SliderRow(title: "Sand lines", value: c.binding(\.lines), range: 1...12, step: 0.5) { String(format: "%.1f", $0) }
                .helps(.lines)
            Toggle("Real sand: one sand shared by all notes", isOn: c.binding(\.sand))
                .helps(.sand)
            Toggle("Show the note readout", isOn: c.binding(\.readout))
                .helps(.readout)
            Toggle("Keep the screen on while playing", isOn: c.binding(\.keepAwake))
                .helps(.keepAwake)
        } header: {
            Text("Visuals")
        } footer: {
            Text("The sound carries on when you lock the phone, and with the ring switch on silent.")
        }
    }
}

struct AboutSection: View {
    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text("Each note is tied to one vibration mode of an idealized square plate, written (m, n). Low notes get simple modes and high notes busier ones, the way real plates behave.")
                Text("The bright lines mark where sand would gather, at the places that stay still. The colored panes between them are the parts that move. Their slow pulsing is the standing wave's back-and-forth, slowed from hundreds of cycles a second to a few seconds.")
                Text("Choose the Plate resonances scale to hear each mode at its true relative pitch, proportional to m² + n². With several notes at once, real sand would blur into dots, so here each voice draws its own lines in its own color.")
                Text("The Riemann zeros scale keeps the spacing of the first 16 Riemann zeros, numbers deeply tied to the primes. Added together in large numbers, waves at these frequencies peak at the primes and their powers. The starting pitch and the patterns are an artistic choice, and no healing or hidden message is implied.")
                Text("Mode switches between the music, a tour of the 16 patterns one at a time, and a wave built from the Riemann zeros that jumps at the prime numbers. Real sand, under Visuals, shows what a single sand would do with several notes at once. The About box at the bottom of these controls explains whatever you tap.")
                Text("The binaural beat, under Sound, plays a quiet tone in each ear a few hertz apart, and through headphones your hearing turns the gap into a slow pulse. No effect on the brain is claimed.")
                Text("Nodal Glass is made for relaxation, meditation, creativity and curiosity. It is not a medical device, and it doesn't claim that any frequency treats or cures anything.")
                Text("A just-for-fun side project from Cryptix Security. It's free to use. Nothing you play or choose leaves this phone.")
            }
            .font(.footnote)
            .foregroundStyle(Theme.muted)
            .padding(.vertical, 4)
        } header: {
            Text("How it works")
        }

        // The app itself never goes online. These hand the address to the phone's browser.
        Section {
            Link(destination: AboutSection.guideURL) {
                LinkRow(title: "Guide and project page", detail: "On GitHub", symbol: "book")
            }
            .accessibilityIdentifier("link-guide")
            Link(destination: AboutSection.webAppURL) {
                LinkRow(title: "Nodal Glass in your browser", detail: "The full version, on any device", symbol: "safari")
            }
            .accessibilityIdentifier("link-web")
        } header: {
            Text("More")
        } footer: {
            Text("These open in your browser.")
        }
    }

    static let guideURL = URL(string: "https://github.com/Cryptix-Security/fun-nodal-standing-wave")!
    static let webAppURL = URL(string: "https://cryptix-security.github.io/fun-nodal-standing-wave/")!
}

private struct LinkRow: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).frame(width: 24).foregroundStyle(Theme.sand)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                Text(detail).font(.footnote).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
        }
        .contentShape(Rectangle())
    }
}

extension Fmt {
    /// A typed-in frequency without trailing zeros: 528, 432.5, 417.25.
    static func trimmed(_ v: Double) -> String {
        var s = String(format: "%.2f", v)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }
}
