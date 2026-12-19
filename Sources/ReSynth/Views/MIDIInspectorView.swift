import SwiftUI

struct MIDIInspectorView: View {
    @ObservedObject var engine: ReSynthEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("MIDI INSPECTOR")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                Toggle("Notes Only", isOn: $engine.logNotesOnly)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 10))
                Button("Clear") {
                    engine.logEntries.removeAll()
                }
                .buttonStyle(.borderless)
                .font(.system(size: 10))
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(engine.logEntries) { entry in
                        HStack(spacing: 8) {
                            Text(entry.direction)
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(entry.direction == "IN" ? Color.cyan.opacity(0.2) : (entry.direction == "SYS" ? Color.orange.opacity(0.2) : Color.mint.opacity(0.2)))
                                )
                                .foregroundStyle(entry.direction == "IN" ? .cyan : (entry.direction == "SYS" ? .orange : .mint))
                            Text(entry.summary)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(entry.isNote ? .white : .secondary)
                            Spacer()
                        }
                    }
                }
                .padding(6)
            }
            .frame(height: 110)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.black.opacity(0.45))
            )
        }
        .padding(10)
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
