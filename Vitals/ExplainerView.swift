import SwiftUI

enum Effect: CaseIterable, Identifiable {
    case heartbeat, turbulence, ripples, battery, dormant, charging

    var id: Self { self }

    var title: String {
        switch self {
        case .heartbeat: return "heartbeat"
        case .turbulence: return "turbulence"
        case .ripples: return "ripples"
        case .battery: return "battery hue"
        case .dormant: return "dormancy"
        case .charging: return "charging"
        }
    }

    var blurb: String {
        switch self {
        case .heartbeat: return "cpu load sets the tempo. calm at idle, frantic when your build is cooking."
        case .turbulence: return "memory pressure churns the surface noise. low ram turns it violent."
        case .ripples: return "network spikes roll waves across the surface, fading over 2.5 seconds."
        case .battery: return "the hue is your charge: teal when full, red when it's dying."
        case .dormant: return "walk away and it dims, desaturates and drifts at 22 bpm."
        case .charging: return "plugged in, the hue shimmers and the heart gets 15% caffeine."
        }
    }

    var range: ClosedRange<Double> {
        switch self {
        case .heartbeat: return 22...165
        default: return 0...1
        }
    }

    var initialValue: Double {
        switch self {
        case .heartbeat: return 90
        case .turbulence: return 0.7
        case .ripples: return 0.5
        case .battery: return 0.67
        case .dormant: return 0.4
        case .charging: return 1
        }
    }

    func display(_ v: Double) -> String {
        switch self {
        case .heartbeat: return "\(Int(v)) bpm"
        default: return "\(Int(v * 100))%"
        }
    }

    // paint this effect in isolation onto the shared baseline blob
    func apply(_ time: Double, _ u: inout Uniforms, _ v: Double) {
        switch self {
        case .heartbeat:
            u.pulse = 0.85
            u.activity = 0.3
            u.beatPhase = Float((time * v / 60).truncatingRemainder(dividingBy: 1))
        case .turbulence:
            u.turbulence = Float(v)
        case .ripples:
            let a = Float(time.truncatingRemainder(dividingBy: 2.5))
            let amp = Float(v) * 0.4
            u.r0 = SIMD4(0.8, 0.6, 0.2, a)
            u.r1 = SIMD4(-0.6, 0.8, 0, (a + 1.25).truncatingRemainder(dividingBy: 2.5))
            u.rippleAmp = SIMD4(amp, amp * 0.7, 0, 0)
        case .battery:
            u.hue = Float(0.5 * min(1, max(0, (v - 0.15) / 0.85)))
        case .dormant:
            u.dormant = Float(v)
            u.beatPhase = Float((time * 22 / 60).truncatingRemainder(dividingBy: 1))
        case .charging:
            u.chargeGlow = Float(v)
        }
    }
}

struct EffectProbeView: NSViewRepresentable {
    let effect: Effect
    let stats: StatsEngine
    let intensity: Double

    func makeNSView(context: Context) -> BlobView {
        let view = BlobView(frame: NSRect(x: 0, y: 0, width: 72, height: 52), stats: stats)
        view.uniformOverride = { [weak view] time, u in
            effect.apply(time, &u, view?.effectIntensity ?? effect.initialValue)
        }
        return view
    }

    func updateNSView(_ nsView: BlobView, context: Context) {
        nsView.effectIntensity = intensity
    }
}

struct EffectCardView: View {
    let effect: Effect
    let stats: StatsEngine
    @State private var intensity: Double

    init(effect: Effect, stats: StatsEngine) {
        self.effect = effect
        self.stats = stats
        _intensity = State(initialValue: effect.initialValue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                EffectProbeView(effect: effect, stats: stats, intensity: intensity)
                    .frame(width: 72, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(effect.title)
                        .font(.system(size: 11, weight: .semibold))
                    Text(effect.blurb)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 6) {
                Slider(value: $intensity, in: effect.range)
                Text(effect.display(intensity))
                    .font(.system(size: 9, weight: .semibold))
                    .monospacedDigit()
                    .frame(width: 46, alignment: .trailing)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(.primary.opacity(0.05)))
    }
}

struct ExplainerView: View {
    let stats: StatsEngine
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    Label("back", systemImage: "chevron.left")
                        .font(.system(size: 11, weight: .medium))
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(12)
            Divider()
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Effect.allCases) { effect in
                        EffectCardView(effect: effect, stats: stats)
                    }
                }
                .padding(12)
            }
        }
        .frame(width: 264, height: 460)
    }
}

/// owns which page the popover shows; rebuilt on open, so it always starts on the dashboard
struct RootPopoverView: View {
    let stats: StatsEngine
    @State private var page: Page = .dashboard

    enum Page {
        case dashboard, explainer, settings
    }

    var body: some View {
        switch page {
        case .dashboard:
            DashboardView(stats: stats,
                          onExplain: { page = .explainer },
                          onSettings: { page = .settings })
        case .explainer:
            ExplainerView(stats: stats, onBack: { page = .dashboard })
        case .settings:
            SettingsPopoverView(onBack: { page = .dashboard })
        }
    }
}

/// the settings form, sized and framed for the popover
struct SettingsPopoverView: View {
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                Button(action: onBack) {
                    Label("back", systemImage: "chevron.left")
                        .font(.system(size: 11, weight: .medium))
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.plain)
                Spacer()
                VStack(spacing: 2) {
                    BlobProbeView(stats: StatsEngine.sharedForPreview)
                        .frame(width: 64, height: 46)
                    Text("live")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(12)
            Divider()
            ScrollView {
                SettingsView()
            }
        }
        .frame(width: 264, height: 460)
    }
}
