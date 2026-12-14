import AppKit
import SwiftUI

struct ToricCodeView: View {
    @ObservedObject var model: ToricViewModel

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            torusPanel
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                latticeControls
                errorControls
                actionButtons
                logicalSection
                monteCarloSection
            }
            .padding(24)
        }
        .frame(width: 340)
        .background(Color(red: 0.05, green: 0.06, blue: 0.09))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("TORIC CODE LAB")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .tracking(2)
                .foregroundStyle(Color.cyan.opacity(0.8))
            Text("Toric code on a torus")
                .font(.system(size: 24, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white)
            Text("2L² physical qubits encode 2 logical qubits.")
                .font(.system(size: 12))
                .foregroundStyle(Color.secondary)
        }
    }

    private var latticeControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("LATTICE")
            HStack {
                Text("Size L")
                Spacer()
                Text("\(model.size) × \(model.size)")
            }
            Slider(
                value: Binding(
                    get: { Double(model.size) },
                    set: { model.size = Int($0.rounded()) }
                ),
                in: 3...8,
                step: 1
            )
            infoRow("Physical qubits", "\(model.qubitCount)")
            infoRow("Logical qubits", "2")
        }
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.8))
    }

    private var errorControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("ERRORS")
            HStack {
                Text("Error rate p")
                Spacer()
                Text(String(format: "%.1f%%", model.errorRate * 100))
            }
            Slider(value: $model.errorRate, in: 0...0.2, step: 0.005)
            Text("Independent X and Z errors per qubit, per round.")
                .font(.system(size: 10))
                .foregroundStyle(Color.secondary)
        }
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.8))
    }

    private var actionButtons: some View {
        VStack(spacing: 8) {
            Button {
                model.runRound()
            } label: {
                Text("Run error-correction round")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .frame(maxWidth: .infinity, minHeight: 38)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.black.opacity(0.85))
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.cyan.opacity(0.85))
            )

            Button {
                model.reset()
            } label: {
                Text("Reset")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.white.opacity(0.75))
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            )
        }
    }

    private var logicalSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("LOGICAL QUBITS")
            logicalCard(name: "A", x: model.logicalX[0], z: model.logicalZ[0])
            logicalCard(name: "B", x: model.logicalX[1], z: model.logicalZ[1])
            infoRow("Logical failures", "\(model.logicalFailures)")

            Toggle(isOn: $model.showLogicalZ) {
                Text("Show Z̄ loops")
            }
            .toggleStyle(.switch)

            Toggle(isOn: $model.showLogicalX) {
                Text("Show X̄ loops")
            }
            .toggleStyle(.switch)
        }
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.8))
    }

    private func logicalCard(name: String, x: Bool, z: Bool) -> some View {
        HStack(spacing: 8) {
            Text("L\(name)")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .frame(width: 26, alignment: .leading)
            badge("X̄", active: x, color: TorusPalette.xError)
            badge("Z̄", active: z, color: TorusPalette.zError)
            Spacer()
            Text(pauli(x: x, z: z))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.6))
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.35))
        )
    }

    private func badge(_ label: String, active: Bool, color: NSColor) -> some View {
        Text(label)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(active ? Color(nsColor: color).opacity(0.3) : Color.white.opacity(0.05))
            )
            .foregroundStyle(active ? Color(nsColor: color) : Color.white.opacity(0.3))
    }

    private var monteCarloSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("MONTE CARLO")
            Button {
                model.sampleLogicalErrorRate()
            } label: {
                Text("Sample 200 rounds")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.white.opacity(0.85))
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )

            if let rate = model.sampledLogicalErrorRate {
                infoRow("Logical error rate", String(format: "%.1f%%", rate * 100))
                    .font(.system(size: 12, design: .monospaced))
            }
        }
    }

    // MARK: - Torus panel

    private var torusPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                panelTitle("TORUS LATTICE")
                Spacer()
                Text("\(model.qubitCount) qubits · drag to orbit")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.3))
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            TorusView(visualization: model.visualization)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            legend
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.035, green: 0.045, blue: 0.07))
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem("X error", TorusPalette.xError)
            legendItem("Z error", TorusPalette.zError)
            legendItem("correction", TorusPalette.correction)
            legendItem("residual", TorusPalette.residual)
            legendItem("e anyon", TorusPalette.eAnyon)
            legendItem("m anyon", TorusPalette.mAnyon)
            legendItem("X̄ loop", TorusPalette.logicalX)
            legendItem("Z̄ loop", TorusPalette.logicalZ)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .overlay(alignment: .top) {
            Divider().overlay(Color.white.opacity(0.08))
        }
    }

    private func legendItem(_ label: String, _ color: NSColor) -> some View {
        HStack(spacing: 5) {
            Circle().fill(Color(nsColor: color)).frame(width: 7, height: 7)
            Text(label)
        }
        .font(.system(size: 9, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.5))
    }

    // MARK: - Helpers

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
        }
        .foregroundStyle(Color.white.opacity(0.7))
    }

    private func pauli(x: Bool, z: Bool) -> String {
        switch (x, z) {
        case (false, false): "I"
        case (true, false): "X"
        case (false, true): "Z"
        case (true, true): "Y"
        }
    }

    private func panelTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .tracking(1.6)
            .foregroundStyle(Color.white.opacity(0.5))
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .tracking(1.6)
            .foregroundStyle(Color.secondary)
    }
}
