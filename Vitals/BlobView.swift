import AppKit
import MetalKit
import simd

final class BlobView: MTKView, MTKViewDelegate {
    let stats: StatsEngine
    // explainer mode: cards build their own uniforms, stats are ignored
    var uniformOverride: ((Double, inout Uniforms) -> Void)?
    var effectIntensity: Double = 0

    private var pipeline: MTLRenderPipelineState?
    private var queue: MTLCommandQueue?
    private var beatPhase = 0.0
    private var noisePhase = 0.0
    private var lastFrameTime: Double = 0
    private var sleeping = false

    init(frame: NSRect, stats: StatsEngine) {
        self.stats = stats
        let device = MTLCreateSystemDefaultDevice()
        super.init(frame: frame, device: device)

        guard device != nil else {
            installFallbackImage()
            return
        }

        framebufferOnly = true
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        (layer as? CAMetalLayer)?.isOpaque = false
        enableSetNeedsDisplay = false
        isPaused = false
        preferredFramesPerSecond = 60
        autoResizeDrawable = true
        colorPixelFormat = .bgra8Unorm
        delegate = self

        do {
            let lib = try device!.makeLibrary(source: ShaderSource.metalString, options: nil)
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = lib.makeFunction(name: "vs")
            desc.fragmentFunction = lib.makeFunction(name: "fs")
            desc.colorAttachments[0].pixelFormat = colorPixelFormat
            desc.colorAttachments[0].isBlendingEnabled = true
            desc.colorAttachments[0].rgbBlendOperation = .add
            desc.colorAttachments[0].alphaBlendOperation = .add
            desc.colorAttachments[0].sourceRGBBlendFactor = .one
            desc.colorAttachments[0].sourceAlphaBlendFactor = .one
            desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            pipeline = try device!.makeRenderPipelineState(descriptor: desc)
            queue = device!.makeCommandQueue()
        } catch {
            fatalError("Vitals shader/pipeline failed: \(error)")
        }

        #if DEBUG
        assertUniformLayout()
        #endif
    }

    required init(coder: NSCoder) {
        fatalError("not supported")
    }

    /// No Metal (VMs, ancient Macs) — a static pulsing heart beats nothing.
    private func installFallbackImage() {
        let imageView = NSImageView(frame: bounds)
        imageView.autoresizingMask = [.width, .height]
        imageView.image = NSImage(systemSymbolName: "heart.fill", accessibilityDescription: "Vitals")
        imageView.contentTintColor = .systemRed
        imageView.wantsLayer = true
        addSubview(imageView)

        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 0.4
        pulse.toValue = 1.0
        pulse.duration = 0.9
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        imageView.layer?.add(pulse, forKey: "pulse")
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let pipeline, let queue,
              let drawable = currentDrawable,
              let pass = currentRenderPassDescriptor
        else { return }

        let now = CACurrentMediaTime()
        var dt = lastFrameTime == 0 ? 1.0 / 60 : now - lastFrameTime
        lastFrameTime = now
        dt = min(dt, 0.1)

        if let override = uniformOverride {
            noisePhase += dt * 0.35
            var u = Uniforms()
            u.resolution = SIMD2<Float>(Float(drawableSize.width), Float(drawableSize.height))
            u.time = Float(now)
            u.noisePhase = Float(noisePhase)
            u.pulse = 0.5
            u.hue = 0.5
            u.beatPhase = Float(now.truncatingRemainder(dividingBy: 1)) // 60 bpm baseline
            override(now, &u)
            encode(u, drawable: drawable, pass: pass)
            return
        }

        if stats.paused { return } // hold the last frame

        let snap = stats.snapshot
        let settings = SettingsStore.shared
        stats.advanceRipplesIfDue()

        let bpm = snap.bpm
        beatPhase = (beatPhase + dt * bpm / 60).truncatingRemainder(dividingBy: 1)

        // integrate drift so noise never teleports when speed changes
        let drift = (0.25 + 0.9 * snap.activity) * (1 - 0.7 * snap.dormant)
        noisePhase += dt * drift

        if !sleeping && snap.idleSeconds > settings.idleTimeout + 30 {
            sleeping = true
            preferredFramesPerSecond = 12
        } else if sleeping && snap.idleSeconds < 5 {
            sleeping = false
            preferredFramesPerSecond = settings.fpsCap
        }
        preferredFramesPerSecond = min(preferredFramesPerSecond, settings.fpsCap)

        var u = Uniforms()
        u.r0 = stats.ripples[0]
        u.r1 = stats.ripples[1]
        u.r2 = stats.ripples[2]
        u.r3 = stats.ripples[3]
        u.rippleAmp = stats.rippleAmps
        u.resolution = SIMD2<Float>(Float(drawableSize.width), Float(drawableSize.height))
        u.time = Float(now)
        u.pulse = Float(0.35 + 0.65 * snap.activity)
        u.beatPhase = Float(beatPhase)
        u.turbulence = Float(snap.turbulence)
        u.activity = Float(snap.activity)
        u.hue = Float(snap.hue)
        u.dormant = Float(snap.dormant)
        u.chargeGlow = Float(snap.charging ? 1 : 0)
        u.noisePhase = Float(noisePhase)
        u.blobScale = Float(settings.blobScale)
        encode(u, drawable: drawable, pass: pass)
    }

    private func encode(_ u: Uniforms, drawable: CAMetalDrawable, pass: MTLRenderPassDescriptor) {
        guard let pipeline, let queue,
              let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)
        else { return }
        var u = u
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
}
