import Foundation
import AVFoundation

enum SynthWaveform: String, CaseIterable, Identifiable {
    case saw = "Saw"
    case triangle = "Triangle"
    case square = "Square"
    case sine = "Sine"
    var id: String { rawValue }
}

/// Lightweight built-in AVAudioEngine synth for instant auditioning without opening a DAW.
final class AuditionSynth {
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let sampleRate: Double = 44100.0

    var isEnabled: Bool = false {
        didSet {
            if isEnabled { start() } else { stop() }
        }
    }
    var waveform: SynthWaveform = .saw
    var masterGain: Float = 0.25

    // Thread-safe-enough audio parameters for lightweight preview synth
    private var targetFreq: Double = 440.0
    private var currentFreq: Double = 440.0
    private var gateOpen: Bool = false
    private var envLevel: Float = 0.0
    private var breathLevel: Float = 0.0
    private var cutoffNorm: Float = 0.7
    private var pitchBendSemis: Double = 0.0
    private var activeNote: UInt8 = 69
    private var phase: Double = 0.0
    private var lpState: Float = 0.0
    private var lock = os_unfair_lock()

    init() {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        sourceNode = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let buf = abl[0].mData!.assumingMemoryBound(to: Float.self)

            os_unfair_lock_lock(&self.lock)
            let tFreq = self.targetFreq
            let gate = self.gateOpen
            let breath = self.breathLevel
            let cut = self.cutoffNorm
            let wf = self.waveform
            let gain = self.masterGain
            os_unfair_lock_unlock(&self.lock)

            let attack: Float = 0.008
            let release: Float = 0.0025
            let minAmp: Float = gate ? max(0.08, breath) : 0.0
            let alphaCut = max(0.03, min(0.95, 0.05 + cut * 0.85))

            for i in 0..<Int(frameCount) {
                self.currentFreq += (tFreq - self.currentFreq) * 0.02
                let inc = self.currentFreq / self.sampleRate
                self.phase += inc
                if self.phase >= 1.0 { self.phase -= 1.0 }

                let raw: Float
                switch wf {
                case .saw:
                    raw = Float(2.0 * self.phase - 1.0)
                case .square:
                    raw = self.phase < 0.5 ? 0.7 : -0.7
                case .triangle:
                    raw = Float(1.0 - 4.0 * abs(self.phase - 0.5))
                case .sine:
                    raw = Float(sin(self.phase * 2.0 * Double.pi))
                }

                // Simple one-pole low-pass filter controlled by breath/cutoff
                self.lpState += alphaCut * (raw - self.lpState)

                if self.envLevel < minAmp {
                    self.envLevel = min(minAmp, self.envLevel + attack)
                } else {
                    self.envLevel = max(minAmp, self.envLevel - release)
                }

                buf[i] = self.lpState * self.envLevel * gain
            }
            return noErr
        }
        if let node = sourceNode {
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }
    }

    func start() {
        guard !engine.isRunning else { return }
        try? engine.start()
    }

    func stop() {
        guard engine.isRunning else { return }
        engine.stop()
    }

    func handle(_ msg: MIDIMessage, bendRange: Double = 2.0) {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        switch msg {
        case .noteOn(_, _, let note, let vel):
            activeNote = note
            targetFreq = MIDINote.frequency(note, bendSemitones: pitchBendSemis)
            gateOpen = true
            breathLevel = max(breathLevel, Float(vel) / 127.0)
        case .noteOff(_, _, let note, _):
            if note == activeNote {
                gateOpen = false
            }
        case .cc(_, _, let cc, let val):
            if cc == 2 || cc == 11 {
                breathLevel = Float(val) / 127.0
                cutoffNorm = max(0.15, Float(val) / 127.0)
            } else if cc == 74 {
                cutoffNorm = max(0.08, Float(val) / 127.0)
            }
        case .pitchBend(_, _, let bend):
            pitchBendSemis = (Double(bend) / 8192.0) * bendRange
            targetFreq = MIDINote.frequency(activeNote, bendSemitones: pitchBendSemis)
        default:
            break
        }
    }

    func panic() {
        os_unfair_lock_lock(&lock)
        gateOpen = false
        breathLevel = 0.0
        envLevel = 0.0
        os_unfair_lock_unlock(&lock)
    }
}
