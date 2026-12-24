// Renders the live Vitals shader offscreen and composes the app icon.
// Run from repo root:  swift Tools/make-icon.swift
import Metal
import CoreGraphics
import AppKit
import Foundation

let repo = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let shaderFile = repo.appendingPathComponent("Vitals/ShaderSource.swift")
let outDir = repo.appendingPathComponent("Vitals/Assets.xcassets/AppIcon.appiconset")

// pull the MSL back out of the Swift string literal
let src = try String(contentsOf: shaderFile, encoding: .utf8)
guard let start = src.range(of: "#\"\"\"\n"), let end = src.range(of: "\n\"\"\"#") else {
    fatalError("could not locate shader string")
}
let msl = String(src[start.upperBound ..< end.lowerBound])
// icon framing: same shader, camera pulled back for margin
let framed = msl
    .replacingOccurrences(of: "float3 ro = float3(0.0, 0.0, 2.4);",
                          with: "float3 ro = float3(0.0, 0.0, 3.2);")

guard let device = MTLCreateSystemDefaultDevice() else { fatalError("no Metal device") }
let library = try device.makeLibrary(source: framed, options: nil)

struct Uniforms {
    var r0, r1, r2, r3, rippleAmp: SIMD4<Float>
    var resolution: SIMD2<Float>
    var time, pulse, beatPhase, turbulence, activity, hue, dormant, chargeGlow, noisePhase: Float
}
assert(MemoryLayout<Uniforms>.stride == 128)

var u = Uniforms(
    r0: SIMD4(0.77, 0.64, 0.20, 0.9), r1: SIMD4(0, 0, 0, -1),
    r2: SIMD4(0, 0, 0, -1), r3: SIMD4(0, 0, 0, -1),
    rippleAmp: SIMD4(0.10, 0, 0, 0),
    resolution: SIMD2(1024, 1024),
    time: 2.4, pulse: 0.6, beatPhase: 0.25,
    turbulence: 0.25, activity: 0.45, hue: 0.5,
    dormant: 0, chargeGlow: 0, noisePhase: 2.35
)

let size = 1024
let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: size, height: size, mipmapped: false)
desc.usage = [.renderTarget, .shaderRead]
guard let tex = device.makeTexture(descriptor: desc),
      let queue = device.makeCommandQueue(),
      let buffer = queue.makeCommandBuffer()
else { fatalError("metal setup failed") }
let pass = MTLRenderPassDescriptor()
pass.colorAttachments[0].texture = tex
pass.colorAttachments[0].loadAction = .clear
pass.colorAttachments[0].storeAction = .store
pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)

let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)!
encoder.setRenderPipelineState(try device.makeRenderPipelineState(descriptor: {
    let d = MTLRenderPipelineDescriptor()
    d.vertexFunction = library.makeFunction(name: "vs")
    d.fragmentFunction = library.makeFunction(name: "fs")
    d.colorAttachments[0].pixelFormat = .bgra8Unorm
    return d
}()))
encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
encoder.endEncoding()
buffer.commit()
buffer.waitUntilCompleted()

var bytes = [UInt8](repeating: 0, count: size * size * 4)
tex.getBytes(&bytes, bytesPerRow: size * 4, from: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0)
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
// texture is bgra8Unorm: premultipliedFirst + 32Little is the BGRA memory order
let blobCtx = CGContext(data: &bytes, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
let blob = blobCtx.makeImage()!

// compose onto the macOS squircle
let canvas = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                       space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let iconRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let squircle = CGPath(roundedRect: iconRect, cornerWidth: 185, cornerHeight: 185, transform: nil)
canvas.saveGState()
canvas.addPath(squircle)
canvas.clip()
canvas.setFillColor(CGColor(gray: 0.09, alpha: 1))
canvas.fill(CGRect(x: 0, y: 0, width: size, height: size))

// faint teal glow behind the blob
let glow = CGGradient(colorsSpace: cs, colors: [
    CGColor(red: 0.1, green: 0.95, blue: 0.85, alpha: 0.28),
    CGColor(red: 0.1, green: 0.95, blue: 0.85, alpha: 0),
] as CFArray, locations: [0, 1])!
let center = CGPoint(x: iconRect.midX, y: iconRect.midY)
canvas.drawRadialGradient(glow, startCenter: center, startRadius: 0,
                          endCenter: center, endRadius: 420, options: [])

canvas.interpolationQuality = .high
canvas.draw(blob, in: CGRect(x: 132, y: 132, width: 760, height: 760))
canvas.restoreGState()
canvas.addPath(squircle)
canvas.setStrokeColor(CGColor(gray: 1, alpha: 0.08))
canvas.setLineWidth(2)
canvas.strokePath()

let image = NSBitmapImageRep(cgImage: canvas.makeImage()!)
let full = image.representation(using: .png, properties: [:])!

// classic size ladder — most compatible across Xcode versions
let ladder: [(size: Int, name: String)] = [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png"),
]
for entry in ladder {
    let ctx = CGContext(data: nil, width: entry.size, height: entry.size, bitsPerComponent: 8,
                        bytesPerRow: entry.size * 4, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.draw(canvas.makeImage()!, in: CGRect(x: 0, y: 0, width: entry.size, height: entry.size))
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try (rep.representation(using: .png, properties: [:])!).write(to: outDir.appendingPathComponent(entry.name))
}
try full.write(to: outDir.appendingPathComponent("AppIcon-1024.png"))
print("wrote \(ladder.count) sizes + master")
