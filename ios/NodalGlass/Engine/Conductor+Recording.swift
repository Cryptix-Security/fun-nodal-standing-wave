import AVFoundation
import Metal
import QuartzCore

/// What a recording in progress remembers.
struct RecordingState {
    /// The settings the recording was started with: they cannot change while it runs.
    var frame: FrameID = .p1080
    var fps = 30
    var fade = false
    var startedAt = 0.0
    /// Until this time, a second tap on Record replaces a recording that has not been saved.
    var replaceArmedUntil = 0.0
    /// The master fade of picture and sound: from one level to another, starting at `t0`, over `duration` seconds.
    var fadeFrom = 1.0, fadeTo = 1.0, fadeT0 = 0.0, fadeDuration = 0.0
    /// Counts recordings, so a late callback from an old one is ignored.
    var token = 0
}

/// Recording a video of the plate with its sound. A port of the web app's recorder, built on the
/// phone's own video encoder.
extension Conductor {
    // MARK: Master fade (picture and sound together)

    func fadeValue(_ t: Double) -> Double {
        guard rec.fadeDuration > 0 else { return rec.fadeTo }
        return rec.fadeFrom + (rec.fadeTo - rec.fadeFrom) * min(1, max(0, (t - rec.fadeT0) / rec.fadeDuration))
    }

    private func setFade(to level: Double, over seconds: Double) {
        let t = now()
        rec.fadeFrom = seconds > 0 ? fadeValue(t) : level
        rec.fadeTo = level; rec.fadeT0 = t; rec.fadeDuration = seconds
        audio.core.setFade(to: level, over: seconds)
    }

    // MARK: Sizes and names

    /// Video bits per second for the chosen frame, frame rate and quality.
    var recordingBitrate: Int {
        Int((s.frame.bitrate * (s.fps == 60 ? 1.5 : 1) * (s.quality == .high ? 1.6 : 1)).rounded())
    }

    /// "8 Mbps video · about 61 MB a minute"
    var recordingEstimate: String {
        let vb = Double(recordingBitrate), perMinute = (vb + 192e3) * 60 / 8
        let mbps = vb.truncatingRemainder(dividingBy: 1e6) == 0 ? String(Int(vb / 1e6)) : String(format: "%.1f", vb / 1e6)
        var text = mbps + " Mbps video · about " + RecordingFormat.bytes(perMinute) + " a minute"
        if s.autostop > 0 { text += " · " + RecordingFormat.bytes(perMinute * Double(s.autostop)) + " for \(s.autostop) min" }
        return text
    }

    /// "nodal-glass-a432-minor-penta-20261230-1405.mp4"
    private func recordingName(at date: Date = Date()) -> String {
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMdd-HHmm"
        var tag = s.tuning == .freq ? Fmt.hzNum(s.freq).replacingOccurrences(of: ".", with: "_") + "hz-" : s.tuning == .a432 ? "a432-" : ""
        if s.intonation == .just && s.scale.steps != nil { tag += "just-" }
        let what = mode == .primes ? "primes" : mode == .explore ? "patterns" : s.scale.rawValue
        return "nodal-glass-" + tag + what + "-" + stamp.string(from: date) + ".mp4"
    }

    // MARK: Start and stop

    func toggleRecording() {
        helpKey = .record
        if recording { requestStopRecording() } else { startRecording() }
    }

