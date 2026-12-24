import SwiftUI
import Combine

/// Bindable mirror of SettingsStore for the settings page.
final class SettingsObservable: ObservableObject {
    private let store = SettingsStore.shared
    private var cancellables: [AnyCancellable] = []

    @Published var baseBPM = 0.0
    @Published var peakBPM = 0.0
    @Published var idleTimeout = 0.0
    @Published var fixedHue = 0.0
    @Published var blobScale = 1.0
    @Published var fpsCap = 0.0
    @Published var colorMode: ColorMode = .battery
    @Published var launchAtLogin = false

    init() {
        baseBPM = store.baseBPM
        peakBPM = store.peakBPM
        idleTimeout = store.idleTimeout
        fixedHue = store.fixedHue
        blobScale = store.blobScale
        fpsCap = store.fpsCapAsDouble
        colorMode = store.colorMode
        launchAtLogin = store.launchAtLogin

        $baseBPM.sink { self.store.setBaseBPM($0) }.store(in: &cancellables)
        $peakBPM.sink { self.store.setPeakBPM($0) }.store(in: &cancellables)
        $idleTimeout.sink { self.store.setIdleTimeout($0) }.store(in: &cancellables)
        $fixedHue.sink { self.store.setFixedHue($0) }.store(in: &cancellables)
        $blobScale.sink { self.store.setBlobScale($0) }.store(in: &cancellables)
        $fpsCap.sink { self.store.setFPSCap(Int($0)) }.store(in: &cancellables)
        $colorMode.dropFirst().sink { self.store.setColorMode($0) }.store(in: &cancellables)
        $launchAtLogin.dropFirst().sink { self.store.setLaunchAtLogin($0) }.store(in: &cancellables)
    }
}

struct SettingsView: View {
    @ObservedObject var o = SettingsObservable()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            section("heart") {
                row("resting", $o.baseBPM, in: 30 ... 90) { "\(Int($0))" }
                row("peak", $o.peakBPM, in: 100 ... 220) { "\(Int($0))" }
                row("idle after", $o.idleTimeout, in: 20 ... 600, step: 10) { "\(Int($0))s" }
            }
            section("color") {
                Picker("", selection: $o.colorMode) {
                    Text("battery").tag(ColorMode.battery)
                    Text("daylight").tag(ColorMode.daylight)
                    Text("fixed").tag(ColorMode.fixed)
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .labelsHidden()
                if o.colorMode == .fixed {
                    HStack(spacing: 8) {
                        Slider(value: $o.fixedHue, in: 0 ... 1)
                        Circle()
                            .fill(Color(hue: o.fixedHue, saturation: 0.65, brightness: 0.95))
                            .frame(width: 14, height: 14)
                    }
                }
            }
            section("blob") {
                HStack(spacing: 8) {
                    Slider(value: $o.blobScale, in: 0.6 ... 1.6)
                    Circle()
                        .fill(Color(hue: 0.5, saturation: 0.65, brightness: 0.95))
                        .frame(width: 6 + o.blobScale * 12, height: 6 + o.blobScale * 12)
                        .frame(width: 24) // fixed so the slider doesn't breathe with the circle
                }
            }
            section("performance") {
                Picker("", selection: $o.fpsCap) {
                    Text("60").tag(60.0)
                    Text("30").tag(30.0)
                    Text("12").tag(12.0)
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .labelsHidden()
            }
            section("general") {
                Toggle("launch at login", isOn: $o.launchAtLogin)
                    .font(.system(size: 11))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 8, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(.tertiary)
            content()
        }
    }

    private func row(_ label: String, _ value: Binding<Double>, in range: ClosedRange<Double>,
                     step: Double? = nil, display: (Double) -> String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .frame(width: 58, alignment: .leading)
            if let step {
                Slider(value: value, in: range, step: step)
            } else {
                Slider(value: value, in: range)
            }
            Text(display(value.wrappedValue))
                .font(.system(size: 10, weight: .semibold))
                .monospacedDigit()
                .frame(width: 38, alignment: .trailing)
        }
    }
}
