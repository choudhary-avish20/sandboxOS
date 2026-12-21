import SandboxCore
import SwiftUI

@main
struct SandboxOSApp: App {
    var body: some Scene {
        Window("SandboxOS", id: "workbench") {
            InputProbe()
        }
        .windowResizability(.contentSize)
    }
}

// A small input diagnostic while the production machine is under development.
private struct InputProbe: View {
    @State private var buttons: K8Buttons = []
    private let lines: [(String, K8Buttons)] = [
        ("Select", .select), ("Start", .start), ("B", .b), ("A", .a),
        ("Right", .right), ("Left", .left), ("Down", .down), ("Up", .up)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Label("K8 input", systemImage: "gamecontroller")
                    .font(.title2.bold())
                Spacer()
                Text(String(format: "0x%02X", buttons.rawValue))
                    .font(.system(.title2, design: .monospaced).bold())
            }
            HStack(spacing: 8) {
                ForEach(lines, id: \.0) { name, line in
                    let active = buttons.contains(line)
                    Button {
                        buttons.formSymmetricDifference(line)
                    } label: {
                        VStack(spacing: 8) {
                            Text(active ? "1" : "0")
                                .font(.system(.title, design: .monospaced))
                            Text(name).font(.callout)
                        }
                        .frame(width: 62, height: 80)
                        .background(active ? Color.accentColor : Color.secondary.opacity(0.1),
                                    in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(active ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(name)
                    .accessibilityValue(active ? "Pressed" : "Released")
                }
            }
            HStack {
                Text("Toggle buttons to combine their bits.").foregroundStyle(.secondary)
                Spacer()
                Button("Clear") { buttons = [] }.disabled(buttons.isEmpty)
            }
        }
        .padding(28)
        .fixedSize()
    }
}
