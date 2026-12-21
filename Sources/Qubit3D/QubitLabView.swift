import AppKit
import QubitCore
import SwiftUI

struct QubitLabView: View {
    @ObservedObject var model: QubitViewModel

    var body: some View {
        HStack(spacing: 0) {
            controlRail
            centerColumn
            resultRail
        }
    }

    // MARK: - Left rail (inputs)

    private var controlRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                registerControls
                gateGrid
                entanglingGates
                if model.qubitCount == 3 {
                    threeQubitSection
                }
                circuitSection
                noiseSection
            }
            .padding(24)
        }
        .frame(width: 310)
        .background(Color(red: 0.05, green: 0.06, blue: 0.09))
    }

    // MARK: - Center (visualization)

    private var centerColumn: some View {
        VStack(spacing: 0) {
            registerPanel
            Divider().overlay(Color.white.opacity(0.08))
            qSpherePanel
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.035, green: 0.045, blue: 0.07))
    }

    // MARK: - Right rail (outputs)

    private var resultRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                resultHeader
                measurementSection
                readout
                entanglementSection
                resetButton
            }
            .padding(24)
        }
        .frame(width: 310)
        .background(Color(red: 0.05, green: 0.06, blue: 0.09))
        .overlay(alignment: .leading) {
            Divider().overlay(Color.white.opacity(0.08))
        }
    }

    private var resultHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("RESULTS")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .tracking(2)
                .foregroundStyle(Color.cyan.opacity(0.8))
            Text("Sampling & observables")
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("QUBIT LAB")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .tracking(2)
                .foregroundStyle(Color.cyan.opacity(0.8))
            Text("Register + Q-sphere")
                .font(.system(size: 24, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white)
            Text("Local Bloch vectors on top, full state below.")
                .font(.system(size: 12))
                .foregroundStyle(Color.secondary)
        }
    }

    private var registerControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("REGISTER")
            HStack {
                Text("Qubits")
                Spacer()
                Picker("Qubits", selection: $model.qubitCount) {
                    ForEach(1...3, id: \.self) { count in
                        Text("\(count)").tag(count)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 120)
            }
            HStack {
                Text("Active")
                Spacer()
                Picker("Active qubit", selection: $model.selectedQubit) {
                    ForEach(0..<model.qubitCount, id: \.self) { qubit in
                        Text("q\(qubit)").tag(qubit)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 120)
            }
        }
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.8))
    }

    private var gateGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("SINGLE-QUBIT GATES  ·  q\(model.selectedQubit)")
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
                .frame(maxWidth: .infinity, minHeight: 40)
                .contentShape(Rectangle())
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

    private var entanglingGates: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("TWO-QUBIT GATES")
            HStack(spacing: 8) {
                actionButton("CNOT q\(model.selectedQubit)→q\(model.partnerQubit)") {
                    model.applyCNOT()
                }
                actionButton("CZ") {
                    model.applyCZ()
                }
            }
            actionButton("Prepare Bell Φ⁺") {
                model.prepareBellState()
            }
        }
        .disabled(model.qubitCount < 2)
        .opacity(model.qubitCount < 2 ? 0.4 : 1)
    }

    private func actionButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .frame(maxWidth: .infinity, minHeight: 32)
                .contentShape(Rectangle())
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
    }

    private var circuitSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("CIRCUIT")
            HStack(spacing: 8) {
                actionButton("Bell") { model.loadPreset(.bell) }
                actionButton("GHZ") { model.loadPreset(.ghz) }
            }
            HStack(spacing: 8) {
                actionButton("Kickback") { model.loadPreset(.kickback) }
                actionButton("Grover") { model.loadPreset(.grover) }
            }
            actionButton("W state") { model.loadPreset(.wState) }
            HStack(spacing: 8) {
                actionButton("Import") { model.importCircuit() }
                actionButton("Export") { model.exportCircuit() }
            }
        }
    }

    private var threeQubitSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("3-QUBIT GATES")

            HStack(spacing: 8) {
                actionButton("CCX") { model.applyMulti(.toffoli) }
                actionButton("CSWAP") { model.applyMulti(.fredkin) }
                actionButton("CCZ") { model.applyMulti(.ccz) }
            }
            HStack(spacing: 8) {
                actionButton("Margolus") { model.applyMulti(.margolus) }
                actionButton("MAJ") { model.applyMulti(.majority) }
            }
            HStack(spacing: 8) {
                actionButton("D(θ)") { model.applyMulti(.deutsch) }
                actionButton("CCRz(θ)") { model.applyMulti(.ccrz) }
            }

            HStack(spacing: 8) {
                Text("θ")
                Slider(value: $model.multiGateAngle, in: 0...(2 * .pi))
                Text(String(format: "%.2f", model.multiGateAngle))
                    .frame(width: 36, alignment: .trailing)
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.7))

            Text(model.multiGateRoles)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var noiseSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("NOISE · AFTER EACH GATE")
            noiseSlider("Depolarizing", value: $model.depolarizingRate)
            noiseSlider("T1 damping γ", value: $model.t1Gamma)
            noiseSlider("T2 dephasing γ", value: $model.t2Gamma)

            Toggle(isOn: $model.densityMode) {
                Text("Density matrix (ensemble)")
            }
            .toggleStyle(.switch)
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.8))

            Text(model.densityMode
                 ? "Exact ensemble: noise averages over all branches, so arrows decay smoothly."
                 : "Sampled as a single quantum trajectory on the active qubit.")
                .font(.system(size: 10))
                .foregroundStyle(Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func noiseSlider(_ label: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                Text(String(format: "%.2f", value.wrappedValue))
            }
            Slider(value: value, in: 0...1, step: 0.05)
        }
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.8))
    }

    private var measurementSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("MEASUREMENT")
            Button {
                model.measure()
            } label: {
                Text("Sample 1000 shots")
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

            if !model.measurementCounts.isEmpty {
                let maxCount = model.measurementCounts.max() ?? 1
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(model.measurementCounts.enumerated()), id: \.offset) { index, count in
                        if count > 0 {
                            HStack(spacing: 8) {
                                Text("|\(model.state.bitString(ofBasisState: index))⟩")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.7))
                                    .frame(width: 48, alignment: .leading)
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color.cyan.opacity(0.7))
                                    .frame(width: max(2, CGFloat(count) / CGFloat(maxCount) * 100), height: 8)
                                Text("\(count)")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.5))
                            }
                        }
                    }
                }
            }
        }
    }

    private var readout: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel(model.densityMode ? "POPULATIONS" : "AMPLITUDES")
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Color.clear.frame(width: 9, height: 9)
                    Text("state")
                    Spacer()
                    Text("|a|").frame(width: 42, alignment: .trailing)
                    Text("P").frame(width: 54, alignment: .trailing)
                    Text("φ").frame(width: 42, alignment: .trailing)
                }
                .foregroundStyle(Color.white.opacity(0.35))

                ForEach(model.basisLines) { line in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(nsColor: line.phase.map { PhasePalette.nsColor(for: $0) } ?? TorusPalette.qubit))
                            .frame(width: 9, height: 9)
                        Text("|\(line.label)⟩")
                        Spacer()
                        Text(String(format: "%.3f", line.magnitude))
                            .frame(width: 42, alignment: .trailing)
                        Text(String(format: "%.1f%%", line.probability * 100))
                            .frame(width: 54, alignment: .trailing)
                        Text(line.phase.map { String(format: "%+.2f", $0) } ?? "—")
                            .frame(width: 42, alignment: .trailing)
                            .foregroundStyle(Color.white.opacity(0.55))
                    }
                }
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.85))
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.35))
            )

            sectionLabel("LOCAL PURITY")
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(model.blochVectors.enumerated()), id: \.offset) { index, vector in
                    let length = (vector.x * vector.x + vector.y * vector.y + vector.z * vector.z).squareRoot()
                    HStack {
                        Text("q\(index)")
                        Spacer()
                        Text(String(format: "|r| = %.3f", length))
                            .foregroundStyle(length < 0.999 ? Color.orange : Color.white.opacity(0.55))
                    }
                }
                if model.blochVectors.contains(where: { vector in
                    (vector.x * vector.x + vector.y * vector.y + vector.z * vector.z).squareRoot() < 0.999
                }) {
                    Text("|r| < 1 means the qubit is entangled with the register.")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.orange.opacity(0.75))
                        .padding(.top, 2)
                }
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.85))
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.35))
            )
        }
    }

    private var entanglementSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("ENTANGLEMENT · S(q|rest)")
            ForEach(0..<model.qubitCount, id: \.self) { qubit in
                HStack {
                    Text("q\(qubit) : rest")
                    Spacer()
                    Text(String(format: "%.3f bits", model.entanglementEntropy(of: qubit)))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
            }
        }
        .font(.system(size: 11, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.8))
    }

    private var resetButton: some View {
        Button {
            model.reset()
        } label: {
            Text("Reset register")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .frame(maxWidth: .infinity, minHeight: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.white.opacity(0.8))
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
    }

    // MARK: - Main panels

    private var registerPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                panelTitle("BLOCH REGISTER")
                Spacer()
                Text("drag to orbit")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.3))
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            RegisterView(vectors: model.blochVectors)
                .frame(height: 210)

            circuitStrip
        }
    }

    private var circuitStrip: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    if model.operations.isEmpty {
                        Text("Apply gates to build a circuit.")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.3))
                    } else {
                        ForEach(Array(model.operations.enumerated()), id: \.element.id) { index, operation in
                            circuitChip(operation, applied: index < model.cursor)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 26)
            }

            HStack(spacing: 8) {
                transportButton("backward.end.fill") { model.jumpToStart() }
                transportButton("backward.fill") { model.stepBackward() }
                transportButton(model.isPlaying ? "pause.fill" : "play.fill") { model.togglePlay() }
                transportButton("forward.fill") { model.stepForward() }
                transportButton("forward.end.fill") { model.jumpToEnd() }

                Spacer()

                Text("step \(model.cursor)/\(model.operations.count)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.4))

                Button {
                    model.reset()
                } label: {
                    Text("clear")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.white.opacity(0.5))
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                )
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) {
            Divider().overlay(Color.white.opacity(0.06))
        }
    }

    private func circuitChip(_ operation: CircuitOperation, applied: Bool) -> some View {
        Text(operation.label)
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(applied ? Color.cyan.opacity(0.22) : Color.white.opacity(0.05))
            )
            .foregroundStyle(applied ? Color.cyan : Color.white.opacity(0.35))
    }

    private func transportButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 26, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.white.opacity(0.75))
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
    }

    private var qSpherePanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                panelTitle(model.densityMode ? "DENSITY MATRIX" : "Q-SPHERE")
                Spacer()
                if !model.densityMode {
                    phaseLegend
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            if model.densityMode {
                VStack(spacing: 8) {
                    Spacer()
                    Text("Mixed state - no Q-sphere")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.4))
                    Text("A density matrix has no single amplitude vector. Read the Bloch register and the populations instead.")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.3))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                QSphereView(entries: model.qSphereEntries, qubitCount: model.qubitCount)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var phaseLegend: some View {
        HStack(spacing: 6) {
            Text("−π")
            LinearGradient(gradient: phaseGradient, startPoint: .leading, endPoint: .trailing)
                .frame(width: 110, height: 8)
                .clipShape(Capsule())
            Text("π")
        }
        .font(.system(size: 9, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.45))
    }

    private var phaseGradient: Gradient {
        let stops = stride(from: -1.0, through: 1.0, by: 0.125).map { value in
            Gradient.Stop(
                color: Color(nsColor: PhasePalette.nsColor(for: value * .pi)),
                location: (value + 1) / 2
            )
        }
        return Gradient(stops: stops)
    }

    // MARK: - Helpers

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
