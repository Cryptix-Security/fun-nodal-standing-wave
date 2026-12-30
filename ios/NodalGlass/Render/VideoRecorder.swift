import AVFoundation
import CoreVideo
import Metal

/// Writes a video file of the plate, with its sound.
///
/// The picture is drawn a second time for each recorded frame, at the video's own size, straight into
/// the frame the encoder reads. So the video is exactly the chosen size whatever the phone's screen is
/// showing, and the controls and note readout are never in it. The sound is what the phone is playing.
final class VideoRecorder {
    struct Result: Equatable {
        var url: URL
        /// Seconds.
        var duration: Double
        var bytes: Int
        var width: Int, height: Int, fps: Int
        /// True once the share sheet has been opened for it, which is as close as the app gets to knowing it was saved.
        var shared = false
    }

    enum Failure: Error { case cannotCreateFile, cannotStart }

    /// All writing happens here, in order.
    private let queue = DispatchQueue(label: "nodal-glass.recorder")
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var textureCache: CVMetalTextureCache?

    private(set) var isRecording = false
    private(set) var width = 0, height = 0, fps = 30
    private var startTime = 0.0
    private var nextFrameTime = 0.0

    // Touched only on `queue`.
    private var accepting = false
    private var lastVideoTime = 0.0
    private(set) var framesWritten = 0
    private var audioFormat: CMAudioFormatDescription?
    private var audioRate = 0.0
    private var audioAnchor: Double?
    private var audioFrames: Int64 = 0

    /// Where recordings are kept until they are saved or discarded.
    static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Recordings", isDirectory: true)

