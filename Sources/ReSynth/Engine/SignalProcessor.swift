import Foundation

/// Smooths, gates, centers (Tare), and curve-shapes the three continuous axes from re.corder.
final class SignalProcessor {
    // Latest raw values (0...127)
    private(set) var rawBreath: Int = 0
    private(set) var rawTilt: Int = 61
    private(set) var rawRotation: Int = 66

    // Smoothed floating-point states
    private var emaBreath: Double = 0
    private var emaTilt: Double = 61
    private var emaRotation: Double = 66

    // Last emitted post-deadzone values
    private(set) var filteredBreath: Int = 0
    private(set) var filteredTilt: Int = 64
    private(set) var filteredRotation: Int = 64

    private var hasBreath = false
    private var hasTilt = false
    private var hasRotation = false

    func reset() {
        hasBreath = false
        hasTilt = false
        hasRotation = false
    }

    /// Returns a normalized 0...1 value if the change exceeded the deadzone, otherwise nil.
    func processBreath(_ raw: Int, config: AxisConditioning) -> (value: Int, normalized: Double)? {
        rawBreath = raw
        if !hasBreath {
            emaBreath = Double(raw)
            hasBreath = true
        } else {
            emaBreath = emaBreath + config.smoothing * (Double(raw) - emaBreath)
        }

        let gated: Double
        if emaBreath < Double(config.gateThreshold) {
            gated = 0.0
        } else {
            let denom = max(1.0, 127.0 - Double(config.gateThreshold))
            gated = (emaBreath - Double(config.gateThreshold)) / denom
        }

        let shaped = config.curve.apply(gated, exponent: config.exponent)
        let scaled = Int((Double(config.minOut) + shaped * Double(config.maxOut - config.minOut)).rounded())
        let clamped = max(0, min(127, scaled))

        if clamped == 0 && filteredBreath != 0 {
            filteredBreath = 0
            return (0, 0.0)
        }
        if abs(clamped - filteredBreath) >= max(1, config.deadzone) {
            filteredBreath = clamped
            return (clamped, Double(clamped) / 127.0)
        }
        return nil
    }

    /// Bipolar axis centered at `config.centerOffset` (Tare). Returns 0...127 centered around 64.
    func processBipolar(raw: Int, isTilt: Bool, config: AxisConditioning) -> (value: Int, normalized: Double)? {
        if isTilt {
            rawTilt = raw
            if !hasTilt { emaTilt = Double(raw); hasTilt = true }
            else { emaTilt = emaTilt + config.smoothing * (Double(raw) - emaTilt) }
        } else {
            rawRotation = raw
            if !hasRotation { emaRotation = Double(raw); hasRotation = true }
            else { emaRotation = emaRotation + config.smoothing * (Double(raw) - emaRotation) }
        }

        let current = isTilt ? emaTilt : emaRotation
        let delta = current - Double(config.centerOffset)
        let normalizedCentered = max(-1.0, min(1.0, delta / 63.5))
        let curvedMag = config.curve.apply(abs(normalizedCentered), exponent: config.exponent)
        let signedShaped = normalizedCentered >= 0 ? curvedMag : -curvedMag
        let unit = (signedShaped + 1.0) * 0.5
        let scaled = Int((Double(config.minOut) + unit * Double(config.maxOut - config.minOut)).rounded())
        let clamped = max(0, min(127, scaled))

        let last = isTilt ? filteredTilt : filteredRotation
        if abs(clamped - last) >= max(1, config.deadzone) {
            if isTilt { filteredTilt = clamped } else { filteredRotation = clamped }
            return (clamped, Double(clamped) / 127.0)
        }
        return nil
    }
}
