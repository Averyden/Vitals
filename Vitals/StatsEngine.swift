import Foundation
import simd
import Darwin
import CoreGraphics
import QuartzCore
import Combine
import IOKit.ps

struct Snapshot {
    var cpu = 0.0            // 0…1, EMA-smoothed
    var netNorm = 0.0        // 0…1, log-scaled bytes/s
    var netBps = 0.0         // raw bytes/s this sample
    var pressure = 0.0       // raw used/total
    var turbulence = 0.0     // memory pressure mapped to 0…1
    var activity = 0.0       // max(cpu, net·0.8)
    var hue = 0.5            // palette offset: battery level, or time of day
    var batteryLevel = 0.0   // 0…1 when present
    var charging = false
    var batteryPresent = false
    var dormant = 0.0        // 0…1 idle factor
    var idleSeconds = 0.0

    var bpm: Double {
        let s = SettingsStore.shared
        var bpm = idleSeconds > s.idleTimeout ? 22.0 : s.baseBPM + (s.peakBPM - s.baseBPM) * cpu
        if charging { bpm *= 1.15 }
        return bpm
    }
}

final class StatsEngine: ObservableObject {
    struct History {
        var cpu: [Double] = []
        var net: [Double] = []
        var pressure: [Double] = []
        var battery: [Double] = []
        var idle: [Double] = []
    }

    @Published private(set) var snapshot = Snapshot()
    @Published var paused = false
    @Published private(set) var history = History()

    // for preview probes that render from settings, not live stats
    static let sharedForPreview = StatsEngine()

    private(set) var ripples: [SIMD4<Float>] = .init(repeating: SIMD4(0, 0, 0, -1), count: 4)
    private(set) var rippleAmps = SIMD4<Float>(repeating: 0)
    private var nextRipple = 0
    private var lastRippleTick: Double = 0

