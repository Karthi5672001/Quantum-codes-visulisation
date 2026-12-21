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

/// One kind of operation in the Qubit Lab circuit.
enum CircuitGate: Equatable, Codable {
    case single(Gate)
    case controlled(Gate)
    case multi(MultiQubitGate)
    case rotation(RotationAxis)
    case controlledRotation(RotationAxis)
}

struct CircuitOperation: Identifiable, Equatable, Codable {
    let id: UUID
    let kind: CircuitGate
    /// Involved qubits in gate order (see `MultiQubitGate` role conventions).
    let qubits: [Int]
    /// Angle for parameterized gates.
    let parameter: Double?

    var label: String {
        switch kind {
        case .single(let gate):
            return "\(gate.rawValue) q\(qubits[0])"
        case .controlled(let gate):
            return "\(gate.rawValue) q\(qubits[0])→q\(qubits[1])"
        case .multi(let gate):
            let names = qubits.map { "q\($0)" }.joined(separator: ",")
            return "\(gate.rawValue) [\(names)]"
        case .rotation(let axis):
            return "R\(axis.rawValue) q\(qubits[0])"
        case .controlledRotation(let axis):
            return "cR\(axis.rawValue) q\(qubits[0])→q\(qubits[1])"
        }
    }
}

extension CircuitOperation {
    private enum CodingKeys: String, CodingKey {
        case id
        case kind
        case qubits
        case parameter
        case legacyGate = "gate"
        case legacyTarget = "target"
        case legacyControl = "control"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)

        if let kind = try container.decodeIfPresent(CircuitGate.self, forKey: .kind) {
            self.kind = kind
            qubits = try container.decode([Int].self, forKey: .qubits)
            parameter = try container.decodeIfPresent(Double.self, forKey: .parameter)
        } else {
            // Legacy format: gate + target + optional control.
            let gate = try container.decode(Gate.self, forKey: .legacyGate)
            let target = try container.decode(Int.self, forKey: .legacyTarget)
            if let control = try container.decodeIfPresent(Int.self, forKey: .legacyControl) {
                kind = .controlled(gate)
                qubits = [control, target]
            } else {
                kind = .single(gate)
                qubits = [target]
            }
            parameter = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encode(qubits, forKey: .qubits)
        try container.encodeIfPresent(parameter, forKey: .parameter)
    }
}

enum CircuitPreset: String, CaseIterable, Identifiable {
    case bell = "Bell"
    case ghz = "GHZ"
    case kickback = "Kickback"
    case grover = "Grover"
    case wState = "W state"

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
    @Published var multiGateAngle = Double.pi / 2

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

    var multiGateRoles: String {
        guard qubitCount == 3 else { return "" }
        let others = (0..<3).filter { $0 != selectedQubit }
        return "CCX/CCZ: q\(others[0]),q\(others[1]) + q\(selectedQubit) · CSWAP: q\(selectedQubit) controls q\(others[0]),q\(others[1])"
    }

    func entanglementEntropy(of qubit: Int) -> Double {
        densityMode
            ? density.entanglementEntropy(of: qubit)
            : state.entanglementEntropy(bipartition: [qubit])
    }

    // MARK: - Circuit building

    func apply(_ gate: Gate) {
        append(CircuitOperation(id: UUID(), kind: .single(gate), qubits: [selectedQubit], parameter: nil))
    }

    func applyCNOT() {
        guard qubitCount > 1 else { return }
        append(CircuitOperation(id: UUID(), kind: .controlled(.x), qubits: [selectedQubit, partnerQubit], parameter: nil))
    }

    func applyCZ() {
        guard qubitCount > 1 else { return }
        append(CircuitOperation(id: UUID(), kind: .controlled(.z), qubits: [selectedQubit, partnerQubit], parameter: nil))
    }

