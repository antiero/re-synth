import SwiftUI

struct ContentView: View {
    @ObservedObject var engine: ReSynthEngine
    @State private var showInspector = true

    private let simNotes: [(String, UInt8)] = [
        ("C5", 72), ("D5", 74), ("E5", 76), ("F5", 77),
        ("G5", 79), ("A5", 81), ("B5", 83), ("C6", 84)
    ]

    var body: some View {
        ZStack {
            Color(red: 0.07, green: 0.075, blue: 0.09).ignoresSafeArea()

            VStack(spacing: 12) {
                headerBar

                ScrollView {
                    VStack(spacing: 12) {
                        // 3 Dual Sparkline Conditioning Cards
                        HStack(spacing: 12) {
                            AxisScopeCard(
                                title: "Breath",
                                subtitle: "CC#11 → curve/gate",
                                rawValue: engine.rawBreath,
                                filteredValue: engine.filteredBreath,
                                rawHistory: engine.rawBreathHistory,
                                filteredHistory: engine.filteredBreathHistory,
                                accent: .cyan,
                                config: $engine.preset.breath,
                                isBreath: true
                            )
                            AxisScopeCard(
                                title: "Tilt / Mod",
                                subtitle: "CC#1 → Tare/EMA",
                                rawValue: engine.rawTilt,
                                filteredValue: engine.filteredTilt,
                                rawHistory: engine.rawTiltHistory,
                                filteredHistory: engine.filteredTiltHistory,
                                accent: .orange,
                                config: $engine.preset.tilt,
                                isBreath: false
                            )
                            AxisScopeCard(
                                title: "Rotation",
                                subtitle: "CC#52 → Tare/EMA",
                                rawValue: engine.rawRotation,
                                filteredValue: engine.filteredRotation,
                                rawHistory: engine.rawRotHistory,
                                filteredHistory: engine.filteredRotHistory,
                                accent: .mint,
                                config: $engine.preset.rotation,
                                isBreath: false
                            )
                        }

                        // Musical Engine + Audition Synth Bar
                        musicalControlStrip

                        // Modulation Matrix
                        ModMatrixView(slots: $engine.preset.modSlots)

                        // Interactive Hardware Simulator Strip (shown when Simulator mode is active)
                        if engine.useSimulator {
                            simulatorStrip
                        }

                        if showInspector {
                            MIDIInspectorView(engine: engine)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text("re.synth")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("ARTinoise re.corder → Virtual CoreMIDI")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            // Connection pill
            HStack(spacing: 6) {
                Circle()
                    .fill(engine.useSimulator ? Color.purple : (engine.connectionState.isConnected ? Color.green : Color.orange))
                    .frame(width: 8, height: 8)
                Text(engine.useSimulator ? "SIMULATOR" : engine.connectionState.label)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.white.opacity(0.08)))

            // Jitter reduction badge
            HStack(spacing: 6) {
                Text("IN \(engine.rawPacketsPerSec)/s")
                    .foregroundStyle(.secondary)
                Image(systemName: "arrow.right")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                Text("OUT \(engine.outPacketsPerSec)/s")
                    .foregroundStyle(.mint)
            }
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.black.opacity(0.35)))

            Spacer()

            // Preset selector
            Picker("Preset", selection: Binding(
                get: { engine.preset.id },
                set: { id in
                    if let p = engine.presets.first(where: { $0.id == id }) {
                        engine.selectPreset(p)
                    }
                }
            )) {
                ForEach(engine.presets) { p in
                    Text(p.name).tag(p.id)
                }
            }
            .frame(width: 185)

            Toggle("Sim", isOn: $engine.useSimulator)
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("Toggle between live BLE-MIDI re.corder and built-in hardware simulator")

            Button {
                engine.tareSensors()
            } label: {
                Label("Tare", systemImage: "scope")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .help("Zero current Tilt & Rotation resting values (Space)")

            Button {
                engine.panic()
            } label: {
                Text("PANIC")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
            }
            .buttonStyle(.borderedProminent)
            .tint(.red.opacity(0.8))

            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    showInspector.toggle()
                }
            } label: {
                Image(systemName: "terminal")
                    .font(.system(size: 12))
            }
            .buttonStyle(.bordered)
            .help("Toggle MIDI Inspector")
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private var musicalControlStrip: some View {
        HStack(spacing: 16) {
            // Note display
            VStack(spacing: 1) {
                Text("NOTE")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(.secondary)
                Text(engine.activeNoteName)
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .foregroundStyle(.cyan)
            }
            .frame(width: 48)

            Divider().frame(height: 28)

            // True Legato
            Toggle("True Legato", isOn: $engine.preset.musical.trueLegato)
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.system(size: 11, weight: .medium))

            // Transpose
            HStack(spacing: 6) {
                Text("Transp")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Stepper("\(engine.preset.musical.transpose >= 0 ? "+" : "")\(engine.preset.musical.transpose) st",
                        value: $engine.preset.musical.transpose, in: -24...24)
                    .font(.system(size: 11, design: .monospaced))
                    .frame(width: 110)
            }

            // Scale lock
            HStack(spacing: 6) {
                Toggle("Scale", isOn: $engine.preset.musical.scaleLockEnabled)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))
                Picker("", selection: $engine.preset.musical.scale) {
                    ForEach(ScaleType.allCases) { s in
                        Text(s.rawValue).tag(s)
                    }
                }
                .frame(width: 115)
                .disabled(!engine.preset.musical.scaleLockEnabled)
            }

            // Output channel
            HStack(spacing: 4) {
                Text("Ch")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Picker("", selection: $engine.preset.musical.outputChannel) {
                    ForEach(0..<16, id: \.self) { ch in
                        Text("\(ch + 1)").tag(UInt8(ch))
                    }
                }
                .frame(width: 56)
            }

            Spacer()

            // Built-in audition synth
            HStack(spacing: 8) {
                Toggle("Audition Synth", isOn: $engine.synthEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 11, weight: .medium))
                Picker("", selection: $engine.synthWaveform) {
                    ForEach(SynthWaveform.allCases) { wf in
                        Text(wf.rawValue).tag(wf)
                    }
                }
                .frame(width: 86)
                .disabled(!engine.synthEnabled)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(red: 0.11, green: 0.12, blue: 0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private var simulatorStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("VIRTUAL RE.CORDER SIMULATOR", systemImage: "waveform.path.ecg")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.purple.opacity(0.95))
                Spacer()
                Toggle("Inject Idle Jitter (matches real HW)", isOn: $engine.simulatorJitter)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 10))
            }

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Breath: \(Int(engine.simulator.breathTarget))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.cyan)
                    Slider(value: Binding(
                        get: { engine.simulator.breathTarget },
                        set: { engine.simulator.breathTarget = $0 }
                    ), in: 0...127)
                        .tint(.cyan)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Tilt: \(Int(engine.simulator.tiltTarget))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.orange)
                    Slider(value: Binding(
                        get: { engine.simulator.tiltTarget },
                        set: { engine.simulator.tiltTarget = $0 }
                    ), in: 0...127)
                        .tint(.orange)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Rotation: \(Int(engine.simulator.rotTarget))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.mint)
                    Slider(value: Binding(
                        get: { engine.simulator.rotTarget },
                        set: { engine.simulator.rotTarget = $0 }
                    ), in: 0...127)
                        .tint(.mint)
                }
            }

            HStack(spacing: 6) {
                ForEach(simNotes, id: \.1) { label, midi in
                    Button(label) {
                        engine.simulator.noteOn(midi, velocity: UInt8(max(45, Int(engine.simulator.breathTarget))))
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                            engine.simulator.noteOff(midi)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                }
                Spacer()
                Text("Tip: Turn on Audition Synth or route \"re.synth Out\" into your DAW!")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.purple.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.purple.opacity(0.28), lineWidth: 1)
                )
        )
    }
}
