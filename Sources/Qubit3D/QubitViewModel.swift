import AppKit
import Combine
import Foundation
import QubitCore
import UniformTypeIdentifiers

struct BasisLine: Identifiable {
    let id: Int
    let label: String
    let magnitude: Double
    let probability: Double
    let phase: Double?
}

struct CircuitOperation: Identifiable, Equatable, Codable {
    let id: UUID
    let gate: Gate
    let target: Int
    let control: Int?

    var label: String {
        if let control {
            return "\(gate.rawValue) q\(control)→q\(target)"
        }
        return "\(gate.rawValue) q\(target)"
    }
}

enum CircuitPreset: String, CaseIterable, Identifiable {
    case bell = "Bell"
    case ghz = "GHZ"
    case kickback = "Kickback"
    case grover = "Grover"

    var id: String { rawValue }
}

struct CircuitDocument: Codable {
    var qubitCount: Int
    var operations: [CircuitOperation]
}

@MainActor
final class QubitViewModel: ObservableObject {
    @Published private(set) var state = QuantumState(qubitCount: 2)

    @Published var qubitCount = 2 {
        didSet {
            guard qubitCount != oldValue else { return }
            selectedQubit = min(selectedQubit, qubitCount - 1)
            resetCircuit()
        }
    }

    @Published var selectedQubit = 0

    @Published var depolarizingRate = 0.0 {
        didSet { if depolarizingRate != oldValue { recompute() } }
    }
    @Published var t1Gamma = 0.0 {
        didSet { if t1Gamma != oldValue { recompute() } }
    }
    @Published var t2Gamma = 0.0 {
        didSet { if t2Gamma != oldValue { recompute() } }
    }

    @Published var densityMode = false {
        didSet { if densityMode != oldValue { recompute() } }
    }

    @Published private(set) var measurementCounts: [Int] = []

    @Published private(set) var operations: [CircuitOperation] = []
    @Published private(set) var cursor = 0
    @Published private(set) var isPlaying = false

    private var rng = SeededGenerator(seed: 0xACE5)
    private var density = DensityMatrix(qubitCount: 2)

    var blochVectors: [SIMD3<Double>] {
        densityMode
            ? density.blochVectors()
            : (0..<qubitCount).map { state.blochVector(of: $0) }
    }

    var qSphereEntries: [QSphereEntry] { state.qSphereEntries() }

    var basisLines: [BasisLine] {
        if densityMode {
            let probabilities = density.probabilities()
            return probabilities.indices.map { index in
                BasisLine(
                    id: index,
                    label: state.bitString(ofBasisState: index),
                    magnitude: probabilities[index].squareRoot(),
                    probability: probabilities[index],
                    phase: nil
                )
            }
        }

        return state.qSphereEntries().map { entry in
            BasisLine(
                id: entry.basisIndex,
                label: state.bitString(ofBasisState: entry.basisIndex),
                magnitude: entry.magnitude,
                probability: entry.probability,
                phase: entry.phase
            )
        }
    }

    var partnerQubit: Int {
        qubitCount > 1 ? (selectedQubit + 1) % qubitCount : selectedQubit
    }

    // MARK: - Circuit building

    func apply(_ gate: Gate) {
        append(CircuitOperation(id: UUID(), gate: gate, target: selectedQubit, control: nil))
    }

    func applyCNOT() {
        guard qubitCount > 1 else { return }
        append(CircuitOperation(id: UUID(), gate: .x, target: partnerQubit, control: selectedQubit))
    }

    func applyCZ() {
        guard qubitCount > 1 else { return }
        append(CircuitOperation(id: UUID(), gate: .z, target: partnerQubit, control: selectedQubit))
    }

    func prepareBellState() {
        loadPreset(.bell)
    }

    func reset() {
        resetCircuit()
    }

    // MARK: - Presets and files

    func loadPreset(_ preset: CircuitPreset) {
        switch preset {
        case .bell:
            setCircuit(qubitCount: 2, operations: [
                operation(.h, 0),
                operation(.x, 1, control: 0),
            ])
        case .ghz:
            setCircuit(qubitCount: 3, operations: [
                operation(.h, 0),
                operation(.x, 1, control: 0),
                operation(.x, 2, control: 1),
            ])
        case .kickback:
            setCircuit(qubitCount: 2, operations: [
                operation(.x, 1),
                operation(.h, 1),
                operation(.h, 0),
                operation(.x, 1, control: 0),
            ])
        case .grover:
            setCircuit(qubitCount: 2, operations: [
                operation(.h, 0), operation(.h, 1),
                operation(.z, 1, control: 0),
                operation(.h, 0), operation(.h, 1),
                operation(.x, 0), operation(.x, 1),
                operation(.z, 1, control: 0),
                operation(.x, 0), operation(.x, 1),
                operation(.h, 0), operation(.h, 1),
            ])
        }
    }

