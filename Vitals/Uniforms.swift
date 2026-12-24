import simd

/// Mirror of `struct Uniforms` in ShaderSource.swift — the two must match byte
/// for byte, so field order here is load-bearing. Swift has no fixed-size
/// arrays, hence r0…r3 instead of `float4 ripples[4]`; the bytes are identical.
struct Uniforms {
    var r0 = SIMD4<Float>(0, 0, 0, -1)   // xyz: travel direction, w: age in seconds (w < 0: dead)
    var r1 = SIMD4<Float>(0, 0, 0, -1)
    var r2 = SIMD4<Float>(0, 0, 0, -1)
    var r3 = SIMD4<Float>(0, 0, 0, -1)
    var rippleAmp = SIMD4<Float>(repeating: 0)
    var resolution = SIMD2<Float>(1, 1)  // drawable size in pixels, not points
    var time = Float(0)
    var pulse = Float(0)
    var beatPhase = Float(0)
    var turbulence = Float(0)
    var activity = Float(0)
    var hue = Float(0.5)
    var dormant = Float(0)
    var chargeGlow = Float(0)
    var noisePhase = Float(0)
    var blobScale = Float(1)
}

#if DEBUG
func assertUniformLayout() {
    assert(MemoryLayout<Uniforms>.stride == 128)
    assert(MemoryLayout.offset(of: \Uniforms.rippleAmp) == 64)
    assert(MemoryLayout.offset(of: \Uniforms.resolution) == 80)
    assert(MemoryLayout.offset(of: \Uniforms.time) == 88)
    assert(MemoryLayout.offset(of: \Uniforms.noisePhase) == 120)
    assert(MemoryLayout.offset(of: \Uniforms.blobScale) == 124)
}
#endif
