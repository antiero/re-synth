import Foundation
import CoreBluetooth

struct BLEDeviceInfo: Equatable {
    var name: String = "re.corder"
    var manufacturer: String = "ARTinoise"
    var model: String = "re.corder L"
    var hardwareRevision: String = "—"
    var firmwareRevision: String = "—"
    var rssi: Int = 0
}

enum BLEConnectionState: Equatable {
    case idle
    case scanning
    case connecting
    case connected(BLEDeviceInfo)
    case bluetoothUnavailable(String)

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }

    var label: String {
        switch self {
        case .idle: return "Disconnected"
        case .scanning: return "Scanning…"
        case .connecting: return "Connecting…"
        case .connected(let info): return "\(info.name) (\(info.rssi) dBm)"
        case .bluetoothUnavailable(let msg): return msg
        }
    }
}

/// CoreBluetooth central connecting directly to ARTinoise re.corder over standard BLE-MIDI.
final class BLEMIDIClient: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let midiServiceUUID = CBUUID(string: "03B80E5A-EDE8-4B33-A751-6CE34EC4C700")
    static let midiCharUUID = CBUUID(string: "7772E5DB-3868-4112-A1A9-F2669D106BF3")
    static let deviceInfoUUID = CBUUID(string: "180A")

    var onStateChange: ((BLEConnectionState) -> Void)?
    var onMessage: ((MIDIMessage) -> Void)?

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var deviceInfo = BLEDeviceInfo()
    private var shouldAutoReconnect = false
    private var rssiTimer: Timer?

    private(set) var state: BLEConnectionState = .idle {
        didSet {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.onStateChange?(self.state)
            }
        }
    }

    func startScanning() {
        shouldAutoReconnect = true
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
            return
        }
        guard let central else { return }
        if central.state == .poweredOn {
            state = .scanning
            central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        } else {
            updateUnavailableState(for: central.state)
        }
    }

    func disconnect() {
        shouldAutoReconnect = false
        rssiTimer?.invalidate()
        rssiTimer = nil
        central?.stopScan()
        if let p = peripheral {
            central?.cancelPeripheralConnection(p)
        }
        peripheral = nil
        state = .idle
    }

    // MARK: - Timestamp-safe BLE-MIDI packet parser

    /// Parses standard BLE-MIDI packets (header byte + timestamp-low bytes + running status + optional SysEx).
    /// Handles low timestamp bytes that happen to equal 0xF0 without misidentifying them as SysEx.
    static func parseBLEMIDI(_ data: Data) -> [MIDIMessage] {
        let bytes = [UInt8](data)
        guard bytes.count >= 2 else { return [] }

        var messages: [MIDIMessage] = []
        var i = 1 // bytes[0] is BLE-MIDI header (10xxxxxx)
        var runningStatus: UInt8 = 0
        var expectTimestamp = true
        var inSysEx = false
        var sysExBuffer: [UInt8] = []

        while i < bytes.count {
            let b = bytes[i]

            if inSysEx {
                if b == 0xF7 {
                    sysExBuffer.append(0xF7)
                    messages.append(.sysex(bytes: sysExBuffer))
                    sysExBuffer.removeAll()
                    inSysEx = false
                    expectTimestamp = true
                    i += 1
                    continue
                }
                // A timestamp-low byte before F7 is valid in BLE-MIDI
                if (b & 0x80) != 0 && i + 1 < bytes.count && bytes[i + 1] == 0xF7 {
                    i += 1
                    continue
                }
                sysExBuffer.append(b)
                i += 1
                continue
            }

            if expectTimestamp {
                // Consume BLE-MIDI timestamp-low byte (bit 7 is always set)
                if (b & 0x80) != 0 {
                    i += 1
                    expectTimestamp = false
                    continue
                }
            }

            if (b & 0x80) != 0 {
                if b == 0xF0 {
                    inSysEx = true
                    sysExBuffer = [0xF0]
                    i += 1
                    continue
                }
                if b >= 0xF8 {
                    // System Real-Time single byte — skip
                    i += 1
                    expectTimestamp = true
                    continue
                }
                runningStatus = b
                i += 1
            }

            guard runningStatus != 0 else { break }
            let statusType = runningStatus & 0xF0
            let channel = runningStatus & 0x0F

            switch statusType {
            case 0x80:
                guard i + 1 < bytes.count else { i = bytes.count; break }
                messages.append(.noteOff(channel: channel, note: bytes[i] & 0x7F, velocity: bytes[i + 1] & 0x7F))
                i += 2
                expectTimestamp = true
            case 0x90:
                guard i + 1 < bytes.count else { i = bytes.count; break }
                let note = bytes[i] & 0x7F
                let vel = bytes[i + 1] & 0x7F
                if vel == 0 {
                    messages.append(.noteOff(channel: channel, note: note, velocity: 0))
                } else {
                    messages.append(.noteOn(channel: channel, note: note, velocity: vel))
                }
                i += 2
                expectTimestamp = true
            case 0xB0:
                guard i + 1 < bytes.count else { i = bytes.count; break }
                messages.append(.cc(channel: channel, controller: bytes[i] & 0x7F, value: bytes[i + 1] & 0x7F))
                i += 2
                expectTimestamp = true
            case 0xC0:
                guard i < bytes.count else { i = bytes.count; break }
                messages.append(.programChange(channel: channel, program: bytes[i] & 0x7F))
                i += 1
                expectTimestamp = true
            case 0xD0:
                guard i < bytes.count else { i = bytes.count; break }
                messages.append(.channelAftertouch(channel: channel, pressure: bytes[i] & 0x7F))
                i += 1
                expectTimestamp = true
            case 0xE0:
                guard i + 1 < bytes.count else { i = bytes.count; break }
                let lsb = Int(bytes[i] & 0x7F)
                let msb = Int(bytes[i + 1] & 0x7F)
                messages.append(.pitchBend(channel: channel, value: ((msb << 7) | lsb) - 8192))
                i += 2
                expectTimestamp = true
            default:
                i += 1
                expectTimestamp = true
            }
        }
        return messages
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            if shouldAutoReconnect {
                state = .scanning
                central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
            }
        } else {
            updateUnavailableState(for: central.state)
        }
    }

    private func updateUnavailableState(for btState: CBManagerState) {
        switch btState {
        case .poweredOff: state = .bluetoothUnavailable("Bluetooth is Off")
        case .unauthorized: state = .bluetoothUnavailable("Bluetooth Unauthorized")
        case .unsupported: state = .bluetoothUnavailable("BLE Unsupported")
        default: state = .bluetoothUnavailable("Bluetooth Initializing…")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? ""
        let lower = name.lowercased()
        guard lower.contains("re.corder") || lower.contains("artinoise") else { return }

        deviceInfo = BLEDeviceInfo(name: name, rssi: RSSI.intValue)
        self.peripheral = peripheral
        peripheral.delegate = self
        central.stopScan()
        state = .connecting
        central.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        state = .connected(deviceInfo)
        peripheral.discoverServices([Self.midiServiceUUID, Self.deviceInfoUUID])
        rssiTimer?.invalidate()
        rssiTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self, weak peripheral] _ in
            guard let self, let p = peripheral, self.state.isConnected else { return }
            p.readRSSI()
        }
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        self.peripheral = nil
        if shouldAutoReconnect {
            startScanning()
        } else {
            state = .idle
        }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        rssiTimer?.invalidate()
        rssiTimer = nil
        self.peripheral = nil
        if shouldAutoReconnect {
            startScanning()
        } else {
            state = .idle
        }
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard error == nil else { return }
        deviceInfo.rssi = RSSI.intValue
        if state.isConnected {
            state = .connected(deviceInfo)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for service in peripheral.services ?? [] {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for c in service.characteristics ?? [] {
            if c.uuid == Self.midiCharUUID {
                peripheral.setNotifyValue(true, for: c)
            } else if service.uuid == Self.deviceInfoUUID && c.properties.contains(.read) {
                peripheral.readValue(for: c)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value else { return }

        if characteristic.service?.uuid == Self.deviceInfoUUID {
            if let str = String(data: data, encoding: .utf8) {
                switch characteristic.uuid.uuidString {
                case "2A29": deviceInfo.manufacturer = str
                case "2A24": deviceInfo.model = str
                case "2A27": deviceInfo.hardwareRevision = str
                case "2A26": deviceInfo.firmwareRevision = str
                default: break
                }
                if state.isConnected {
                    state = .connected(deviceInfo)
                }
            }
            return
        }

        if characteristic.uuid == Self.midiCharUUID {
            let events = Self.parseBLEMIDI(data)
            for ev in events {
                onMessage?(ev)
            }
        }
    }
}