    func exportCircuit() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "circuit.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let document = CircuitDocument(qubitCount: qubitCount, operations: operations)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(document) else { return }
        try? data.write(to: url)
    }

    func importCircuit() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url),
              let document = try? JSONDecoder().decode(CircuitDocument.self, from: data),
              (1...3).contains(document.qubitCount),
              document.operations.allSatisfy({ operation in
                  (0..<document.qubitCount).contains(operation.target)
                      && (operation.control.map { (0..<document.qubitCount).contains($0) } ?? true)
              })
        else { return }

        setCircuit(qubitCount: document.qubitCount, operations: document.operations)
    }

    private func operation(_ gate: Gate, _ target: Int, control: Int? = nil) -> CircuitOperation {
        CircuitOperation(id: UUID(), gate: gate, target: target, control: control)
    }

    private func setCircuit(qubitCount newQubitCount: Int, operations newOperations: [CircuitOperation]) {
        if qubitCount != newQubitCount {
            qubitCount = newQubitCount
        }
        operations = newOperations
        cursor = operations.count
        selectedQubit = 0
        isPlaying = false
        recompute()
    }

    // MARK: - Transport

    func stepForward() {
        guard cursor < operations.count else { return }
        cursor += 1
        recompute()
    }

    func stepBackward() {
        guard cursor > 0 else { return }
        cursor -= 1
        recompute()
    }

    func jumpToStart() {
        cursor = 0
        recompute()
    }

    func jumpToEnd() {
        cursor = operations.count
        recompute()
    }

    func togglePlay() {
        if isPlaying {
            isPlaying = false
            return
        }
        guard cursor < operations.count else { return }
        isPlaying = true
        Task {
            while isPlaying && cursor < operations.count {
                stepForward()
                try? await Task.sleep(for: .milliseconds(400))
            }
            isPlaying = false
        }
    }

    // MARK: - Measurement

    func measure(shots: Int = 1000) {
        if densityMode {
            measurementCounts = density.measurementCounts(shots: shots, using: &rng)
            return
        }
        var counts = [Int](repeating: 0, count: state.dimension)
        for _ in 0..<shots {
            counts[state.sampleBasisState(using: &rng)] += 1
        }
        measurementCounts = counts
    }

    // MARK: - Internals

    private func append(_ operation: CircuitOperation) {
        operations = Array(operations.prefix(cursor))
        operations.append(operation)
        cursor = operations.count
        recompute()
    }

    private func recompute() {
        rng = SeededGenerator(seed: 0xACE5)

        var rebuilt = QuantumState(qubitCount: qubitCount)
        var rebuiltDensity = DensityMatrix(qubitCount: qubitCount)

        for operation in operations.prefix(cursor) {
            if let control = operation.control {
                rebuilt.applyControlled(operation.gate, control: control, target: operation.target)
                rebuiltDensity.applyControlled(operation.gate, control: control, target: operation.target)
                applyNoise(to: &rebuilt, qubit: control)
                applyNoise(to: &rebuiltDensity, qubit: control)
            } else {
                rebuilt.apply(operation.gate, to: operation.target)
                rebuiltDensity.apply(operation.gate, to: operation.target)
            }
            applyNoise(to: &rebuilt, qubit: operation.target)
            applyNoise(to: &rebuiltDensity, qubit: operation.target)
        }

        state = rebuilt
        density = rebuiltDensity
        measurementCounts = []
    }

    private func applyNoise(to state: inout QuantumState, qubit: Int) {
        if depolarizingRate > 0 {
            state.applyDepolarizing(depolarizingRate, to: qubit, using: &rng)
        }
        if t1Gamma > 0 {
            state.applyAmplitudeDamping(t1Gamma, to: qubit, using: &rng)
        }
        if t2Gamma > 0 {
            state.applyPhaseDamping(t2Gamma, to: qubit, using: &rng)
        }
    }

    private func applyNoise(to density: inout DensityMatrix, qubit: Int) {
        if depolarizingRate > 0 {
            density.applyDepolarizing(depolarizingRate, to: qubit)
        }
        if t1Gamma > 0 {
            density.applyAmplitudeDamping(t1Gamma, to: qubit)
        }
        if t2Gamma > 0 {
            density.applyPhaseDamping(t2Gamma, to: qubit)
        }
    }

    private func resetCircuit() {
        operations = []
        cursor = 0
        isPlaying = false
        recompute()
    }
}
