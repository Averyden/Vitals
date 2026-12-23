import Foundation

/// Exponential moving average with fast attack and slow release — the
/// difference between the blob pulsing and the blob twitching.
struct EMA {
    var value = 0.0
    let tauUp: Double
    let tauDown: Double

    mutating func push(_ target: Double, dt: Double) {
        let tau = target > value ? tauUp : tauDown
        value += (target - value) * (1 - exp(-dt / tau))
    }
}
