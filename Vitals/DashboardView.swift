import SwiftUI
import QuartzCore

/// Owns the dashboard popover. Rebuilds the hosted view on open and drops it
/// on close so the Metal probe only renders while visible.
final class DashboardPopoverController: NSViewController, NSPopoverDelegate {
    let stats: StatsEngine
    let popover = NSPopover()
    var lastClosedAt: Double = 0

    init(stats: StatsEngine) {
        self.stats = stats
        super.init(nibName: nil, bundle: nil)
        popover.behavior = .transient
        popover.contentViewController = self
        popover.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("not supported")
    }

    func show(anchor: NSView) {
        view = NSHostingView(rootView: RootPopoverView(stats: stats))
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
    }

    func popoverDidClose(_ notification: Notification) {
        lastClosedAt = CACurrentMediaTime()
        view = NSView()
    }
}

struct DashboardView: View {
    @ObservedObject var stats: StatsEngine
    var onExplain: (() -> Void)?
    var onSettings: (() -> Void)?

    private var accent: Color {
        Color(hue: stats.snapshot.hue, saturation: 0.65, brightness: 0.95)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider()
            rows
            Divider()
            footer
        }
        .padding(12)
        .frame(width: 264)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                BlobProbeView(stats: stats)
                    .frame(width: 88, height: 64)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(stateText)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(accent)
                        Spacer()
                        Button(action: { onExplain?() }) {
                            Image(systemName: "questionmark.circle")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("what am I looking at?")
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(Int(stats.snapshot.bpm.rounded()))")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("BPM")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            HStack(spacing: 4) {
                pill("cpu", "CPU \(Int(stats.snapshot.cpu * 100))%")
                pill("memorychip", "MEM \(Int(stats.snapshot.pressure * 100))%")
                pill("network", netText(stats.snapshot.netBps))
            }
        }
    }

    private func pill(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(accent)
            Text(text)
                .font(.system(size: 8, weight: .semibold))
                .monospacedDigit()
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .overlay(Capsule().strokeBorder(accent.opacity(0.45), lineWidth: 1))
        .foregroundStyle(.primary)
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 7) {
            Sparkline(label: "CPU", color: .blue, values: stats.history.cpu,
                      detail: "\(Int(stats.snapshot.cpu * 100))%")
            Sparkline(label: "NET", color: .purple, values: stats.history.net,
                      detail: netText(stats.snapshot.netBps))
            Sparkline(label: "MEM", color: .orange, values: stats.history.pressure,
                      detail: "\(Int(stats.snapshot.pressure * 100))%")
            if stats.snapshot.batteryPresent {
                Sparkline(label: "BATT", color: .green, values: stats.history.battery,
                          detail: batteryText)
            }
            Sparkline(label: "IDLE", color: .gray, values: stats.history.idle,
                      detail: idleText)
        }
    }

    private var footer: some View {
        HStack(spacing: 16) {
            Button {
                stats.paused.toggle()
            } label: {
                Label(stats.paused ? "Resume" : "Pause",
                      systemImage: stats.paused ? "play.fill" : "pause.fill")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.plain)
            Spacer()
            Button {
                onSettings?()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.plain)
            .help("Settings")
            Button {
                NSApp.terminate(nil)
            } label: {
                Label("Quit", systemImage: "power")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.red)
        }
    }

    private var stateText: String {
        let s = stats.snapshot
        if s.dormant > 0.5 { return "hibernating" }
        if s.charging { return "caffeinated" }
        if s.cpu > 0.6 { return "pounding" }
        if s.netNorm > 0.4 { return "boiling" }
        return "breathing"
    }

    private var batteryText: String {
        let pct = Int(stats.snapshot.batteryLevel * 100)
        return "\(pct)%\(stats.snapshot.charging ? " ⚡︎" : "")"
    }

    private var idleText: String {
        let s = stats.snapshot
        if s.idleSeconds < 90 { return "awake" }
        if s.idleSeconds > 120 { return "zZz" }
        return String(format: "%.0fs", s.idleSeconds)
    }

    private func netText(_ bps: Double) -> String {
        let kb = bps / 1024
        if kb < 1 { return "0 KB/s" }
        if kb < 1024 { return String(format: "%.0f KB/s", kb) }
        return String(format: "%.1f MB/s", kb / 1024)
    }
}

struct BlobProbeView: NSViewRepresentable {
    let stats: StatsEngine

    func makeNSView(context: Context) -> BlobView {
        BlobView(frame: NSRect(x: 0, y: 0, width: 88, height: 64), stats: stats)
    }

    func updateNSView(_ nsView: BlobView, context: Context) {}
}

struct Sparkline: View {
    let label: String
    let color: Color
    let values: [Double]
    let detail: String

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .leading)
            Canvas { context, size in
                guard values.count > 1 else { return }
                var path = Path()
                for (i, v) in values.enumerated() {
                    let x = size.width * CGFloat(i) / CGFloat(values.count - 1)
                    let y = size.height * (1 - CGFloat(min(1, max(0, v)))) * 0.92 + size.height * 0.04
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
                var fill = path
                fill.addLine(to: CGPoint(x: size.width, y: size.height))
                fill.addLine(to: CGPoint(x: 0, y: size.height))
                fill.closeSubpath()
                context.fill(fill, with: .color(color.opacity(0.12)))
                context.stroke(path, with: .color(color.opacity(0.9)), lineWidth: 1.25)
            }
            .frame(height: 20)
            .frame(maxWidth: .infinity)
            Text(detail)
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .frame(width: 58, alignment: .trailing)
        }
    }
}
