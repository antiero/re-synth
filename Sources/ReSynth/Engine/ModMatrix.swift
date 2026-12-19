import Foundation

/// Evaluates Modulation Matrix slots from normalized (0...1) source values into MIDI messages.
struct ModMatrix {
    static func evaluate(
        source: ModSource,
        normalizedValue: Double,
        slots: [ModSlot],
        channel: UInt8
    ) -> [MIDIMessage] {
        var out: [MIDIMessage] = []

        for slot in slots where slot.enabled && slot.source == source {
            var x = max(0.0, min(1.0, normalizedValue))
            if slot.invert { x = 1.0 - x }
            x = slot.curve.apply(x, exponent: slot.exponent)

            switch slot.destination {
            case .cc(let ccNum):
                let center = 0.0
                let effective = max(0.0, min(1.0, center + x * abs(slot.depth)))
                let raw = slot.depth >= 0 ? effective : (1.0 - effective)
                let val = Int((Double(slot.minOut) + raw * Double(slot.maxOut - slot.minOut)).rounded())
                out.append(.cc(channel: channel, controller: ccNum, value: UInt8(max(0, min(127, val)))))

            case .aftertouch:
                let effective = max(0.0, min(1.0, x * abs(slot.depth)))
                let raw = slot.depth >= 0 ? effective : (1.0 - effective)
                let val = Int((Double(slot.minOut) + raw * Double(slot.maxOut - slot.minOut)).rounded())
                out.append(.channelAftertouch(channel: channel, pressure: UInt8(max(0, min(127, val)))))

            case .pitchBend:
                // Centered at 0.5 -> 0 bend
                let bipolar = (x - 0.5) * 2.0 * slot.depth
                let bend = Int((max(-1.0, min(1.0, bipolar)) * 8191.0).rounded())
                out.append(.pitchBend(channel: channel, value: max(-8192, min(8191, bend))))
            }
        }
        return out
    }
}