    /// Removes every unsaved recording.
    static func clearFolder() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Starts a recording. `time` is the moment it begins, on the same clock as the frame and sound times that follow.
    func start(device: MTLDevice, width: Int, height: Int, fps: Int, videoBitrate: Int, at time: Double) throws {
        guard !isRecording else { return }
        Self.clearFolder()
        do { try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true) } catch { throw Failure.cannotCreateFile }
        let url = Self.folder.appendingPathComponent("recording-\(UUID().uuidString).mp4")
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { throw Failure.cannotCreateFile }

        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: videoBitrate,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalKey: fps * 2,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ]
        ])
        video.expectsMediaDataInRealTime = true
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferMetalCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()
        ])
        let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 192_000
        ])
        audio.expectsMediaDataInRealTime = true
        guard writer.canAdd(video), writer.canAdd(audio) else { throw Failure.cannotStart }
        writer.add(video); writer.add(audio)

        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache)
        guard let cache, writer.startWriting() else { throw Failure.cannotStart }
        writer.startSession(atSourceTime: CMTime(seconds: time, preferredTimescale: 60000))

        self.writer = writer; videoInput = video; audioInput = audio; self.adaptor = adaptor; textureCache = cache
        self.width = width; self.height = height; self.fps = fps
        startTime = time; nextFrameTime = time
        queue.sync {
            accepting = true; lastVideoTime = time; framesWritten = 0
            audioFormat = nil; audioAnchor = nil; audioFrames = 0
        }
        isRecording = true
    }

    /// True if the next frame of the video is due at time `t`.
    func wantsFrame(at t: Double) -> Bool {
        isRecording && t >= nextFrameTime - 0.004
    }

    /// Draws one frame of the video. `uniforms` is what the shader needs, already set for the video's size.
    func encodeFrame(at t: Double, commandQueue: MTLCommandQueue, pipeline: MTLRenderPipelineState, uniforms: [Float]) {
        guard wantsFrame(at: t), let adaptor, let pool = adaptor.pixelBufferPool, let textureCache else { return }
        let interval = 1 / Double(fps)
        nextFrameTime = max(nextFrameTime + interval, t - interval / 2)

        var pixels: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixels)
        var wrapped: CVMetalTexture?
        guard let pixels,
              CVMetalTextureCacheCreateTextureFromImage(kCFAllocatorDefault, textureCache, pixels, nil, .bgra8Unorm, width, height, 0, &wrapped) == kCVReturnSuccess,
              let wrapped, let texture = CVMetalTextureGetTexture(wrapped),
              let buffer = commandQueue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        uniforms.withUnsafeBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        // The encoder may only read the frame once the graphics chip has finished drawing it.
        buffer.addCompletedHandler { [weak self] _ in
            _ = wrapped
            self?.queue.async { self?.append(pixels, at: t) }
        }
        buffer.commit()
    }

    private func append(_ pixels: CVPixelBuffer, at t: Double) {
        guard accepting, let adaptor, let videoInput, videoInput.isReadyForMoreMediaData, t > lastVideoTime || framesWritten == 0 else { return }
        if adaptor.append(pixels, withPresentationTime: CMTime(seconds: t, preferredTimescale: 60000)) {
            lastVideoTime = t
            framesWritten += 1
        }
    }

    /// Adds sound. `hostTime` is when this buffer plays, if the phone says; otherwise it is taken to be playing now.
    /// Safe to call from the audio system's own thread.
    func appendAudio(_ buffer: AVAudioPCMBuffer, hostTime: Double?, now: Double) {
        guard isRecording, let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        let frames = Int(buffer.frameLength), rate = buffer.format.sampleRate
        let channelCount = Int(buffer.format.channelCount)
        // Copy the samples out now, left and right side by side: the buffer is reused as soon as this returns.
        var samples = [Float](repeating: 0, count: frames * 2)
        let l = channels[0], r = channelCount > 1 ? channels[1] : channels[0]
        for i in 0..<frames { samples[2 * i] = l[i]; samples[2 * i + 1] = r[i] }
        let arrival = hostTime ?? (now - Double(frames) / rate)
        queue.async { [weak self] in self?.append(samples, frames: frames, rate: rate, arrival: arrival) }
    }

    private func append(_ samples: [Float], frames: Int, rate: Double, arrival: Double) {
        guard accepting, let audioInput else { return }
        if audioFormat == nil || audioRate != rate {
            var description = AudioStreamBasicDescription(
                mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
                mBytesPerPacket: 8, mFramesPerPacket: 1, mBytesPerFrame: 8, mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
            var format: CMAudioFormatDescription?
            CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &description, layoutSize: 0, layout: nil,
                                           magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
            audioFormat = format; audioRate = rate
            audioAnchor = nil; audioFrames = 0
        }
        // The first buffer fixes the start. After that each one follows the last exactly, so there are no gaps or overlaps.
        if audioAnchor == nil { audioAnchor = arrival; audioFrames = 0 }
        guard let audioFormat, let audioAnchor else { return }
        let time = CMTime(seconds: audioAnchor, preferredTimescale: 60000) + CMTime(value: audioFrames, timescale: CMTimeScale(rate))
        audioFrames += Int64(frames)
        guard audioInput.isReadyForMoreMediaData else { return }

        let byteCount = frames * 8
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: byteCount,
                                                 blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
                                                 dataLength: byteCount, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == kCMBlockBufferNoErr,
              let block else { return }
        samples.withUnsafeBytes { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: byteCount) }
        var sample: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: audioFormat,
                                                            sampleCount: frames, presentationTimeStamp: time, packetDescriptions: nil,
                                                            sampleBufferOut: &sample)
        if let sample { audioInput.append(sample) }
    }

    /// Ends the recording and hands back the finished file, or nil if nothing usable was written.
    /// `completion` is called on the main thread.
    func finish(completion: @escaping (Result?) -> Void) {
        guard isRecording, let writer else { completion(nil); return }
        isRecording = false
        let width = width, height = height, fps = fps, start = startTime
        queue.async { [self] in
            accepting = false
            let frames = framesWritten, end = lastVideoTime + 1 / Double(fps)
            videoInput?.markAsFinished()
            audioInput?.markAsFinished()
            writer.finishWriting { [self] in
                let url = writer.outputURL
                let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
                let bytes = (attributes?[.size] as? NSNumber)?.intValue ?? 0
                let ok = writer.status == .completed && frames > 0 && bytes > 0
                DispatchQueue.main.async { [self] in
                    self.writer = nil; videoInput = nil; audioInput = nil; adaptor = nil; textureCache = nil
                    if !ok { try? FileManager.default.removeItem(at: url) }
                    completion(ok ? Result(url: url, duration: end - start, bytes: bytes, width: width, height: height, fps: fps) : nil)
                }
            }
        }
    }
}
