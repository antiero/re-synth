import Foundation

/// Typed MIDI event used internally across BLE-MIDI, Simulator, SignalProcessor, ModMatrix, and Outputs.
enum MIDIMessage: Equatable, Identifiable {
    case noteOn(id: UUID = UUID(), channel: UInt8, note: UInt8, velocity: UInt8)
    case noteOff(id: UUID = UUID(), channel: UInt8, note: UInt8, velocity: UInt8)
    case cc(id: UUID = UUID(), channel: UInt8, controller: UInt8, value: UInt8)
    case pitchBend(id: UUID = UUID(), channel: UInt8, value: Int) // -8192...8191
    case channelAftertouch(id: UUID = UUID(), channel: UInt8, pressure: UInt8)
    case programChange(id: UUID = UUID(), channel: UInt8, program: UInt8)
    case sysex(id: UUID = UUID(), bytes: [UInt8])

    var id: UUID {
        switch self {
        case .noteOn(let id, _, _, _),
             .noteOff(let id, _, _, _),
             .cc(let id, _, _, _),
             .pitchBend(let id, _, _),
             .channelAftertouch(let id, _, _),
             .programChange(let id, _, _),
             .sysex(let id, _):
            return id
        }
    }

    var channel: UInt8 {
        switch self {
        case .noteOn(_, let ch, _, _),
             .noteOff(_, let ch, _, _),
             .cc(_, let ch, _, _),
             .pitchBend(_, let ch, _),
             .channelAftertouch(_, let ch, _),
             .programChange(_, let ch, _):
            return ch
        case .sysex:
            return 0
        }
    }

    var shortDescription: String {
        switch self {
        case .noteOn(_, let ch, let n, let v):
            return "Ch\(ch + 1) NoteOn  \(MIDINote.name(n)) vel=\(v)"
        case .noteOff(_, let ch, let n, let v):
            return "Ch\(ch + 1) NoteOff \(MIDINote.name(n)) vel=\(v)"
        case .cc(_, let ch, let cc, let v):
            return "Ch\(ch + 1) CC#\(cc) (\(MIDICCName.label(cc))) = \(v)"
        case .pitchBend(_, let ch, let pb):
            return "Ch\(ch + 1) PitchBend \(pb >= 0 ? "+" : "")\(pb)"
        case .channelAftertouch(_, let ch, let p):
            return "Ch\(ch + 1) Aftertouch = \(p)"
        case .programChange(_, let ch, let p):
            return "Ch\(ch + 1) Program = \(p)"
        case .sysex(_, let bytes):
            let hex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
            return "SysEx (\(bytes.count)B): \(hex)"
        }
    }
}

enum MIDINote {
    private static let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    static func name(_ note: UInt8) -> String {
        let octave = Int(note) / 12 - 1
        return "\(names[Int(note) % 12])\(octave)"
    }
    static func frequency(_ note: UInt8, bendSemitones: Double = 0.0) -> Double {
        440.0 * pow(2.0, (Double(note) + bendSemitones - 69.0) / 12.0)
    }
}

enum MIDICCName {
    static func label(_ cc: UInt8) -> String {
        switch cc {
        case 1: return "Mod"
        case 2: return "Breath"
        case 7: return "Volume"
        case 10: return "Pan"
        case 11: return "Expr"
        case 52: return "Rot"
        case 53: return "Rot2"
        case 64: return "Sustain"
        case 71: return "Reso"
        case 74: return "Cutoff"
        case 120: return "AllSndOff"
        case 123: return "AllNotesOff"
        default: return "CC"
        }
    }
}

struct MIDILogEntry: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date
    let direction: String // "IN" or "OUT"
    let summary: String
    let isNote: Bool
}
