import Foundation

enum ShaderSource {
    static let metalString = #"""
#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float4 ripples[4];
    float4 rippleAmp;
    float2 resolution;
    float time;
    float pulse;
    float beatPhase;
    float turbulence;
    float activity;
    float hue;
    float dormant;
    float chargeGlow;
    float noisePhase;
    float blobScale;
};

float hash13(float3 p) {
    p = fract(p * 0.3183099 + 0.1);
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(float3 x) {
    float3 i = floor(x), f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash13(i), hash13(i + float3(1,0,0)), f.x),
                   mix(hash13(i + float3(0,1,0)), hash13(i + float3(1,1,0)), f.x), f.y),
               mix(mix(hash13(i + float3(0,0,1)), hash13(i + float3(1,0,1)), f.x),
                   mix(hash13(i + float3(0,1,1)), hash13(i + float3(1,1,1)), f.x), f.y), f.z);
}

float fbm(float3 p) {
    float a = 0.5, s = 0.0;
    for (int i = 0; i < 3; ++i) {
        s += a * noise3(p);
        p *= 2.03;
        a *= 0.5;
    }
    return s;
}

// lub-dub: sharp systole spike, softer rebound a third of a cycle later
float beatEnv(float ph) {
    return exp(-16.0 * ph) + 0.55 * exp(-16.0 * abs(ph - 0.33));
}

float rippleDisp(float3 p, Uniforms u) {
    float s = 0.0;
    for (int i = 0; i < 4; ++i) {
        float age = u.ripples[i].w;
        if (age < 0.0) continue;
        s += u.rippleAmp[i] * sin(dot(p, u.ripples[i].xyz) * 7.0 - age * 9.0) * exp(-2.2 * age);
    }
    return s;
}

float map(float3 p, Uniforms u) {
    float scale = 1.0 + u.pulse * 0.15 * beatEnv(u.beatPhase) + 0.03 * sin(u.time * 0.8);
    float d = length(p) - 0.70 * u.blobScale * scale;
    float n = fbm(p * (2.2 + 1.5 * u.activity) + float3(0.0, u.noisePhase, u.noisePhase * 0.7)) - 0.5;
    d += n * (0.16 + 0.28 * u.turbulence);
    d += rippleDisp(p, u);
    return d;
}

float3 calcNormal(float3 p, Uniforms u) {
    float2 e = float2(1.0, -1.0) * 0.002;
    return normalize(e.xyy * map(p + e.xyy, u) + e.yyx * map(p + e.yyx, u)
                   + e.yxy * map(p + e.yxy, u) + e.xxx * map(p + e.xxx, u));
}

float3 palette(float t) {
    return 0.5 + 0.5 * cos(6.28318 * (t + float3(0.0, 0.33, 0.67)));
}

fragment float4 fs(float4 fragCoord [[position]], constant Uniforms& u [[buffer(0)]]) {
    float2 uv = (fragCoord.xy * 2.0 - u.resolution) / min(u.resolution.x, u.resolution.y);
    float3 ro = float3(0.0, 0.0, 2.3);
    float3 rd = normalize(float3(uv, -1.8));

    float t = 0.0, minD = 1e9;
    bool hit = false;
    for (int i = 0; i < 56; ++i) {
        float d = map(ro + rd * t, u);
        minD = min(minD, d);
        if (d < 0.002) { hit = true; break; }
        t += d * 0.85;
        if (t > 3.5) break;
    }

    float hue = u.hue + u.chargeGlow * 0.06 * sin(u.time * 2.0);

    float4 col;
    if (hit) {
        float3 p = ro + rd * t;
        float3 n = calcNormal(p, u);
        float3 l = normalize(float3(0.6, 0.8, 0.5));
        float wrap = clamp(dot(n, l) * 0.5 + 0.5, 0.0, 1.0);
        float spec = pow(max(dot(reflect(rd, n), l), 0.0), 40.0) * 0.9;
        float fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
        float3 base = palette(hue + 0.25 * fbm(p * 3.0 + u.noisePhase * 0.3));
        float beat = u.pulse * beatEnv(u.beatPhase);
        float3 c = base * (0.35 + 0.65 * wrap) + fres * base * 1.2 + spec
                 + beat * base * 0.8 * exp(-length(p) * 2.5);
        c = mix(c, dot(c, float3(0.299, 0.587, 0.114)), 0.5 * u.dormant);
        c *= 1.0 - 0.55 * u.dormant;
        col = float4(c, 1.0);
    } else {
        float halo = 0.18 * exp(-6.0 * abs(minD)) * (1.0 - 0.6 * u.dormant);
        col = float4(palette(hue) * halo, halo);
    }
    return float4(col.rgb * col.a, col.a); // premultiplied
}

vertex float4 vs(uint vid [[vertex_id]]) {
    float2 p = float2(vid == 1 ? 3.0 : -1.0, vid == 2 ? 3.0 : -1.0);
    return float4(p, 0.0, 1.0);
}
"""#
}