    func startRecording() {
        guard !recording else { return }
        if let last = recResult, !last.shared, now() > rec.replaceArmedUntil {
            rec.replaceArmedUntil = now() + 5
            show(toast: "Your last recording isn’t saved yet. Tap Record again to replace it.")
            return
        }
        rec.replaceArmedUntil = 0
        guard let device = MTLCreateSystemDefaultDevice() else {
            show(toast: "Recording could not start on this phone.")
            return
        }
        if !running { start() }
        if !audioOK { show(toast: "Sound is not available, so the video would be silent.") }
        discardRecording()
        rec.frame = s.frame; rec.fps = s.fps; rec.fade = s.fade
        let t = now()
        do {
            try recorder.start(device: device, width: s.frame.width, height: s.frame.height, fps: s.fps,
                               videoBitrate: recordingBitrate, at: t)
        } catch {
            show(toast: "Recording could not start. The phone may be out of space.")
            return
        }
        let recorder = recorder
        audio.installOutputTap(bufferSize: 4096) { buffer, time in
            let host = time.isHostTimeValid ? AVAudioTime.seconds(forHostTime: time.hostTime) : nil
            recorder.appendAudio(buffer, hostTime: host, now: CACurrentMediaTime())
        }
        rec.token += 1
        rec.startedAt = t
        recording = true
        recStopping = false
        if rec.fade { setFade(to: 0, over: 0); setFade(to: 1, over: 3) }
        refreshRecordingClock(t)
        updateIdleTimer()
    }

    /// Ends the recording, after its fade-out if it has one.
    func requestStopRecording() {
        guard recording, !recStopping else { return }
        recStopping = true
        if rec.fade {
            setFade(to: 0, over: 3)
            let token = rec.token
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.15) { [weak self] in
                MainActor.assumeIsolated { if self?.rec.token == token { self?.finishRecording() } }
            }
        } else {
            finishRecording()
        }
    }

    /// Ends the recording at once. No picture can be drawn once the app leaves the screen, so this is called then.
    func finishRecording() {
        guard recording, recorder.isRecording else { return }
        recStopping = true
        audio.removeOutputTap()
        let name = recordingName(), token = rec.token, faded = rec.fade
        recorder.finish { [weak self] result in
            MainActor.assumeIsolated {
                guard let self, self.rec.token == token else { return }
                self.recording = false
                self.recStopping = false
                if faded { self.setFade(to: 1, over: self.running ? 2 : 0) }
                self.updateIdleTimer()
                guard var result else {
                    self.show(toast: "Nothing was captured. Keep Nodal Glass on screen and try again.")
                    return
                }
                // Give the file its proper name, so it carries it into Photos, Files or YouTube.
                let named = result.url.deletingLastPathComponent().appendingPathComponent(name)
                if (try? FileManager.default.moveItem(at: result.url, to: named)) != nil { result.url = named }
                self.recResult = result
            }
        }
    }

    func discardRecording() {
        guard let old = recResult else { return }
        recResult = nil
        try? FileManager.default.removeItem(at: old.url)
    }

    /// The share sheet was opened for the finished video.
    func markRecordingShared() {
        recResult?.shared = true
    }

    /// The app left the screen. A recording cannot go on without the picture, so it ends here.
    func leftForeground() {
        saveNow()
        if recording {
            finishRecording()
            show(toast: "Recording stopped, because Nodal Glass left the screen.")
        }
    }

    func checkAutoStop(_ t: Double) {
        guard recording, !recStopping, s.autostop > 0 else { return }
        if t - rec.startedAt >= Double(s.autostop) * 60 - (rec.fade ? 3 : 0) { requestStopRecording() }
    }

    func refreshRecordingClock(_ t: Double) {
        let text = RecordingFormat.time(t - rec.startedAt)
        if text != recClock { recClock = text }
    }

    /// What the renderer needs to draw one frame of the video: the screen's own numbers, re-aimed at the video's size.
    func recordingUniforms(from screen: [Float]) -> [Float] {
        var u = screen
        let w = Float(recorder.width), h = Float(recorder.height)
        u[0] = w; u[1] = h; u[2] = 0; u[3] = 0
        u[10] = min(w, h) * u[4] * 0.55
        return u
    }
}

/// How sizes and times are written in the Record section.
enum RecordingFormat {
    static func bytes(_ b: Double) -> String {
        if b >= 1e9 { return String(format: "%.1f GB", b / 1e9) }
        if b >= 1e6 { return String(Int((b / 1e6).rounded())) + " MB" }
        return String(max(1, Int((b / 1e3).rounded()))) + " KB"
    }

    /// 75 seconds as "01:15", and an hour and five seconds as "1:00:05".
    static func time(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        let h = s / 3600, m = (s % 3600) / 60, x = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, x) : String(format: "%02d:%02d", m, x)
    }
}
