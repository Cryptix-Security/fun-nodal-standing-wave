import AVFoundation

/// Connects the synth to the phone's audio system: an AVAudioEngine with one source node that pulls
/// its samples from `SynthCore`. Also owns the audio session, so the sound keeps playing with the
/// screen locked and with the ring switch on silent.
final class AudioEngine {
    static let sampleRate = 48000.0

    let core = SynthCore(sampleRate: AudioEngine.sampleRate)
    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: AudioEngine.sampleRate, channels: 2)!
    private let offline: Bool
    private var idleStop: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []

    /// The system took the sound away (a phone call, another app), or headphones were unplugged.
    var onInterrupted: (() -> Void)?
    /// The interruption ended and the system suggests carrying on.
    var onResume: (() -> Void)?
    /// The audio hardware changed (new route, new sample rate) and the engine stopped itself.
    var onConfigurationChange: (() -> Void)?

    /// `offline` builds the same graph but renders on demand instead of to the speaker, for tests.
    init(offline: Bool = false) {
        self.offline = offline
        let core = self.core
        let source = AVAudioSourceNode(format: format) { _, _, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard buffers.count >= 2, let l = buffers[0].mData, let r = buffers[1].mData else { return noErr }
            core.render(frames: Int(frameCount),
                        left: l.assumingMemoryBound(to: Float.self),
                        right: r.assumingMemoryBound(to: Float.self))
            return noErr
        }
        if offline {
            try? engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        if !offline { observeSession() }
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    var isRunning: Bool { engine.isRunning }

    /// Starts the sound. Returns false if the phone would not give us audio.
    @discardableResult
    func start() -> Bool {
        idleStop?.cancel(); idleStop = nil
        if engine.isRunning { return true }
        do {
            if !offline {
                let session = AVAudioSession.sharedInstance()
                // Playback: sounds with the ring switch on silent, and carries on in the background.
                try session.setCategory(.playback, mode: .default)
                try session.setActive(true)
            }
            core.reset()
            engine.prepare()
            try engine.start()
            return true
        } catch {
            return false
        }
    }

    /// Shuts the engine down once the last notes and the reverb have died away, so a stopped app
    /// is truly silent and idle rather than playing silence in the background.
    func stopWhenQuiet(after seconds: TimeInterval = 9) {
        idleStop?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.stopNow() }
        idleStop = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func stopNow() {
        idleStop?.cancel(); idleStop = nil
        guard engine.isRunning else { return }
        engine.stop()
        if !offline { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }

    /// Offline engines only: renders `seconds` of sound and returns the left and right channels.
    func renderOffline(seconds: Double) -> (left: [Float], right: [Float]) {
        precondition(offline)
        let total = Int(seconds * Self.sampleRate)
        var left = [Float](), right = [Float]()
        left.reserveCapacity(total); right.reserveCapacity(total)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4096) else { return (left, right) }
        while left.count < total {
            let n = AVAudioFrameCount(min(4096, total - left.count))
            guard let status = try? engine.renderOffline(n, to: buffer), status == .success,
                  let data = buffer.floatChannelData else { break }
            let count = Int(buffer.frameLength)
            left.append(contentsOf: UnsafeBufferPointer(start: data[0], count: count))
            right.append(contentsOf: UnsafeBufferPointer(start: data[1], count: count))
        }
        return (left, right)
    }

    /// Taps the engine's final mix: what is really being played. The video recorder takes its sound from here,
    /// and so does the debug probe. There is one tap, so a new one replaces the last.
    func installOutputTap(bufferSize: AVAudioFrameCount, _ block: @escaping (AVAudioPCMBuffer, AVAudioTime) -> Void) {
        let mixer = engine.mainMixerNode
        mixer.removeTap(onBus: 0)
        mixer.installTap(onBus: 0, bufferSize: bufferSize, format: mixer.outputFormat(forBus: 0)) { buffer, time in block(buffer, time) }
    }

    func removeOutputTap() {
        engine.mainMixerNode.removeTap(onBus: 0)
    }

    private func observeSession() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .began {
                self?.onInterrupted?()
            } else if let optRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
                      AVAudioSession.InterruptionOptions(rawValue: optRaw).contains(.shouldResume) {
                self?.onResume?()
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: .main) { [weak self] note in
            // Headphones pulled out: stop rather than carry on through the speaker.
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            self?.onInterrupted?()
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.onConfigurationChange?()
        })
    }
}
