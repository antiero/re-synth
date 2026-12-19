import Foundation
import CoreMIDI

/// Exposes a native virtual CoreMIDI output source (`re.synth Out`) visible in Logic, Ableton, GarageBand, Strudel, etc.
final class VirtualMIDIPort {
    private var client: MIDIClientRef = 0
    private var source: MIDIEndpointRef = 0
    private(set) var isActive = false
    let portName: String

    init(name: String = "re.synth Out") {
        self.portName = name
        setup()
    }

    private func setup() {
        var c: MIDIClientRef = 0
        guard MIDIClientCreateWithBlock("com.resynth.client" as CFString, &c, nil) == noErr else {
            return
        }
        client = c

        var s: MIDIEndpointRef = 0
        guard MIDISourceCreate(client, portName as CFString, &s) == noErr else {
            return
        }
        source = s
        isActive = true
    }

    func send(_ message: MIDIMessage) {
        guard isActive else { return }
        let bytes: [UInt8]
        switch message {
        case .noteOn(_, let ch, let note, let vel):
            bytes = [0x90 | (ch & 0x0F), note & 0x7F, vel & 0x7F]
        case .noteOff(_, let ch, let note, let vel):
            bytes = [0x80 | (ch & 0x0F), note & 0x7F, vel & 0x7F]
        case .cc(_, let ch, let cc, let val):
            bytes = [0xB0 | (ch & 0x0F), cc & 0x7F, val & 0x7F]
        case .programChange(_, let ch, let prog):
            bytes = [0xC0 | (ch & 0x0F), prog & 0x7F]
        case .channelAftertouch(_, let ch, let p):
            bytes = [0xD0 | (ch & 0x0F), p & 0x7F]
        case .pitchBend(_, let ch, let bend):
            let raw = max(0, min(16383, bend + 8192))
            bytes = [0xE0 | (ch & 0x0F), UInt8(raw & 0x7F), UInt8((raw >> 7) & 0x7F)]
        case .sysex(_, let data):
            bytes = data
        }

        var packetList = MIDIPacketList()
        let packet = MIDIPacketListInit(&packetList)
        _ = MIDIPacketListAdd(&packetList, MemoryLayout<MIDIPacketList>.size, packet, 0, bytes.count, bytes)
        MIDIReceived(source, &packetList)
    }

    deinit {
        if source != 0 { MIDIEndpointDispose(source) }
        if client != 0 { MIDIClientDispose(client) }
    }
}
