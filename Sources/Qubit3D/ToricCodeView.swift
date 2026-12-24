import AppKit
import Charts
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
                anyonsSection
                inspectorSection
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
                Picker("Size L", selection: $model.size) {
                    ForEach(3...22, id: \.self) { size in
                        Text("\(size)").tag(size)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: 80)
            }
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
                    .contentShape(Rectangle())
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
                    .contentShape(Rectangle())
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

            QSphereView(entries: model.logicalQSphereEntries, qubitCount: 2)
                .frame(maxWidth: .infinity)
                .frame(height: 150)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.black.opacity(0.35))
                )

            Text("Logical Pauli frame applied to |0̄0̄⟩.")
                .font(.system(size: 9))
                .foregroundStyle(Color.white.opacity(0.3))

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

    private var anyonsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("ANYONS")

            if let braid = model.braid {
                HStack(spacing: 8) {
                    Text("phase")
                    Text(braid.phase > 0 ? "+1" : "−1")
                        .foregroundStyle(braid.phase > 0 ? Color.green : Color.orange)
                    Spacer()
                    miniButton("Braid") { model.animateBraid() }
                        .disabled(model.isBraiding || braid.fused)
                    miniButton("Fuse") { model.fuseAnyons() }
                        .disabled(model.isBraiding || braid.fused)
                    miniButton("Clear") { model.clearBraid() }
                        .disabled(model.isBraiding)
                }
            } else {
                miniButton("Create e/m pair") { model.startBraid() }
            }

            if let message = model.braidMessage {
                Text(message)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Braid m around e to accumulate −1 (a global phase, observable only through interference); fuse them to make ψ.")
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.28))
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 11, design: .monospaced))
    }

    private var inspectorSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("INSPECTOR")

            if let cell = model.inspectedCell {
                HStack {
                    Text("cell (\(cell.x), \(cell.y))")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.6))
                    Spacer()
                    miniButton("Clear") { model.clearInspector() }
                }
                stabilizerRow(
                    title: "Star A",
                    value: model.inspectedStarValue,
                    edges: model.inspectedStarEdges
                )
                stabilizerRow(
                    title: "Plaquette B",
                    value: model.inspectedPlaquetteValue,
                    edges: model.inspectedPlaquetteEdges
                )
                Text("Values are from the last error round, before correction.")
                    .font(.system(size: 9))
                    .foregroundStyle(Color.white.opacity(0.28))
            } else {
                Text("Click the torus to inspect a star or plaquette.")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.28))
            }
        }
    }

    private func stabilizerRow(title: String, value: Int, edges: [Int]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                Spacer()
                Text(value > 0 ? "+1" : "−1")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(value > 0 ? Color.green : Color.orange)
            }
            HStack(spacing: 4) {
                ForEach(edges, id: \.self) { edge in
                    Text(model.edgeName(edge))
                        .font(.system(size: 9, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(Color(nsColor: edgeColor(edge)).opacity(0.22))
                        )
                        .foregroundStyle(Color(nsColor: edgeColor(edge)))
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.35))
        )
    }

    private func edgeColor(_ edge: Int) -> NSColor {
        switch model.edgeStatus(edge) {
        case .idle: TorusPalette.qubit
        case .xError: TorusPalette.xError
        case .zError: TorusPalette.zError
        case .both: TorusPalette.both
        case .correction: TorusPalette.correction
        case .residual: TorusPalette.residual
        }
    }

    // MARK: - Torus panel

    private var torusPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                panelTitle(displayTitle)
                Spacer()
                if model.display == .torus {
                    Text("\(model.qubitCount) qubits · drag to orbit · click to inspect")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.3))
                }
                Picker("Display", selection: $model.display) {
                    ForEach(ToricDisplay.allCases) { display in
                        Text(display.rawValue).tag(display)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 190)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            switch model.display {
            case .torus:
                TorusView(
                    visualization: model.visualization,
                    onInspect: { x, y in model.inspect(cellX: x, cellY: y) }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                legend
            case .qubits:
                gridContent
            case .threshold:
                thresholdContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.035, green: 0.045, blue: 0.07))
    }

    private var displayTitle: String {
        switch model.display {
        case .torus: "TORUS LATTICE"
        case .qubits: "QUBIT GRID"
        case .threshold: "THRESHOLD SWEEP"
        }
    }

    private var thresholdContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Logical error rate per experiment vs. physical error rate, for L = 3, 5, 7.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
                Spacer()
                miniButton("Export CSV") {
                    model.exportThresholdSamples()
                }
                .disabled(model.thresholdSamples.isEmpty)

                miniButton(model.isSweeping ? "Running…" : "Run sweep") {
                    model.runThresholdSweep()
                }
                .disabled(model.isSweeping)
            }

            HStack(spacing: 10) {
                Picker("Noise", selection: $model.noiseMode) {
                    ForEach(NoiseMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 320)

                Text(noiseHint)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.35))
                Spacer()
            }

            if model.thresholdSamples.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Text("Run the sweep to see the threshold crossing.")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.35))
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Chart {
                    ForEach(model.thresholdSamples, id: \.self) { sample in
                        LineMark(
                            x: .value("Physical error rate", sample.errorRate),
                            y: .value("Logical error rate", sample.logicalErrorRate)
                        )
                        .foregroundStyle(by: .value("Lattice", "L = \(sample.size)"))
                        .symbol(by: .value("Lattice", "L = \(sample.size)"))
                    }
                }
                .chartYScale(domain: 0...1)
                .chartXAxisLabel("physical error rate p")
                .chartYAxisLabel("logical error rate")
                .chartLegend(position: .top)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Text(thresholdCaption)
                .font(.system(size: 10))
                .foregroundStyle(Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
    }

    private var thresholdCaption: String {
        switch model.noiseMode {
        case .codeCapacity:
            "Below the threshold, growing L suppresses the logical error rate; above it, larger codes fail more often. Each point averages 200 rounds of data errors, decoded with matching (exact DP / branch-and-bound, weighted Union-Find fallback)."
        case .phenomenological:
            "Same crossing with faulty measurements: each experiment runs L rounds with data errors and noisy stabilizer outcomes, decoded in space-time. Each point averages 100 experiments."
        case .circuitLevel:
            "Gate-level noise: the full syndrome-extraction circuit with depolarizing faults on every gate, plus measurement and reset errors. Each experiment runs L rounds and is decoded in space-time with belief matching, which models correlated hook faults as single mechanisms. Each point averages 60 experiments."
        }
    }

    private var noiseHint: String {
        switch model.noiseMode {
        case .codeCapacity: "data errors only"
        case .phenomenological: "data + measurement errors, L rounds"
        case .circuitLevel: "full extraction circuit, L rounds"
        }
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem("X error", TorusPalette.xError)
            legendItem("Z error", TorusPalette.zError)
            legendItem("correction", TorusPalette.correction)
            legendItem("residual", TorusPalette.residual)
            legendRing("e anyon", TorusPalette.eAnyon)
            legendRing("m anyon", TorusPalette.mAnyon)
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

    /// Anyons are drawn as a white core inside a colored ring, so the legend
    /// shows a ring for them.
    private func legendRing(_ label: String, _ color: NSColor) -> some View {
        HStack(spacing: 5) {
            Circle().stroke(Color(nsColor: color), lineWidth: 1.5).frame(width: 8, height: 8)
            Text(label)
        }
        .font(.system(size: 9, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.5))
    }

    // MARK: - Qubit grid

    private var gridContent: some View {
        VStack(spacing: 0) {
            BlochGrid(vectors: model.playgroundVectors, size: model.size) { edge in
                model.applyPlaygroundGate(to: edge)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 16)

            gridToolbar
        }
    }

    private var gridToolbar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                miniButton(model.isDemoRunning ? "Running…" : "Run demo") {
                    model.runDemo()
                }
                .disabled(model.isDemoRunning)

                Text("H all → CNOT layer → code state → logical X̄_A")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.3))
                Spacer()
            }

            if let caption = model.demoCaption {
                Text(caption)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.cyan.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                ForEach(PlaygroundGate.allCases) { gate in
                    gateChip(gate)
                }
                Text("click a qubit to apply")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.3))
                Spacer()
            }
            .disabled(model.isDemoRunning)

            HStack(spacing: 8) {
                miniButton("H all") { model.hadamardAll() }
                miniButton("CNOT layer") { model.cnotLayer() }
                miniButton("Code state") { model.prepareCodeState() }
                miniButton("X̄_A") { model.applyLogicalX(0) }
                miniButton("Z̄_A") { model.applyLogicalZ(0) }
                miniButton("Reset") { model.resetPlayground() }
                Spacer()
            }
            .disabled(model.isDemoRunning)

            HStack(spacing: 14) {
                Text("logical")
                expectationBadge("⟨X̄_A⟩", model.logicalExpectations[0])
                expectationBadge("⟨Z̄_A⟩", model.logicalExpectations[1])
                expectationBadge("⟨X̄_B⟩", model.logicalExpectations[2])
                expectationBadge("⟨Z̄_B⟩", model.logicalExpectations[3])
            }

            Text("Each cell is one physical qubit's reduced Bloch vector. Entangling gates shrink arrows into dots - a fully entangled qubit has no local arrow left, and the logical state lives only in correlations.")
                .font(.system(size: 10))
                .foregroundStyle(Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .overlay(alignment: .top) {
            Divider().overlay(Color.white.opacity(0.08))
        }
    }

    private func gateChip(_ gate: PlaygroundGate) -> some View {
        Button {
            model.selectedGate = gate
        } label: {
            Text(gate.rawValue)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .frame(width: 30, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(model.selectedGate == gate ? Color.black.opacity(0.85) : Color.white.opacity(0.8))
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(model.selectedGate == gate ? Color.cyan.opacity(0.85) : Color.white.opacity(0.06))
        )
    }

    private func miniButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .padding(.horizontal, 10)
                .frame(height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.white.opacity(0.8))
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
        )
    }

    private func expectationBadge(_ label: String, _ value: Int) -> some View {
        HStack(spacing: 4) {
            Text(label)
            Text(value == 0 ? "0" : (value > 0 ? "+1" : "−1"))
                .foregroundStyle(value == 0 ? Color.white.opacity(0.4) : (value > 0 ? Color.green : Color.orange))
        }
        .font(.system(size: 10, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.6))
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
