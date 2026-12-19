import SwiftUI

/// Dual raw-vs-filtered sparkline meter so players can visually see jitter elimination & curve shaping.
struct AxisScopeCard: View {
    let title: String
    let subtitle: String
    let rawValue: Int
    let filteredValue: Int
    let rawHistory: [Double]
    let filteredHistory: [Double]
    let accent: Color
    @Binding var config: AxisConditioning
    let isBreath: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                HStack(spacing: 10) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("RAW")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text("\(rawValue)")
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("OUT")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(accent)
                        Text("\(filteredValue)")
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(accent)
                    }
                }
            }

            // Dual sparkline
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.black.opacity(0.45))
                SparklineShape(values: rawHistory)
                    .stroke(Color.white.opacity(0.28), style: StrokeStyle(lineWidth: 1.1, dash: [3, 2]))
                    .padding(6)
                SparklineShape(values: filteredHistory)
                    .stroke(accent, lineWidth: 2.0)
                    .padding(6)
            }
            .frame(height: 58)

            // Conditioning sliders
            VStack(spacing: 6) {
                HStack {
                    Text("Smooth")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 52, alignment: .leading)
                    Slider(value: $config.smoothing, in: 0.05...1.0)
                        .tint(accent)
                    Text(String(format: "%.2f", config.smoothing))
                        .font(.system(size: 10, design: .monospaced))
                        .frame(width: 32, alignment: .trailing)
                }

                HStack {
                    Text("Deadzone")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 52, alignment: .leading)
                    Slider(value: Binding(
                        get: { Double(config.deadzone) },
                        set: { config.deadzone = Int($0.rounded()) }
                    ), in: 0...12, step: 1)
                        .tint(accent)
                    Text("\(config.deadzone)")
                        .font(.system(size: 10, design: .monospaced))
                        .frame(width: 32, alignment: .trailing)
                }

                if isBreath {
                    HStack {
                        Text("Gate")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .leading)
                        Slider(value: Binding(
                            get: { Double(config.gateThreshold) },
                            set: { config.gateThreshold = Int($0.rounded()) }
                        ), in: 0...25, step: 1)
                            .tint(accent)
                        Text("\(config.gateThreshold)")
                            .font(.system(size: 10, design: .monospaced))
                            .frame(width: 32, alignment: .trailing)
                    }
                } else {
                    HStack {
                        Text("Center")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .leading)
                        Text("\(config.centerOffset)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(accent)
                        Spacer()
                        Picker("", selection: $config.curve) {
                            ForEach(ResponseCurve.allCases) { c in
                                Text(c.rawValue).tag(c)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(width: 96)
                    }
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

struct SparklineShape: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        let stepX = rect.width / CGFloat(values.count - 1)
        for (i, v) in values.enumerated() {
            let x = CGFloat(i) * stepX
            let norm = max(0, min(1, v / 127.0))
            let y = rect.height * (1.0 - CGFloat(norm))
            if i == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }
}
