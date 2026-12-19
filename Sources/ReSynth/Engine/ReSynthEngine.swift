import Foundation
import Combine

/// Central coordinator binding BLE-MIDI / Simulator → SignalProcessor → MusicalEngine → ModMatrix → CoreMIDI + Synth.
final class ReSynthEngine: ObservableObject {
    @Published var connectionState: BLEConnectionState = .idle
    @Published var useSimulator: Bool = true {
        didSet {
            if useSimulator {
                bleClient.disconnect()
                simulator.start()
            } else {
                simulator.stop()
                bleClient.startScanning()
            }
        }
    }
    @Published var simulatorJitter: Bool = true {
        didSet { simulator.injectIdleJitter = simulatorJitter }
    }

    @Published var preset: SynthPreset
    @Published var presets: [SynthPreset] = SynthPreset.factoryPresets

    // Live raw & filtered values (0...127)
    @Published var rawBreath: Int = 0
    @Published var filteredBreath: Int = 0
    @Published var rawTilt: Int = 61
    @Published var filteredTilt: Int = 64
    @Published var rawRotation: Int = 66
    @Published var filteredRotation: Int = 64

    // History sparklines (last 60 samples)
    @Published var rawBreathHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var filteredBreathHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var rawTiltHistory: [Double] = Array(repeating: 61, count: 60)
    @Published var filteredTiltHistory: [Double] = Array(repeating: 64, count: 60)
    @Published var rawRotHistory: [Double] = Array(repeating: 66, count: 60)
    @Published var filteredRotHistory: [Double] = Array(repeating: 64, count: 60)

    // Counters showing jitter reduction
    @Published var rawPacketsPerSec: Int = 0
    @Published var outPacketsPerSec: Int = 0
    @Published var activeNoteName: String = "—"

    // Synth toggle
    @Published var synthEnabled: Bool = false {
        didSet { synth.isEnabled = synthEnabled }
    }
    @Published var synthWaveform: SynthWaveform = .saw {
        didSet { synth.waveform = synthWaveform }
    }

    // Event log
    @Published var logEntries: [MIDILogEntry] = []
    @Published var logNotesOnly: Bool = false

    let bleClient = BLEMIDIClient()
    let simulator = HardwareSimulator()
    let processor = SignalProcessor()
    let musical = MusicalEngine()
    let midiOut = VirtualMIDIPort(name: "re.synth Out")
    let synth = AuditionSynth()

    private var rawCounter = 0
    private var outCounter = 0
    private var rateTimer: Timer?
    private let maxLogEntries = 80

