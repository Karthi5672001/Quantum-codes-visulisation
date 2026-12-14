import QubitCore
import SwiftUI

struct ContentView: View {
    @StateObject private var model = QubitViewModel()

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            BlochSphereView(vector: model.blochVector)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(red: 0.035, green: 0.045, blue: 0.07))
        }
        .frame(minWidth: 960, minHeight: 640)
        .preferredColorScheme(.dark)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text("QUBIT LAB")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(2)
                    .foregroundStyle(Color.cyan.opacity(0.8))
                Text("Bloch sphere")
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white)
                Text("Apply gates and watch the state vector move.")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.secondary)
            }

            gateGrid
            readout
            Spacer(minLength: 0)
            resetButton
        }
        .padding(24)
        .frame(width: 320)
        .background(Color(red: 0.05, green: 0.06, blue: 0.09))
    }

    private var gateGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("GATES")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(Gate.allCases, id: \.self) { gate in
                    gateButton(gate)
                }
            }
        }
    }

    private func gateButton(_ gate: Gate) -> some View {
        Button {
            model.apply(gate)
        } label: {
            Text(gate.rawValue)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .frame(maxWidth: .infinity, minHeight: 42)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.white)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Color.cyan.opacity(0.25), lineWidth: 1)
        )
    }

    private var readout: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("STATE")
            VStack(alignment: .leading, spacing: 6) {
                Text("|ψ⟩ = \(format(model.amplitude0))|0⟩ + \(format(model.amplitude1))|1⟩")
                Text("P(0) = \(percent(model.probability0))   P(1) = \(percent(model.probability1))")
                Divider().overlay(Color.white.opacity(0.1))
                expectationRow("⟨X⟩", model.blochVector.x)
                expectationRow("⟨Y⟩", model.blochVector.y)
                expectationRow("⟨Z⟩", model.blochVector.z)
            }
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.85))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.35))
            )
        }
    }

    private func expectationRow(_ label: String, _ value: Double) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(String(format: "%+.3f", value))
        }
    }

    private var resetButton: some View {
        Button {
            model.reset()
        } label: {
            Text("Reset to |0⟩")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.white.opacity(0.8))
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .tracking(1.6)
            .foregroundStyle(Color.secondary)
    }

    private func format(_ value: Complex) -> String {
        if abs(value.im) < 1e-9 { return String(format: "%.3f", value.re) }
        if abs(value.re) < 1e-9 { return String(format: "%.3fi", value.im) }
        return String(format: "%.3f%+.3fi", value.re, value.im)
    }

    private func percent(_ probability: Double) -> String {
        String(format: "%.1f%%", probability * 100)
    }
}
