import Foundation
import ServiceManagement

enum ColorMode: String {
    case battery   // full = teal → low = red, falls back to daylight on desktops
    case daylight  // slow drift with time of day
    case fixed     // whatever hue you fancy
}

/// Thin live reader over UserDefaults. Values are re-read every frame/sample,
/// so sliders take effect instantly with no observation plumbing.
final class SettingsStore {
    static let shared = SettingsStore()

    private let d = UserDefaults.standard

    init() {
        d.register(defaults: [
            "baseBPM": 55.0,
            "peakBPM": 165.0,
            "idleTimeout": 90.0,
            "colorMode": ColorMode.battery.rawValue,
            "fixedHue": 0.5,
            "menuBarWidth": 30.0,
            "blobScale": 1.0,
            "fpsCap": 60,
        ])
    }

    var baseBPM: Double { d.double(forKey: "baseBPM") }
    var peakBPM: Double { d.double(forKey: "peakBPM") }
    var idleTimeout: Double { d.double(forKey: "idleTimeout") }
    var colorMode: ColorMode { ColorMode(rawValue: d.string(forKey: "colorMode") ?? "") ?? .battery }
    var fixedHue: Double { d.double(forKey: "fixedHue") }
    var menuBarWidth: Double { d.double(forKey: "menuBarWidth") }
    var blobScale: Double { d.double(forKey: "blobScale") }
    var fpsCap: Int { d.integer(forKey: "fpsCap") }
    var fpsCapAsDouble: Double { Double(fpsCap) }

    func setBaseBPM(_ v: Double) { d.set(v, forKey: "baseBPM") }
    func setPeakBPM(_ v: Double) { d.set(v, forKey: "peakBPM") }
    func setIdleTimeout(_ v: Double) { d.set(v, forKey: "idleTimeout") }
    func setFixedHue(_ v: Double) { d.set(v, forKey: "fixedHue") }
    func setColorMode(_ v: ColorMode) { d.set(v.rawValue, forKey: "colorMode") }
    func setFPSCap(_ v: Int) { d.set(v, forKey: "fpsCap") }
    func setBlobScale(_ v: Double) { d.set(v, forKey: "blobScale") }

    var launchAtLogin: Bool {
        SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("Vitals login item: \(error)")
        }
    }
}