    init() {
        self.preset = SynthPreset.factoryPresets[0]
        setupCallbacks()
        if useSimulator {
            simulator.start()
        } else {
            bleClient.startScanning()
        }
        rateTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.rawPacketsPerSec = self.rawCounter
            self.outPacketsPerSec = self.outCounter
            self.rawCounter = 0
            self.outCounter = 0
        }
    }

    private func setupCallbacks() {
        bleClient.onStateChange = { [weak self] newState in
            self?.connectionState = newState
        }
        bleClient.onMessage = { [weak self] msg in
            DispatchQueue.main.async {
                self?.handleIncoming(msg)
            }
        }
        simulator.onMessage = { [weak self] msg in
            DispatchQueue.main.async {
                self?.handleIncoming(msg)
            }
        }
    }

    func selectPreset(_ newPreset: SynthPreset) {
        preset = newPreset
        processor.reset()
        panic()
    }

    func tareSensors() {
        preset.tilt.centerOffset = processor.rawTilt
        preset.rotation.centerOffset = processor.rawRotation
        processor.reset()
        appendLog(direction: "SYS", summary: "Tare calibrated — Tilt center=\(preset.tilt.centerOffset), Rot center=\(preset.rotation.centerOffset)", isNote: false)
    }

    func panic() {
        let offs = musical.allNotesOff(channel: preset.musical.outputChannel)
        for m in offs {
            midiOut.send(m)
            synth.handle(m, bendRange: preset.musical.pitchBendRangeSemitones)
        }
        synth.panic()
        activeNoteName = "—"
        appendLog(direction: "OUT", summary: "MIDI Panic (All Notes Off)", isNote: false)
    }

    private func handleIncoming(_ msg: MIDIMessage) {
        rawCounter += 1

        switch msg {
        case .noteOn(_, _, let note, let vel):
            activeNoteName = MIDINote.name(note)
            appendLog(direction: "IN", summary: msg.shortDescription, isNote: true)
            let outMsgs = musical.processNoteOn(rawNote: note, velocity: vel, settings: preset.musical)
            outMsgs.forEach(emit)
            // Keytrack & velocity mod slots
            ModMatrix.evaluate(source: .noteNumber, normalizedValue: Double(note) / 127.0, slots: preset.modSlots, channel: preset.musical.outputChannel).forEach(emit)
            ModMatrix.evaluate(source: .noteVelocity, normalizedValue: Double(vel) / 127.0, slots: preset.modSlots, channel: preset.musical.outputChannel).forEach(emit)

        case .noteOff(_, _, let note, let vel):
            appendLog(direction: "IN", summary: msg.shortDescription, isNote: true)
            let outMsgs = musical.processNoteOff(rawNote: note, velocity: vel, settings: preset.musical)
            outMsgs.forEach(emit)
            if activeNoteName == MIDINote.name(note) {
                activeNoteName = "—"
            }

        case .cc(_, _, let cc, let val):
            let v = Int(val)
            if cc == 11 {
                rawBreath = v
                pushHistory(&rawBreathHistory, Double(v))
                if let res = processor.processBreath(v, config: preset.breath) {
                    filteredBreath = res.value
                    let outMsgs = ModMatrix.evaluate(source: .breath, normalizedValue: res.normalized, slots: preset.modSlots, channel: preset.musical.outputChannel)
                    outMsgs.forEach(emit)
                }
                pushHistory(&filteredBreathHistory, Double(filteredBreath))
            } else if cc == 1 {
                rawTilt = v
                pushHistory(&rawTiltHistory, Double(v))
                if let res = processor.processBipolar(raw: v, isTilt: true, config: preset.tilt) {
                    filteredTilt = res.value
                    let outMsgs = ModMatrix.evaluate(source: .tilt, normalizedValue: res.normalized, slots: preset.modSlots, channel: preset.musical.outputChannel)
                    outMsgs.forEach(emit)
                }
                pushHistory(&filteredTiltHistory, Double(filteredTilt))
            } else if cc == 52 {
                rawRotation = v
                pushHistory(&rawRotHistory, Double(v))
                if let res = processor.processBipolar(raw: v, isTilt: false, config: preset.rotation) {
                    filteredRotation = res.value
                    let outMsgs = ModMatrix.evaluate(source: .rotation, normalizedValue: res.normalized, slots: preset.modSlots, channel: preset.musical.outputChannel)
                    outMsgs.forEach(emit)
                }
                pushHistory(&filteredRotHistory, Double(filteredRotation))
            } else {
                appendLog(direction: "IN", summary: msg.shortDescription, isNote: false)
                emit(msg)
            }

        default:
            appendLog(direction: "IN", summary: msg.shortDescription, isNote: false)
            emit(msg)
        }
    }

    private func emit(_ msg: MIDIMessage) {
        outCounter += 1
        midiOut.send(msg)
        synth.handle(msg, bendRange: preset.musical.pitchBendRangeSemitones)
        let isNote: Bool
        switch msg {
        case .noteOn, .noteOff: isNote = true
        default: isNote = false
        }
        appendLog(direction: "OUT", summary: msg.shortDescription, isNote: isNote)
    }

    private func pushHistory(_ arr: inout [Double], _ val: Double) {
        arr.append(val)
        if arr.count > 60 { arr.removeFirst() }
    }

    private func appendLog(direction: String, summary: String, isNote: Bool) {
        if logNotesOnly && !isNote { return }
        logEntries.insert(MIDILogEntry(timestamp: Date(), direction: direction, summary: summary, isNote: isNote), at: 0)
        if logEntries.count > maxLogEntries {
            logEntries.removeLast()
        }
    }
}
