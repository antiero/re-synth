import Foundation

/// Handles transpose, scale quantization, diatonic/interval harmonizer, and True Legato overlap.
final class MusicalEngine {
    /// Active raw input note -> emitted output chord notes
    private var activeNoteMap: [UInt8: [UInt8]] = [:]
    private var pendingLegatoOffs: [UInt8] = []

    func quantize(_ note: Int, root: Int, scale: ScaleType) -> Int {
        guard scale != .chromatic else { return note }
        let intervals = scale.intervals
        let rel = ((note - root) % 12 + 12) % 12
        if intervals.contains(rel) { return note }

        var best = note
        var bestDist = 12
        for iv in intervals {
            let up = (iv - rel + 12) % 12
            let down = (rel - iv + 12) % 12
            if up < bestDist { bestDist = up; best = note + up }
            if down < bestDist { bestDist = down; best = note - down }
        }
        return best
    }

    func processNoteOn(rawNote: UInt8, velocity: UInt8, settings: MusicalSettings) -> [MIDIMessage] {
        var out: [MIDIMessage] = []
        let ch = settings.outputChannel

        var base = Int(rawNote) + settings.transpose
        if settings.scaleLockEnabled {
            base = quantize(base, root: settings.rootNote, scale: settings.scale)
        }
        let clampedBase = UInt8(max(0, min(127, base)))

        var chord: [UInt8] = [clampedBase]
        for iv in settings.harmonyIntervals.prefix(3) {
            let h = max(0, min(127, Int(clampedBase) + iv))
            if !chord.contains(UInt8(h)) {
                chord.append(UInt8(h))
            }
        }

        // Dispatch Note On FIRST for True Legato (mono synths glide cleanly without envelope re-trigger)
        for n in chord {
            out.append(.noteOn(channel: ch, note: n, velocity: velocity))
        }

        // Flush any overlapped notes if True Legato is enabled
        if settings.trueLegato && !pendingLegatoOffs.isEmpty {
            for oldNote in pendingLegatoOffs where !chord.contains(oldNote) {
                out.append(.noteOff(channel: ch, note: oldNote, velocity: 0))
            }
            pendingLegatoOffs.removeAll()
        }

        activeNoteMap[rawNote] = chord
        return out
    }

    func processNoteOff(rawNote: UInt8, velocity: UInt8, settings: MusicalSettings) -> [MIDIMessage] {
        let ch = settings.outputChannel
        guard let chord = activeNoteMap.removeValue(forKey: rawNote) else {
            return [.noteOff(channel: ch, note: rawNote, velocity: velocity)]
        }

        if settings.trueLegato {
            // If another note is already held, emit off immediately; otherwise hold briefly to detect legato
            if !activeNoteMap.isEmpty {
                return chord.map { .noteOff(channel: ch, note: $0, velocity: velocity) }
            }
            pendingLegatoOffs.append(contentsOf: chord)
            return chord.map { .noteOff(channel: ch, note: $0, velocity: velocity) }
        }
        return chord.map { .noteOff(channel: ch, note: $0, velocity: velocity) }
    }

    func allNotesOff(channel: UInt8) -> [MIDIMessage] {
        var msgs: [MIDIMessage] = []
        for (_, chord) in activeNoteMap {
            for n in chord {
                msgs.append(.noteOff(channel: channel, note: n, velocity: 0))
            }
        }
        activeNoteMap.removeAll()
        pendingLegatoOffs.removeAll()
        msgs.append(.cc(channel: channel, controller: 123, value: 0)) // All Notes Off
        msgs.append(.cc(channel: channel, controller: 120, value: 0)) // All Sound Off
        return msgs
    }
}