    private let hostPort = mach_host_self()
    private var prevTicks: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)?
    private var prevRx: Int?
    private var prevTx: Int?

    private var cpuEMA = EMA(tauUp: 0.6, tauDown: 4.0)
    private var netEMA = EMA(tauUp: 0.8, tauDown: 6.0)
    private var netBaseline = EMA(tauUp: 10, tauDown: 10)
    private var dormantEMA = EMA(tauUp: 20, tauDown: 1.5)
    private var lastSample = Date()
    private let logEnabled = ProcessInfo.processInfo.environment["VITALS_LOG"] != nil

    func start() {
        Task { [weak self] in
            while let self = self, !Task.isCancelled {
                self.sample()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    // wall-clock based so several blob views can call this without double-stepping
    func advanceRipplesIfDue() {
        let now = CACurrentMediaTime()
        guard lastRippleTick > 0 else { lastRippleTick = now; return }
        let dt = now - lastRippleTick
        guard dt > 0.001 else { return }
        lastRippleTick = now
        for i in ripples.indices {
            var r = ripples[i]
            guard r.w >= 0 else { continue }
            r.w += Float(dt)
            if Double(r.w) > 2.5 {
                r.w = -1
                rippleAmps[i] = 0
            }
            ripples[i] = r
        }
    }

    private func sample() {
        let now = Date()
        var dt = now.timeIntervalSince(lastSample)
        lastSample = now
        dt = min(max(dt, 0.1), 5)

        // CPU: tick deltas, cpu% = 1 − Δidle/Δtotal
        var cpu = 0.0
        if let t = cpuTicks() {
            if let prev = prevTicks {
                let dU = Int(t.user) - Int(prev.user)   // Int first, UInt32 minus wraps
                let dS = Int(t.system) - Int(prev.system)
                let dI = Int(t.idle) - Int(prev.idle)
                let dN = Int(t.nice) - Int(prev.nice)
                let total = dU + dS + dI + dN
                if total > 0 {
                    cpu = min(1, max(0, 1 - Double(dI) / Double(total)))
                }
            }
            prevTicks = t
        }
        cpuEMA.push(cpu, dt: dt)

        // Network: getifaddrs deltas
        var netBps = 0.0
        if let (rx, tx) = interfaceBytes() {
            if let prx = prevRx, let ptx = prevTx {
                var dRx = Int(rx) - Int(prx)
                var dTx = Int(tx) - Int(ptx)
                if dRx < 0 { dRx = 0 }   // counters reset on sleep / reconnect
                if dTx < 0 { dTx = 0 }
                let bps = Double(dRx + dTx) / dt
                netBps = bps > 1_000_000_000 ? 0 : bps
            }
            prevRx = Int(rx)
            prevTx = Int(tx)
        }
        let netNorm = min(1, max(0, log1p(netBps) / log(10_000_000)))
        netEMA.push(netNorm, dt: dt)
        netBaseline.push(netBps, dt: dt)
        maybeSpawnRipple(netBps: netBps)

        // Memory: used = wire + compressor + active
        var pressure = 0.0
        var turbulence = 0.0
        if let mem = vmStats() {
            let used = Double(mem.wire + mem.compressed + mem.active)
            let total = used + Double(mem.free + mem.inactive)
            pressure = used / max(total, 1)
            turbulence = smoothstep(0.5, 0.95, pressure)
        }

        // Hue per color mode: battery teal→red, daylight drift, or fixed
        var charging = false
        var batteryPresent = false
        var batteryLevel: Double?
        var batteryHue = 0.5
        if let b = readBattery() {
            batteryPresent = true
            batteryLevel = b.level
            charging = b.charging
            batteryHue = 0.5 * min(1, max(0, (b.level - 0.15) / 0.85))
        }
        let hour = Calendar.current.dateComponents([.hour, .minute], from: now)
        let h = Double(hour.hour ?? 12) + Double(hour.minute ?? 0) / 60
        let dayHue = 0.5 + 0.35 * sin((h - 6) / 24 * 2 * .pi)
        let settings = SettingsStore.shared
        let hue: Double
        switch settings.colorMode {
        case .battery: hue = batteryPresent ? batteryHue : dayHue
        case .daylight: hue = dayHue
        case .fixed: hue = settings.fixedHue
        }

        // Idle: dormant ramps in between idleTimeout and idleTimeout+150 s away from input
        let idle = idleSeconds()
        dormantEMA.push(idle < settings.idleTimeout ? 0 : min(1, (idle - settings.idleTimeout) / 150), dt: dt)

        snapshot = Snapshot(
            cpu: cpuEMA.value,
            netNorm: netEMA.value,
            netBps: netBps,
            pressure: pressure,
            turbulence: turbulence,
            activity: max(cpuEMA.value, netEMA.value * 0.8),
            hue: hue,
            batteryLevel: batteryLevel ?? 0,
            charging: charging,
            batteryPresent: batteryPresent,
            dormant: dormantEMA.value,
            idleSeconds: idle
        )

        append(&history.cpu, cpuEMA.value)
        append(&history.net, netEMA.value)
        append(&history.pressure, pressure)
        if let batteryLevel {
            append(&history.battery, batteryLevel)
        }
        append(&history.idle, min(1, idle / 300))

        if logEnabled {
            print(String(format: "cpu %.2f  net %.0f B/s  turb %.2f  hue %.2f  charging %d  idle %.0fs  dormant %.2f",
                         snapshot.cpu, snapshot.netBps, snapshot.turbulence,
                         snapshot.hue, charging ? 1 : 0, snapshot.idleSeconds, snapshot.dormant))
        }
    }

    private func append(_ array: inout [Double], _ value: Double) {
        array.append(value)
        if array.count > 60 { array.removeFirst(array.count - 60) }
    }

    private func maybeSpawnRipple(netBps: Double) {
        guard netBps > netBaseline.value + 50_000 else { return }
        let spikeKBps = (netBps - netBaseline.value) / 1024
        let amp = Float(min(0.4, 0.05 + spikeKBps / 2000))
        let theta = Float.random(in: 0 ..< 2 * .pi)
        let dir = simd_normalize(SIMD3<Float>(cos(theta), sin(theta), Float.random(in: -0.4 ... 0.4)))
        ripples[nextRipple] = SIMD4(dir.x, dir.y, dir.z, 0)
        rippleAmps[nextRipple] = amp
        nextRipple = (nextRipple + 1) % ripples.count
    }

    // MARK: - Samplers

    private func cpuTicks() -> (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride
                                           / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutableBytes(of: &info) {
            host_statistics(hostPort, HOST_CPU_LOAD_INFO,
                            $0.bindMemory(to: integer_t.self).baseAddress!, &count)
        }
        guard kr == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks
        return (t.0, t.1, t.2, t.3)
    }

    private func vmStats() -> (wire: UInt64, compressed: UInt64, active: UInt64,
                               free: UInt64, inactive: UInt64)? {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride
                                           / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutableBytes(of: &stats) {
            host_statistics64(hostPort, HOST_VM_INFO64,
                              $0.bindMemory(to: integer_t.self).baseAddress!, &count)
        }
        guard kr == KERN_SUCCESS else { return nil }
        return (UInt64(stats.wire_count),
                UInt64(stats.compressor_page_count),
                UInt64(stats.active_count),
                UInt64(stats.free_count),
                UInt64(stats.inactive_count))
    }

    private func interfaceBytes() -> (rx: UInt64, tx: UInt64)? {
        var addr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addr) == 0, let first = addr else { return nil }
        defer { freeifaddrs(first) }
        var rx: UInt64 = 0
        var tx: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let p = ptr {
            if let sa = p.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_LINK),
               let data = p.pointee.ifa_data {
                let name = String(cString: p.pointee.ifa_name)
                if !name.hasPrefix("lo"), !name.hasPrefix("utun"),
                   !name.hasPrefix("awdl"), !name.hasPrefix("bridge") {
                    let d = data.assumingMemoryBound(to: if_data.self).pointee
                    rx += UInt64(d.ifi_ibytes)
                    tx += UInt64(d.ifi_obytes)
                }
            }
            ptr = p.pointee.ifa_next
        }
        return (rx: rx, tx: tx)
    }

    private func readBattery() -> (level: Double, charging: Bool)? {
        guard let snap = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snap)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for ps in list {
            guard let desc = IOPSGetPowerSourceDescription(snap, ps)?.takeUnretainedValue()
                      as? [String: Any],
                  desc[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
            else { continue }
            let cur = (desc[kIOPSCurrentCapacityKey] as? Double)
                   ?? (desc[kIOPSCurrentCapacityKey] as? Int).map(Double.init) ?? 0
            let cap = (desc[kIOPSMaxCapacityKey] as? Double)
                   ?? (desc[kIOPSMaxCapacityKey] as? Int).map(Double.init) ?? 1
            return (cur / Swift.max(cap, 1), desc[kIOPSIsChargingKey] as? Bool ?? false)
        }
        return nil
    }

    private func idleSeconds() -> Double {
        let watched: [CGEventType] = [.leftMouseDown, .rightMouseDown, .otherMouseDown,
                                      .mouseMoved, .leftMouseDragged, .rightMouseDragged,
                                      .otherMouseDragged, .keyDown, .keyUp, .scrollWheel]
        return watched.map {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0)
        }.min() ?? 0
    }

    private func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }
}
