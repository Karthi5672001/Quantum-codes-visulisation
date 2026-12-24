import AppKit
import SwiftUI

struct CSSLabView: View {
    @ObservedObject var model: CSSViewModel

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            latticePanel
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                codeControls
                errorControls
                actionButtons
                demoSection
                logicalSection
                spaceTimeSection
            }
            .padding(24)
        }
        .frame(width: 400)
        .background(Color(red: 0.05, green: 0.06, blue: 0.09))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("CSS CODES")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .tracking(2)
                .foregroundStyle(Color.cyan.opacity(0.8))
            Text(model.codeTitle)
                .font(.system(size: 24, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white)
            Text(model.codeDescription)
                .font(.system(size: 12))
                .foregroundStyle(Color.secondary)
        }
    }

    private var codeControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("CODE")

            // Six families no longer fit a segmented control, so use a menu.
            Picker("Family", selection: $model.family) {
                ForEach(CodeFamily.allCases) { family in
                    Text(family.rawValue).tag(family)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()

            if model.family == .surface || model.family == .repetition {
                HStack {
                    Text(model.family == .surface ? "Distance d" : "Qubits n")
                    Spacer()
                    Picker("Size", selection: $model.distance) {
                        ForEach([3, 5, 7], id: \.self) { value in
                            Text("\(value)").tag(value)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 150)
                }
            }

            infoRow("Parameters", model.codeParameters)
            infoRow("Data qubits", "\(model.code.qubitCount)")
            infoRow("Logical qubits", "\(model.code.logicalQubitCount)")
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
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.black.opacity(0.85))
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.cyan.opacity(0.85))
            )

            HStack(spacing: 8) {
                smallButton(model.isSamplingLogicalRate ? "Sampling…" : "Sample 200") {
                    model.sampleLogicalErrorRate()
                }
                .disabled(model.isSamplingLogicalRate)
                smallButton("Reset") { model.reset() }
            }
        }
    }

    private var demoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("DEMO")
            smallButton(model.isDemoRunning ? "Running…" : "Run demo") {
                model.runDemo()
            }
            .disabled(model.isDemoRunning)

            if let caption = model.demoCaption {
                Text(caption)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.cyan.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var logicalSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("LOGICAL QUBITS")

            ForEach(Array(model.logicalX.indices), id: \.self) { index in
                logicalCard(index: index)
            }

            infoRow("Logical failures", "\(model.logicalFailures)")
            if let rate = model.sampledLogicalErrorRate {
                infoRow("Sampled logical rate", String(format: "%.1f%%", rate * 100))
            }

            Toggle(isOn: $model.showLogicalX) {
                Text("Show X̄ logical")
            }
            .toggleStyle(.switch)

            Toggle(isOn: $model.showLogicalZ) {
                Text("Show Z̄ logical")
            }
            .toggleStyle(.switch)
        }
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.8))
    }

    private func logicalCard(index: Int) -> some View {
        HStack(spacing: 8) {
            Text("L\(index)")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .frame(width: 26, alignment: .leading)
            badge("X̄", active: model.logicalX[index], color: TorusPalette.xError)
            badge("Z̄", active: model.logicalZ[index], color: TorusPalette.zError)
            Spacer()
            Text(pauli(x: model.logicalX[index], z: model.logicalZ[index]))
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

    private var spaceTimeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("SPACE-TIME")

            HStack {
                Text("Rounds")
                Spacer()
                Picker("Rounds", selection: $model.rounds) {
                    ForEach([1, 3, 5], id: \.self) { value in
                        Text("\(value)").tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 120)
            }

            HStack {
                Text("Measurement error")
                Spacer()
                Text(String(format: "%.1f%%", model.measurementErrorRate * 100))
            }
            Slider(value: $model.measurementErrorRate, in: 0...0.1, step: 0.005)

            smallButton(model.isSampling ? "Sampling…" : "Sample 100 trials") {
                model.sampleSpaceTime()
            }
            .disabled(model.isSampling || !model.supportsSpaceTime)

            if let rate = model.spaceTimeSample {
                infoRow("Space-time logical rate", String(format: "%.1f%%", rate * 100))
            }

            Text(model.supportsSpaceTime
                 ? "Repeated noisy rounds decoded over space and time."
                 : "Space-time matching needs a graphlike code; color codes use BP+OSD.")
                .font(.system(size: 10))
                .foregroundStyle(Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.8))
    }

    // MARK: - Lattice panel

    private var latticePanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                panelTitle("LATTICE")
                Spacer()
                Text(model.codeParameters)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.35))
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            LatticeView(
                code: model.code,
                family: model.family,
                distance: model.distance,
                round: model.lastRound,
                showLogicalX: model.showLogicalX,
                showLogicalZ: model.showLogicalZ
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            legend
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.035, green: 0.045, blue: 0.07))
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem("X check", TorusPalette.xError)
            legendItem("Z check", TorusPalette.zError)
            legendItem("X error", TorusPalette.xError)
            legendItem("Z error", TorusPalette.zError)
            legendItem("correction", TorusPalette.correction)
            legendItem("residual", TorusPalette.residual)
            legendItem("X̄ logical", TorusPalette.logicalX)
            legendItem("Z̄ logical", TorusPalette.logicalZ)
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

    private func smallButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .frame(maxWidth: .infinity, minHeight: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.white.opacity(0.8))
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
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
