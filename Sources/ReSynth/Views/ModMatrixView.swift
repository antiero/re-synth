import SwiftUI

struct ModMatrixView: View {
    @Binding var slots: [ModSlot]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("MODULATION MATRIX")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    slots.append(ModSlot(source: .breath, destination: .cc(74), curve: .linear, depth: 0.8))
                } label: {
                    Label("Add Route", systemImage: "plus.circle.fill")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.borderless)
            }

            if slots.isEmpty {
                Text("No modulation routes configured.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach($slots) { $slot in
                    HStack(spacing: 8) {
                        Toggle("", isOn: $slot.enabled)
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .labelsHidden()

                        Picker("", selection: $slot.source) {
                            ForEach(ModSource.allCases) { s in
                                Text(s.rawValue).tag(s)
                            }
                        }
                        .frame(width: 132)

                        Image(systemName: "arrow.right")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)

                        Picker("", selection: $slot.destination) {
                            ForEach(ModDestination.commonDestinations) { d in
                                Text(d.label).tag(d)
                            }
                        }
                        .frame(width: 132)

                        Picker("", selection: $slot.curve) {
                            ForEach(ResponseCurve.allCases) { c in
                                Text(c.rawValue).tag(c)
                            }
                        }
                        .frame(width: 82)

                        HStack(spacing: 4) {
                            Text("Depth")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Slider(value: $slot.depth, in: -1.0...1.0)
                                .frame(width: 80)
                            Text("\(Int((slot.depth * 100).rounded()))%")
                                .font(.system(size: 10, design: .monospaced))
                                .frame(width: 36, alignment: .trailing)
                        }

                        Toggle("Inv", isOn: $slot.invert)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 10))

                        Spacer()

                        Button {
                            slots.removeAll { $0.id == slot.id }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11))
                                .foregroundStyle(.red.opacity(0.75))
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.black.opacity(slot.enabled ? 0.35 : 0.15))
                    )
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(red: 0.11, green: 0.12, blue: 0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }
}
