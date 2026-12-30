import AVFoundation
import Metal
import XCTest
@testable import NodalGlass

/// Records a short video the way the app does, then opens the file and checks what is in it.
@MainActor
final class VideoRecorderTests: XCTestCase {
    func testRecordsPictureAndSoundAtTheChosenSize() async throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let pipeline = PlateRenderer.makePipeline(device: device, pixelFormat: .bgra8Unorm) else {
            throw XCTSkip("no graphics device here")
        }
        // A conductor supplies real frames: the four voices on the default mandala.
        let clock = ClockBox()
        let conductor = Conductor(audio: AudioEngine(offline: true), store: nil, reduceMotion: false,
                                  now: { clock.t }, autoTick: false)
        var uniforms = [Float](repeating: 0, count: 160)

        let recorder = conductor.recorder
        let start = clock.t, fps = 30, seconds = 2.0
        try recorder.start(device: device, width: 1280, height: 720, fps: fps, videoBitrate: 5_000_000, at: start)
        XCTAssertTrue(recorder.isRecording)

        // A 330 Hz tone, handed over in the same kind of buffers the phone's audio system gives.
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        var phase = 0.0
        func tone(frames: Int) -> AVAudioPCMBuffer {
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))!
            buffer.frameLength = AVAudioFrameCount(frames)
            for i in 0..<frames {
                let v = Float(0.25 * sin(phase))
                buffer.floatChannelData![0][i] = v
                buffer.floatChannelData![1][i] = v
                phase += 2 * .pi * 330 / 48000
            }
            return buffer
        }

        for frame in 0..<Int(seconds * Double(fps)) {
            let t = start + Double(frame) / Double(fps)
            clock.t = t
            conductor.fillFrame(t: t, dt: 1 / Double(fps), width: 1206, height: 2622, centerUp: 0, into: &uniforms)
            // Drawn at 60 a second, as the screen is: the recorder takes every other one.
            for half in 0..<2 {
                let now = t + Double(half) / 60
                if recorder.wantsFrame(at: now) {
                    recorder.encodeFrame(at: now, commandQueue: queue, pipeline: pipeline, uniforms: conductor.recordingUniforms(from: uniforms))
                }
            }
            recorder.appendAudio(tone(frames: 1600), hostTime: t, now: t)
            try await Task.sleep(nanoseconds: 12_000_000)
        }
        let finished = expectation(description: "file written")
        var result: VideoRecorder.Result?
        recorder.finish { result = $0; finished.fulfill() }
        await fulfillment(of: [finished], timeout: 20)
        XCTAssertFalse(recorder.isRecording)
        let file = try XCTUnwrap(result, "the recorder produced a file")
        defer { VideoRecorder.clearFolder() }

        XCTAssertEqual(file.width, 1280)
        XCTAssertEqual(file.height, 720)
        XCTAssertEqual(file.duration, seconds, accuracy: 0.1)
        XCTAssertGreaterThan(file.bytes, 20_000)
        XCTAssertGreaterThanOrEqual(recorder.framesWritten, 50, "close to 60 frames for two seconds at 30 a second")
        XCTAssertLessThanOrEqual(recorder.framesWritten, 60, "and never more than one per thirtieth of a second")

        // Open the file as any player would.
        let asset = AVURLAsset(url: file.url)
        let video = try await asset.loadTracks(withMediaType: .video)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(video.count, 1)
        XCTAssertEqual(audio.count, 1)
        let size = try await video[0].load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 1280, height: 720))
        let duration = try await asset.load(.duration).seconds
        XCTAssertEqual(duration, seconds, accuracy: 0.15)

        // The picture: the plate is in the middle, bright sand lines and all, with the dark background at the edges.
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.2, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.2, preferredTimescale: 600)
        let image = try await generator.image(at: CMTime(seconds: 1, preferredTimescale: 600)).image
        XCTAssertEqual(image.width, 1280)
        XCTAssertEqual(image.height, 720)
        let pixels = try XCTUnwrap(Self.brightness(of: image))
        func mean(x0: Int, x1: Int, y0: Int, y1: Int) -> Double {
            var sum = 0.0
            for y in y0..<y1 { for x in x0..<x1 { sum += pixels[y * image.width + x] } }
            return sum / Double((x1 - x0) * (y1 - y0))
        }
        let plate = mean(x0: 440, x1: 840, y0: 160, y1: 560), corner = mean(x0: 0, x1: 80, y0: 0, y1: 80)
        XCTAssertGreaterThan(plate, 0.12, "the plate is drawn in the middle of the frame")
        XCTAssertLessThan(corner, 0.08, "outside the plate the frame is nearly black")
        XCTAssertGreaterThan(plate, corner * 2.5)

        // The sound: the tone that went in is the tone that comes out.
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: audio[0], outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false, AVNumberOfChannelsKey: 2, AVSampleRateKey: 48000
        ])
        reader.add(output)
        reader.startReading()
        var stereo: [Float] = []
        while let buffer = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(buffer) {
            var length = 0
            var pointer: UnsafeMutablePointer<Int8>?
            CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &pointer)
            if let pointer {
                pointer.withMemoryRebound(to: Float.self, capacity: length / 4) { stereo.append(contentsOf: UnsafeBufferPointer(start: $0, count: length / 4)) }
            }
        }
        // Left and right arrive side by side: take the left ear.
        let samples = stride(from: 0, to: stereo.count - 1, by: 2).map { stereo[$0] }
        XCTAssertGreaterThan(samples.count, 48000 * 3 / 2, "about two seconds of sound")
        let middle = Array(samples[24000..<(24000 + 32768)])
        XCTAssertEqual(Spectrum.peaks(in: middle, sampleRate: 48000, count: 1).first?.hz ?? 0, 330, accuracy: 1)
        XCTAssertEqual(Spectrum.amplitude(of: 330, in: middle, sampleRate: 48000), 0.25, accuracy: 0.03)
    }

    func testEstimatesAndNames() {
        XCTAssertEqual(RecordingFormat.time(75), "01:15")
        XCTAssertEqual(RecordingFormat.time(3605), "1:00:05")
        XCTAssertEqual(RecordingFormat.bytes(61_440_000), "61 MB")
        XCTAssertEqual(RecordingFormat.bytes(1_843_200_000), "1.8 GB")
        XCTAssertEqual(RecordingFormat.bytes(400), "1 KB")
        let c = Conductor(audio: AudioEngine(offline: true), store: nil, reduceMotion: false, autoTick: false)
        XCTAssertEqual(c.recordingBitrate, 8_000_000)
        XCTAssertEqual(c.recordingEstimate, "8 Mbps video · about 61 MB a minute")
        c.set(\.fps, to: 60)
        c.set(\.quality, to: .high)
        c.set(\.autostop, to: 10)
        XCTAssertEqual(c.recordingBitrate, 19_200_000)
        XCTAssertEqual(c.recordingEstimate, "19.2 Mbps video · about 145 MB a minute · 1.5 GB for 10 min")
        c.set(\.frame, to: .shorts)
        XCTAssertEqual(c.s.frame.width, 1080)
        XCTAssertEqual(c.s.frame.height, 1920)
    }

    private final class ClockBox { var t = 500.0 }

    /// The image as one brightness value, 0...1, per pixel.
    private static func brightness(of image: CGImage) -> [Double]? {
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        guard let context = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var out = [Double](repeating: 0, count: w * h)
        for i in 0..<(w * h) {
            let sum = Int(bytes[i * 4]) + Int(bytes[i * 4 + 1]) + Int(bytes[i * 4 + 2])
            out[i] = Double(sum) / 765
        }
        return out
    }
}
