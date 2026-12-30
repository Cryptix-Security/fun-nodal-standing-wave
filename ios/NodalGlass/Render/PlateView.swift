import MetalKit
import SwiftUI

/// Draws the plate with Metal, once per screen refresh.
@MainActor
final class PlateRenderer: NSObject, MTKViewDelegate {
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private weak var conductor: Conductor?
    /// See `Uniforms` in Plate.metal.txt: 4 header vectors, then 3 × 12 per-note vectors.
    private var uniforms = [Float](repeating: 0, count: 160)
    private var lastTime = CACurrentMediaTime()
    /// How much of the bottom of the screen the controls cover, in points. The plate centers itself in what is left.
    var coverTarget: CGFloat = 0
    private var cover: CGFloat?

    init?(device: MTLDevice, pixelFormat: MTLPixelFormat, conductor: Conductor) {
        guard let queue = device.makeCommandQueue(),
              let pipeline = Self.makePipeline(device: device, pixelFormat: pixelFormat) else { return nil }
        self.queue = queue
        self.pipeline = pipeline
        self.conductor = conductor
    }

    /// The plate shader, ready to draw into `pixelFormat`.
    /// The shader ships as source and is compiled here, as the web app compiles its WebGL shader in the browser.
    static func makePipeline(device: MTLDevice, pixelFormat: MTLPixelFormat) -> MTLRenderPipelineState? {
        guard let url = Bundle.main.url(forResource: "Plate.metal", withExtension: "txt"),
              let source = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let library: MTLLibrary
        do { library = try device.makeLibrary(source: source, options: nil) } catch {
            assertionFailure("Plate.metal.txt did not compile: \(error)")
            return nil
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "plate_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "plate_fragment")
        descriptor.colorAttachments[0].pixelFormat = pixelFormat
        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let t = CACurrentMediaTime()
        let dt = min(max(t - lastTime, 0), 0.1)
        lastTime = t
        guard let conductor, view.bounds.height > 0,
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let size = view.drawableSize
        // Glide to the new center when the controls move, rather than jumping.
        let current = cover ?? coverTarget
        let eased = current + (coverTarget - current) * CGFloat(1 - exp(-dt * 7))
        cover = eased
        let pixelsPerPoint = size.height / view.bounds.height
        conductor.fillFrame(t: t, dt: dt, width: Float(size.width), height: Float(size.height),
                            centerUp: Float(eased * pixelsPerPoint / 2), into: &uniforms)
        encoder.setRenderPipelineState(pipeline)
        uniforms.withUnsafeBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()

        // While recording, the same moment is drawn again at the video's size, straight into the video's next frame.
        let recorder = conductor.recorder
        if recorder.wantsFrame(at: t) {
            recorder.encodeFrame(at: t, commandQueue: queue, pipeline: pipeline, uniforms: conductor.recordingUniforms(from: uniforms))
        }
    }
}

/// The full-screen plate.
struct PlateView: UIViewRepresentable {
    let conductor: Conductor
    /// Points of the bottom of the screen covered by the controls.
    let cover: CGFloat
    /// Stop drawing, for when the app is not on screen.
    let paused: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator { var renderer: PlateRenderer? }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        // Plain 8-bit color, not sRGB-converted, so the shader's numbers land on screen as they do in the browser.
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.isOpaque = true
        view.preferredFramesPerSecond = 60
        view.clearColor = MTLClearColor(red: 0.031, green: 0.027, blue: 0.047, alpha: 1)
        view.backgroundColor = UIColor(red: 0.031, green: 0.027, blue: 0.047, alpha: 1)
        if let device = view.device {
            context.coordinator.renderer = PlateRenderer(device: device, pixelFormat: view.colorPixelFormat, conductor: conductor)
        }
        view.delegate = context.coordinator.renderer
        context.coordinator.renderer?.coverTarget = cover
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.renderer?.coverTarget = cover
        view.isPaused = paused
    }
}
