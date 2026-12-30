import AVKit
import SwiftUI

/// Recording a video of the pattern with its sound, sized for YouTube.
struct RecordSection: View {
    @Environment(Conductor.self) private var c

    var body: some View {
        Section {
            Picker("Frame", selection: c.binding(\.frame)) {
                ForEach(FrameID.allCases) { Text($0.label).tag($0) }
            }
            .disabled(c.recording)
            .helps(.frame)
            HStack {
                Text("Frame rate")
                Spacer(minLength: 16)
                Picker("Frame rate", selection: c.binding(\.fps)) {
                    Text("30 fps").tag(30)
                    Text("60 fps").tag(60)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 190)
            }
            .disabled(c.recording)
            .helps(.fps)
            Picker("Quality", selection: c.binding(\.quality)) {
                ForEach(Quality.allCases) { Text($0.label).tag($0) }
            }
            .disabled(c.recording)
            .helps(.quality)
            Picker("Stop after", selection: c.binding(\.autostop)) {
                ForEach(Tables.autoStops, id: \.self) { minutes in
                    Text(minutes == 0 ? "When I press stop" : minutes == 1 ? "1 minute" : "\(minutes) minutes").tag(minutes)
                }
            }
            .helps(.autostop)
            Toggle("Fade in and out over 3 seconds", isOn: c.binding(\.fade))
                .disabled(c.recording)
                .helps(.fade)
            Text(c.recordingEstimate)
                .font(.caption.monospaced()).foregroundStyle(Theme.muted)
                .accessibilityIdentifier("recordEstimate")
            Button { c.toggleRecording() } label: {
                HStack(spacing: 10) {
                    Circle().fill(Color(red: 0.88, green: 0.3, blue: 0.27)).frame(width: 11, height: 11)
                    Text(c.recStopping ? "Finishing…" : c.recording ? "Stop recording" : "Record")
                        .fontWeight(.semibold)
                    if c.recording { Text(c.recClock).font(.body.monospacedDigit()).foregroundStyle(Theme.muted) }
                }
                .frame(maxWidth: .infinity, minHeight: 30)
            }
            .disabled(c.recStopping)
            .accessibilityIdentifier("recordButton")
            if let result = c.recResult {
                RecordingResultView(result: result)
                    .id(result.url)
            }
        } header: {
            Text("Record for YouTube")
        } footer: {
            Text("The video is drawn at the size you choose, with sound, whatever shape the phone’s screen is. The controls and note readout are left out. Keep Nodal Glass on screen and the phone unlocked while recording.")
        }
    }
}

/// The finished video: a preview, its details, and what to do with it.
struct RecordingResultView: View {
    @Environment(Conductor.self) private var c
    let result: VideoRecorder.Result
    @State private var player: AVPlayer?
    @State private var sharing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VideoPlayer(player: player)
                .aspectRatio(CGFloat(result.width) / CGFloat(result.height), contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: 240)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .accessibilityLabel("Preview of the recorded video")
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
                row("File", result.url.lastPathComponent)
                row("Length", RecordingFormat.time(result.duration))
                row("Size", RecordingFormat.bytes(Double(result.bytes)))
                row("Format", "MP4 · H.264 · \(result.width)×\(result.height) · \(result.fps) fps")
            }
            .font(.caption.monospaced())
        }
        .padding(.vertical, 4)
        .onAppear { if player == nil { player = AVPlayer(url: result.url) } }
        .onDisappear { player?.pause() }

        Button { player?.pause(); sharing = true } label: { Label("Save or share video", systemImage: "square.and.arrow.up") }
            .accessibilityIdentifier("saveVideo")
            .sheet(isPresented: $sharing) {
                // Once it has been saved or sent somewhere, recording again no longer asks first.
                ActivitySheet(items: [result.url]) { completed in if completed { c.markRecordingShared() } }
                    .presentationDetents([.medium, .large])
                    .ignoresSafeArea()
            }
        Button("Discard", role: .destructive) { c.discardRecording() }
        Text("Choose Save Video to put it in Photos, or Save to Files. YouTube takes MP4 files: in the YouTube app choose Create, then Upload a video.")
            .font(.footnote).foregroundStyle(Theme.muted)
    }

    private func row(_ name: String, _ value: String) -> some View {
        GridRow {
            Text(name).foregroundStyle(Theme.muted)
            Text(value).lineLimit(2).minimumScaleFactor(0.8)
        }
    }
}

/// The system's share sheet: Save Video, Save to Files, Messages, Copy and the rest.
struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]
    var onDone: (_ completed: Bool) -> Void = { _ in }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in onDone(completed) }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// A fixed space at the bottom of the controls that explains whatever was last tapped or changed.
struct AboutBox: View {
    @Environment(Conductor.self) private var c

    var body: some View {
        let open = c.s.help
        let title = Help.title(c.helpKey, c)
        VStack(alignment: .leading, spacing: 6) {
            Button { c.set(\.help, to: !open) } label: {
                HStack(spacing: 8) {
                    Text("About").font(.caption2.weight(.semibold)).textCase(.uppercase).tracking(0.8).foregroundStyle(Theme.muted)
                    Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 8)
                    Image(systemName: open ? "chevron.down" : "chevron.up")
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("About: " + title)
            .accessibilityHint(open ? "Hides the explanation" : "Shows the explanation")
            .accessibilityIdentifier("aboutBox")
            if open {
                ScrollView {
                    Text(Help.body(c.helpKey, c))
                        .font(.footnote)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("aboutBody")
                }
                .frame(height: 104)
                .id(title)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}
