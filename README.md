# re.synth *(Work in Progress)*

A low-latency, synth-enthusiast **macOS native companion** (SwiftUI + CoreBluetooth + CoreMIDI + `AVAudioEngine`) for the **ARTinoise re.corder**.

Replaces the limited official iOS Flutter app (`Runner.app`, which exposes 0 CoreMIDI ports) with a direct BLE-MIDI → Virtual CoreMIDI bridge, signal conditioning, modulation matrix, and built-in audition synth.

## Hardware Findings (Live BLE-MIDI Capture)

Tested on `re.corder L - 962B18` (HW `1.6B`, FW `00.07.07`):
- **Micro-USB is charging-only** (no USB data, serial, USB-MIDI, or DFU).
- **BLE-MIDI Service:** `03B80E5A-EDE8-4B33-A751-6CE34EC4C700`
  - Characteristic: `7772E5DB-3868-4112-A1A9-F2669D106BF3` (`read / writeNR / notify`)
- **Resting sensor jitter:** At idle, the recorder continuously sends ~16 packets/sec (`CC#1` bouncing `57–64`, `CC#52` bouncing `64–69`). `re.synth` removes this with EMA smoothing, deadzone hysteresis, and Tare center calibration.

## Features Implemented (WIP)

- Direct CoreBluetooth BLE-MIDI client with timestamp-safe packet decoding (handles `0xF0` low timestamp bytes properly)
- Built-in **Virtual re.corder Simulator** (with realistic resting jitter) for testing without hardware
- Per-axis signal conditioning (`Breath CC#11`, `Tilt CC#1`, `Rotation CC#52`) with live raw vs. filtered sparklines
- One-click **Tare** center calibration (`Space`)
- **Modulation Matrix** routing Breath, Tilt, Rotation, Note Pitch, and Velocity to any CC, Aftertouch, or Pitch Bend
- **Musical Engine:** True Legato overlap, transpose, scale lock, and harmonizer
- **Virtual CoreMIDI Out** (`re.synth Out`) for Logic, Ableton, GarageBand, Strudel, etc.
- Lightweight built-in **`AVAudioEngine` audition synth**
- 4 factory presets (*EWI Classic (CC#2)*, *Mono Lead Filter*, *Expressive Pad Stack*, *Jitter-Free Raw*)
- Live MIDI Inspector & `IN`/`OUT` packet rate badge

## Build & Run (macOS 14+)

```bash
swift build
.build/debug/ReSynth
```

Starts in **Simulator mode** by default. Toggle **Sim** off when your `re.corder` is powered on (with the official `Runner` app closed) to connect over BLE-MIDI.

## Next Steps (TODO)

- [ ] Test live end-to-end with the physical `re.corder` hardware
- [ ] Verify Tare, breath gate/curve feel, and True Legato against a mono synth
- [ ] Add JSON preset save/load & user presets
- [ ] Add MPE / per-note expression mode
- [ ] Package as a standalone `.app` bundle
