import Foundation

enum ResponseCurve: String, Codable, CaseIterable, Identifiable {
    case linear = "Linear"
    case exponential = "Exp"
    case logarithmic = "Log"
    case sCurve = "S-Curve"

    var id: String { rawValue }

    func apply(_ x: Double, exponent: Double = 2.0) -> Double {
        let v = max(0.0, min(1.0, x))
        switch self {
        case .linear:
            return v
        case .exponential:
            return pow(v, max(0.25, exponent))
        case .logarithmic:
            return pow(v, 1.0 / max(0.25, exponent))
        case .sCurve:
            let p = max(1.0, exponent)
            let a = pow(v, p)
            let b = pow(1.0 - v, p)
            return a / (a + b)
        }
    }
}

enum ModSource: String, Codable, CaseIterable, Identifiable {
    case breath = "Breath (CC#11)"
    case tilt = "Tilt (CC#1)"
    case rotation = "Rotation (CC#52)"
    case noteNumber = "Note Pitch"
    case noteVelocity = "Velocity"

    var id: String { rawValue }
}

enum ModDestination: Codable, Equatable, Hashable, Identifiable {
    case cc(UInt8)
    case aftertouch
    case pitchBend

    var id: String {
        switch self {
        case .cc(let num): return "cc_\(num)"
        case .aftertouch: return "aftertouch"
        case .pitchBend: return "pitchBend"
        }
    }

    var label: String {
        switch self {
        case .cc(let num): return "CC#\(num) (\(MIDICCName.label(num)))"
        case .aftertouch: return "Aftertouch"
        case .pitchBend: return "Pitch Bend"
        }
    }

    static let commonDestinations: [ModDestination] = [
        .cc(2),   // Breath
        .cc(11),  // Expression
        .cc(1),   // Mod Wheel
        .cc(74),  // Filter Cutoff
        .cc(71),  // Filter Resonance
        .cc(7),   // Volume
        .cc(52),  // Rotation
        .aftertouch,
        .pitchBend
    ]
}

struct ModSlot: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var enabled: Bool = true
    var source: ModSource
    var destination: ModDestination
    var curve: ResponseCurve = .linear
    var exponent: Double = 1.6
    var invert: Bool = false
    var depth: Double = 1.0 // -1.0 ... 1.0
    var minOut: Int = 0
    var maxOut: Int = 127
}

struct AxisConditioning: Codable, Equatable {
    /// Exponential moving average alpha (0.05 = super smooth, 1.0 = raw)
    var smoothing: Double = 0.25
    /// Minimum delta from last emitted value required to send a new MIDI message (kills jitter)
    var deadzone: Int = 2
    /// Center offset captured by Tare calibration
    var centerOffset: Int = 64
    /// Optional noise gate (useful for breath CC#11)
    var gateThreshold: Int = 0
    /// Response curve applied after gating/normalization
    var curve: ResponseCurve = .linear
    var exponent: Double = 1.5
    var minOut: Int = 0
    var maxOut: Int = 127
}

enum ScaleType: String, Codable, CaseIterable, Identifiable {
    case chromatic = "Chromatic"
    case major = "Major"
    case naturalMinor = "Minor"
    case dorian = "Dorian"
    case pentatonicMajor = "Pentatonic Maj"
    case pentatonicMinor = "Pentatonic Min"
    case hirajoshi = "Hirajoshi"

    var id: String { rawValue }

    var intervals: [Int] {
        switch self {
        case .chromatic: return [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
        case .major: return [0, 2, 4, 5, 7, 9, 11]
        case .naturalMinor: return [0, 2, 3, 5, 7, 8, 10]
        case .dorian: return [0, 2, 3, 5, 7, 9, 10]
        case .pentatonicMajor: return [0, 2, 4, 7, 9]
        case .pentatonicMinor: return [0, 3, 5, 7, 10]
        case .hirajoshi: return [0, 2, 3, 7, 8]
        }
    }
}

struct MusicalSettings: Codable, Equatable {
    var outputChannel: UInt8 = 0 // 0-indexed (Ch 1)
    var transpose: Int = 0 // -24 ... +24
    var trueLegato: Bool = true
    var scaleLockEnabled: Bool = false
    var rootNote: Int = 0 // 0 = C ... 11 = B
    var scale: ScaleType = .chromatic
    /// Additional harmony intervals in semitones (0 to 3 voices)
    var harmonyIntervals: [Int] = []
    var pitchBendRangeSemitones: Double = 2.0
}

struct SynthPreset: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var description: String
    var breath: AxisConditioning
    var tilt: AxisConditioning
    var rotation: AxisConditioning
    var musical: MusicalSettings
    var modSlots: [ModSlot]

