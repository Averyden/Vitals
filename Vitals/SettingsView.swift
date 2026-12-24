import SwiftUI
import Combine
import ServiceManagement

/// Bindable mirror of SettingsStore for the Settings window.
final class SettingsObservable: ObservableObject {
    private let store = SettingsStore.shared
    private let d = UserDefaults.standard
    private var cancellables: [AnyCancellable] = []

    @Published var baseBPM = 0.0
    @Published var peakBPM = 0.0
    @Published var idleTimeout = 0.0
    @Published var fixedHue = 0.0
    @Published var menuBarWidth = 0.0
    @Published var blobScale = 1.0
    @Published var fpsCap = 0.0
    @Published var colorMode: ColorMode = .battery
    @Published var launchAtLogin = false

    init() {
        baseBPM = store.baseBPM
        peakBPM = store.peakBPM
        idleTimeout = store.idleTimeout
        fixedHue = store.fixedHue
        menuBarWidth = store.menuBarWidth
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
        Form {
            Section("Heart") {
                HStack(spacing: 8) {
                    Slider(value: $o.baseBPM, in: 30...90) { Text("Resting") }
                    Text("\(Int(o.baseBPM))")
                        .monospacedDigit()
                        .frame(width: 30, alignment: .trailing)
                }
                HStack(spacing: 8) {
                    Slider(value: $o.peakBPM, in: 100...220) { Text("Peak") }
                    Text("\(Int(o.peakBPM))")
                        .monospacedDigit()
                        .frame(width: 30, alignment: .trailing)
                }
                HStack(spacing: 8) {
                    Slider(value: $o.idleTimeout, in: 20...600, step: 10) { Text("Idle timeout") }
                    Text("\(Int(o.idleTimeout)) s")
                        .monospacedDigit()
                        .frame(width: 56, alignment: .trailing)
                }
            }

            Section("Color") {
                Picker("Mode", selection: $o.colorMode) {
                    Text("Battery").tag(ColorMode.battery)
                    Text("Daylight").tag(ColorMode.daylight)
                    Text("Fixed").tag(ColorMode.fixed)
                }
                .pickerStyle(.segmented)
                if o.colorMode == .fixed {
                    HStack(spacing: 8) {
                        Slider(value: $o.fixedHue, in: 0...1)
                        Circle()
                            .fill(Color(hue: o.fixedHue, saturation: 0.65, brightness: 0.95))
                            .frame(width: 18, height: 18)
                    }
                }
            }

            Section("Menu bar") {
                HStack(spacing: 8) {
                    Slider(value: $o.blobScale, in: 0.6...1.6)
                    Circle()
                        .fill(Color(hue: 0.5, saturation: 0.65, brightness: 0.95))
                        .frame(width: 6 + o.blobScale * 12, height: 6 + o.blobScale * 12)
                }
                Text("Scales the blob itself. The item auto-fits the menu bar height.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Performance") {
                Picker("FPS cap", selection: $o.fpsCap) {
                    Text("60").tag(60.0)
                    Text("30").tag(30.0)
                    Text("12").tag(12.0)
                }
                .pickerStyle(.segmented)
                Text("Lower cap = calmer blob, less GPU. Dormant still drops to 12.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("General") {
                Toggle("Launch at login", isOn: $o.launchAtLogin)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}
