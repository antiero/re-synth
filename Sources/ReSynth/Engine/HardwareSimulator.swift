import Foundation

/// Simulates a connected ARTinoise re.corder including the exact resting CC#1 (57–64) and CC#52 (64–69)
/// idle jitter observed during live BLE-MIDI captures, so re.synth can be tested without hardware.
final class HardwareSimulator {
    var onMessage: ((MIDIMessage) -> Void)?

    private var timer: Timer?
    private(set) var isRunning = false
    var injectIdleJitter = true
    var breathTarget: Double = 0.0   // 0...127
    var tiltTarget: Double = 61.0    // 0...127
    var rotTarget: Double = 66.0     // 0...127
    private var tickCount = 0

    func start() {
        guard !isRunning else { return }
        isRunning = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func stop() {
        isRunning = false
        timer?.invalidate()
        timer = nil
    }

    func noteOn(_ note: UInt8, velocity: UInt8 = 96) {
        onMessage?(.noteOn(channel: 0, note: note, velocity: velocity))
    }

    func noteOff(_ note: UInt8) {
        onMessage?(.noteOff(channel: 0, note: note, velocity: 0))
    }

    private func tick() {
        tickCount += 1
        // Match real capture rates: CC#1 bounces ~57..64, CC#52 bounces ~64..69 at rest
        let tiltJitter = injectIdleJitter ? Double(Int.random(in: -4...3)) : 0
        let rotJitter = injectIdleJitter ? Double(Int.random(in: -2...3)) : 0

        let tiltVal = UInt8(max(0, min(127, Int((tiltTarget + tiltJitter).rounded()))))
        let rotVal = UInt8(max(0, min(127, Int((rotTarget + rotJitter).rounded()))))
        onMessage?(.cc(channel: 0, controller: 1, value: tiltVal))
        onMessage?(.cc(channel: 0, controller: 52, value: rotVal))

        if breathTarget > 0.5 || (tickCount % 4 == 0 && injectIdleJitter) {
            let bVal = UInt8(max(0, min(127, Int(breathTarget.rounded()))))
            onMessage?(.cc(channel: 0, controller: 11, value: bVal))
        }
    }
}