    static let factoryPresets: [SynthPreset] = [
        SynthPreset(
            name: "EWI Classic (CC#2)",
            description: "Breath mapped to CC#2 with smooth deadzoned tilt & True Legato for wind/modeling synths.",
            breath: AxisConditioning(smoothing: 0.38, deadzone: 1, centerOffset: 0, gateThreshold: 3, curve: .logarithmic, exponent: 1.5, minOut: 0, maxOut: 127),
            tilt: AxisConditioning(smoothing: 0.18, deadzone: 4, centerOffset: 61, gateThreshold: 0, curve: .linear, exponent: 1.0, minOut: 0, maxOut: 127),
            rotation: AxisConditioning(smoothing: 0.18, deadzone: 4, centerOffset: 66, gateThreshold: 0, curve: .linear, exponent: 1.0, minOut: 0, maxOut: 127),
            musical: MusicalSettings(outputChannel: 0, transpose: 0, trueLegato: true, scaleLockEnabled: false, rootNote: 0, scale: .major, harmonyIntervals: [], pitchBendRangeSemitones: 2.0),
            modSlots: [
                ModSlot(source: .breath, destination: .cc(2), curve: .logarithmic, exponent: 1.5, depth: 1.0, minOut: 0, maxOut: 127),
                ModSlot(source: .tilt, destination: .cc(1), curve: .sCurve, exponent: 1.8, depth: 0.85, minOut: 0, maxOut: 127),
                ModSlot(source: .rotation, destination: .cc(74), curve: .linear, exponent: 1.0, depth: 0.7, minOut: 24, maxOut: 127)
            ]
        ),
        SynthPreset(
            name: "Mono Lead Filter",
            description: "Breath drives filter cutoff + aftertouch; rotation bends pitch ±2 st for expressive mono leads.",
            breath: AxisConditioning(smoothing: 0.42, deadzone: 1, centerOffset: 0, gateThreshold: 4, curve: .exponential, exponent: 1.35, minOut: 0, maxOut: 127),
            tilt: AxisConditioning(smoothing: 0.2, deadzone: 4, centerOffset: 61, gateThreshold: 0, curve: .sCurve, exponent: 1.6, minOut: 0, maxOut: 127),
            rotation: AxisConditioning(smoothing: 0.22, deadzone: 5, centerOffset: 66, gateThreshold: 0, curve: .linear, exponent: 1.0, minOut: 0, maxOut: 127),
            musical: MusicalSettings(outputChannel: 0, transpose: -12, trueLegato: true, scaleLockEnabled: false, rootNote: 0, scale: .naturalMinor, harmonyIntervals: [], pitchBendRangeSemitones: 2.0),
            modSlots: [
                ModSlot(source: .breath, destination: .cc(74), curve: .exponential, exponent: 1.35, depth: 1.0, minOut: 18, maxOut: 127),
                ModSlot(source: .breath, destination: .aftertouch, curve: .linear, exponent: 1.0, depth: 0.9, minOut: 0, maxOut: 120),
                ModSlot(source: .tilt, destination: .cc(71), curve: .linear, exponent: 1.0, depth: 0.75, minOut: 10, maxOut: 105),
                ModSlot(source: .rotation, destination: .pitchBend, curve: .linear, exponent: 1.0, depth: 0.5, minOut: 0, maxOut: 127)
            ]
        ),
        SynthPreset(
            name: "Expressive Pad Stack",
            description: "Lush 3-voice chord stack (root, 5th, octave) with breath controlling expression & mod wheel.",
            breath: AxisConditioning(smoothing: 0.24, deadzone: 1, centerOffset: 0, gateThreshold: 2, curve: .sCurve, exponent: 1.7, minOut: 0, maxOut: 127),
            tilt: AxisConditioning(smoothing: 0.14, deadzone: 5, centerOffset: 61, gateThreshold: 0, curve: .linear, exponent: 1.0, minOut: 0, maxOut: 127),
            rotation: AxisConditioning(smoothing: 0.14, deadzone: 5, centerOffset: 66, gateThreshold: 0, curve: .linear, exponent: 1.0, minOut: 0, maxOut: 127),
            musical: MusicalSettings(outputChannel: 0, transpose: -12, trueLegato: false, scaleLockEnabled: true, rootNote: 0, scale: .major, harmonyIntervals: [7, 12], pitchBendRangeSemitones: 2.0),
            modSlots: [
                ModSlot(source: .breath, destination: .cc(11), curve: .sCurve, exponent: 1.7, depth: 1.0, minOut: 0, maxOut: 127),
                ModSlot(source: .breath, destination: .cc(1), curve: .exponential, exponent: 1.6, depth: 0.7, minOut: 0, maxOut: 110),
                ModSlot(source: .tilt, destination: .cc(74), curve: .linear, exponent: 1.0, depth: 0.8, minOut: 20, maxOut: 127)
            ]
        ),
        SynthPreset(
            name: "Jitter-Free Raw",
            description: "Transparent passthrough of CC#1, CC#11, and CC#52 with idle noise removed.",
            breath: AxisConditioning(smoothing: 0.55, deadzone: 1, centerOffset: 0, gateThreshold: 0, curve: .linear, exponent: 1.0, minOut: 0, maxOut: 127),
            tilt: AxisConditioning(smoothing: 0.2, deadzone: 4, centerOffset: 61, gateThreshold: 0, curve: .linear, exponent: 1.0, minOut: 0, maxOut: 127),
            rotation: AxisConditioning(smoothing: 0.2, deadzone: 4, centerOffset: 66, gateThreshold: 0, curve: .linear, exponent: 1.0, minOut: 0, maxOut: 127),
            musical: MusicalSettings(outputChannel: 0, transpose: 0, trueLegato: false, scaleLockEnabled: false, rootNote: 0, scale: .chromatic, harmonyIntervals: [], pitchBendRangeSemitones: 2.0),
            modSlots: [
                ModSlot(source: .breath, destination: .cc(11), curve: .linear, exponent: 1.0, depth: 1.0, minOut: 0, maxOut: 127),
                ModSlot(source: .tilt, destination: .cc(1), curve: .linear, exponent: 1.0, depth: 1.0, minOut: 0, maxOut: 127),
                ModSlot(source: .rotation, destination: .cc(52), curve: .linear, exponent: 1.0, depth: 1.0, minOut: 0, maxOut: 127)
            ]
        )
    ]
}