    func applyMulti(_ gate: MultiQubitGate) {
        guard qubitCount == 3 else { return }
        let others = (0..<3).filter { $0 != selectedQubit }
        let qubits: [Int]
        switch gate {
        case .fredkin:
            qubits = [selectedQubit, others[0], others[1]]
        case .ccz, .majority:
            qubits = [selectedQubit, others[0], others[1]]
        default:
            qubits = [others[0], others[1], selectedQubit]
        }
        append(CircuitOperation(
            id: UUID(),
            kind: .multi(gate),
            qubits: qubits,
            parameter: gate.usesParameter ? multiGateAngle : nil
        ))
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
                operation(.single(.h), [0]),
                operation(.controlled(.x), [0, 1]),
            ])
        case .ghz:
            setCircuit(qubitCount: 3, operations: [
                operation(.single(.h), [0]),
                operation(.controlled(.x), [0, 1]),
                operation(.controlled(.x), [1, 2]),
            ])
        case .kickback:
            setCircuit(qubitCount: 2, operations: [
                operation(.single(.x), [1]),
                operation(.single(.h), [1]),
                operation(.single(.h), [0]),
                operation(.controlled(.x), [0, 1]),
            ])
        case .grover:
            setCircuit(qubitCount: 2, operations: [
                operation(.single(.h), [0]), operation(.single(.h), [1]),
                operation(.controlled(.z), [0, 1]),
                operation(.single(.h), [0]), operation(.single(.h), [1]),
                operation(.single(.x), [0]), operation(.single(.x), [1]),
                operation(.controlled(.z), [0, 1]),
                operation(.single(.x), [0]), operation(.single(.x), [1]),
                operation(.single(.h), [0]), operation(.single(.h), [1]),
            ])
        case .wState:
            let theta = 2 * acos((2.0 / 3.0).squareRoot())
            setCircuit(qubitCount: 3, operations: [
                operation(.rotation(.y), [0], parameter: theta),
                operation(.single(.x), [0]),
                operation(.controlledRotation(.y), [0, 1], parameter: .pi / 2),
                operation(.single(.x), [1]),
                operation(.multi(.toffoli), [0, 1, 2]),
                operation(.single(.x), [0]),
                operation(.single(.x), [1]),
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
                  !operation.qubits.isEmpty
                      && operation.qubits.allSatisfy { (0..<document.qubitCount).contains($0) }
              })
        else { return }

        setCircuit(qubitCount: document.qubitCount, operations: document.operations)
    }

    private func operation(_ kind: CircuitGate, _ qubits: [Int], parameter: Double? = nil) -> CircuitOperation {
        CircuitOperation(id: UUID(), kind: kind, qubits: qubits, parameter: parameter)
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
            apply(operation, to: &rebuilt)
            apply(operation, to: &rebuiltDensity)
            for qubit in operation.qubits {
                applyNoise(to: &rebuilt, qubit: qubit)
                applyNoise(to: &rebuiltDensity, qubit: qubit)
            }
        }

        state = rebuilt
        density = rebuiltDensity
        measurementCounts = []
    }

    private func apply(_ operation: CircuitOperation, to state: inout QuantumState) {
        switch operation.kind {
        case .single(let gate):
            state.apply(gate, to: operation.qubits[0])
        case .controlled(let gate):
            state.applyControlled(gate, control: operation.qubits[0], target: operation.qubits[1])
        case .multi(let gate):
            state.apply(gate.matrix(parameter: operation.parameter ?? .pi / 2), to: operation.qubits)
        case .rotation(let axis):
            state.apply(axis.matrix(angle: operation.parameter ?? 0), to: operation.qubits)
        case .controlledRotation(let axis):
            state.apply(Self.controlledMatrix(axis.matrix(angle: operation.parameter ?? 0)), to: operation.qubits)
        }
    }

    private func apply(_ operation: CircuitOperation, to density: inout DensityMatrix) {
        switch operation.kind {
        case .single(let gate):
            density.apply(gate, to: operation.qubits[0])
        case .controlled(let gate):
            density.applyControlled(gate, control: operation.qubits[0], target: operation.qubits[1])
        case .multi(let gate):
            density.apply(gate.matrix(parameter: operation.parameter ?? .pi / 2), to: operation.qubits)
        case .rotation(let axis):
            density.apply(axis.matrix(angle: operation.parameter ?? 0), to: operation.qubits)
        case .controlledRotation(let axis):
            density.apply(Self.controlledMatrix(axis.matrix(angle: operation.parameter ?? 0)), to: operation.qubits)
        }
    }

    /// 4x4 controlled version of a 2x2 unitary on `[control, target]`.
    private static func controlledMatrix(_ base: [[Complex]]) -> [[Complex]] {
        var matrix = [[Complex]](repeating: [Complex](repeating: .zero, count: 4), count: 4)
        for controlBit in 0..<2 {
            for targetIn in 0..<2 {
                for targetOut in 0..<2 {
                    let input = controlBit + 2 * targetIn
                    let output = controlBit + 2 * targetOut
                    matrix[output][input] = controlBit == 1
                        ? base[targetOut][targetIn]
                        : (targetIn == targetOut ? .one : .zero)
                }
            }
        }
        return matrix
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
