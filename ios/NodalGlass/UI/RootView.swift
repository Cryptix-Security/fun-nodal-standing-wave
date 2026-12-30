import SwiftUI

/// The whole screen: the plate, with the controls in a sheet over its lower part.
struct RootView: View {
    @Environment(Conductor.self) private var c
    @Environment(\.scenePhase) private var scenePhase
    @State private var showControls = true
    @State private var detent: PresentationDetent = .medium
    /// How much of the screen the sheet was measured to cover at its smallest and its half size.
    @State private var peekCover: CGFloat?
    @State private var halfCover: CGFloat?
    @State private var chromeVisible = true
    @State private var chromeToken = 0
    @State private var pinchStart: Double?

    /// The sheet's smallest size: just the title and the Start button.
    private static let peek = PresentationDetent.height(92)

    var body: some View {
        GeometryReader { geo in
            let fullHeight = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
            let cover = coveredHeight(fullHeight)
            ZStack {
                PlateView(conductor: c, cover: cover, paused: scenePhase == .background)
                    .ignoresSafeArea()
                    .gesture(pinch)
                    .onTapGesture { plateTapped() }
                    .accessibilityLabel("Animated plate pattern. Each sounding note draws its own vibration mode in its own color.")
                    .accessibilityAddTraits(.isImage)

                if c.mode == .primes {
                    // The number strip lies along the bottom of the part of the picture the controls leave showing.
                    PrimesStrip(conductor: c)
                        .frame(height: min(190, max(96, (fullHeight - cover) * 0.3)))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, max(0, cover - geo.safeAreaInsets.bottom))
                        .ignoresSafeArea(edges: cover > 0 ? .horizontal : [.horizontal, .bottom])
                        .transition(.opacity)
                }

                if !c.started {
                    Button { c.start() } label: {
                        Label("Start the sound", systemImage: "play.fill")
                            .font(.headline)
                            .padding(.horizontal, 22).padding(.vertical, 13)
                            .background(Theme.overlay, in: Capsule())
                            .overlay(Capsule().strokeBorder(Theme.sand))
                            .foregroundStyle(Theme.text)
                    }
                    .accessibilityIdentifier("startOverlay")
                    .offset(y: -(cover - geo.safeAreaInsets.bottom + geo.safeAreaInsets.top) / 2)
                    .transition(.opacity)
                }
            }
            .overlay(alignment: .topLeading) { readout.padding(.leading, 12).padding(.top, 4) }
            .overlay(alignment: .topTrailing) { recordingBadge.padding(.trailing, 12).padding(.top, 4) }
            .overlay(alignment: .top) { toast.padding(.top, 8) }
            .overlay(alignment: .bottom) { if !showControls { floatingBar.padding(.bottom, 8) } }
            .animation(.easeOut(duration: 0.25), value: c.started)
            .animation(.easeOut(duration: 0.2), value: c.toast)
            .animation(.easeOut(duration: 0.3), value: c.mode)
            .animation(.easeInOut(duration: 0.4), value: chromeVisible)
        }
        .background(Theme.ink.ignoresSafeArea())
        .sheet(isPresented: $showControls) {
            ControlsSheet { sheetMeasured($0, screen: $1) }
                .environment(c)
                .presentationDetents([Self.peek, .medium, .large], selection: $detent)
                .presentationBackgroundInteraction(.enabled)
                .presentationContentInteraction(.scrolls)
                .presentationDragIndicator(.visible)
        }
        .onChange(of: showControls) { _, shown in if !shown { pokeChrome() } }
        .onChange(of: scenePhase) { _, phase in
            // In the background no picture can be drawn, so a recording ends there.
            if phase == .background { c.leftForeground() } else if phase != .active { c.saveNow() }
        }
    }

    /// How much of the bottom of the screen the sheet covers, so the plate can center itself above it.
    private func coveredHeight(_ fullHeight: CGFloat) -> CGFloat {
        guard showControls else { return 0 }
        if detent == Self.peek { return peekCover ?? 92 }
        // At full height the plate is hidden anyway, so it stays where it was at half height.
        return halfCover ?? fullHeight * 0.5
    }

    /// The sheet reports its real size once it settles. Which size it is settling at is told from the number itself.
    private func sheetMeasured(_ covered: CGFloat, screen: CGFloat) {
        // The largest reading is kept: while another sheet slides over this one the system
        // shrinks it a little for a moment, and that is not where it rests.
        if covered > 60 && covered < 200 { peekCover = max(peekCover ?? 0, covered) }
        else if covered > screen * 0.35 && covered < screen * 0.7 { halfCover = max(halfCover ?? 0, covered) }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStart ?? c.s.zoom
                pinchStart = start
                c.set(\.zoom, to: min(2.5, max(0.6, (start * value.magnification * 20).rounded() / 20)))
            }
            .onEnded { _ in pinchStart = nil }
    }

    private func plateTapped() {
        c.helpKey = .idle
        if showControls {
            if detent != Self.peek { detent = Self.peek }
        } else {
            pokeChrome()
        }
    }

    /// Shows the floating buttons, then lets them fade so nothing is left on the picture.
    private func pokeChrome() {
        chromeVisible = true
        chromeToken += 1
        let token = chromeToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if chromeToken == token { chromeVisible = false } }
    }

    private var floatingBar: some View {
        HStack(spacing: 12) {
            Button { c.toggleRun(); pokeChrome() } label: {
                Label(c.running ? "Stop" : "Start", systemImage: c.running ? "stop.fill" : "play.fill")
                    .padding(.horizontal, 8).frame(minHeight: 32)
            }
            Button { showControls = true; detent = .medium } label: {
                Label("Controls", systemImage: "slider.horizontal.3")
                    .padding(.horizontal, 8).frame(minHeight: 32)
            }
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(Theme.text)
        .opacity(chromeVisible ? 1 : 0)
        .allowsHitTesting(chromeVisible)
    }

    @ViewBuilder private var readout: some View {
        if c.s.readout && !c.readout.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(c.readout) { row in
                    HStack(spacing: 8) {
                        Circle().fill(Color(hex: row.color)).frame(width: 8, height: 8)
                        Text(row.note)
                        Text(row.detail).foregroundStyle(Theme.muted)
                    }
                    .font(.caption.monospaced())
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .background(Theme.overlay, in: RoundedRectangle(cornerRadius: 6))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// Shows on the picture while a video is being recorded. It is not part of the video.
    @ViewBuilder private var recordingBadge: some View {
        if c.recording {
            HStack(spacing: 8) {
                Circle().fill(Color(red: 0.88, green: 0.3, blue: 0.27)).frame(width: 9, height: 9)
                Text("REC " + c.recClock)
            }
            .font(.caption.monospaced())
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Theme.overlay, in: RoundedRectangle(cornerRadius: 6))
            .foregroundStyle(Theme.text)
            .allowsHitTesting(false)
            .accessibilityLabel("Recording, " + c.recClock)
        }
    }

    @ViewBuilder private var toast: some View {
        if let text = c.toast {
            Text(text)
                .font(.subheadline)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Theme.overlay, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.18)))
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 16)
                .transition(.opacity)
                .allowsHitTesting(false)
        }
    }
}
