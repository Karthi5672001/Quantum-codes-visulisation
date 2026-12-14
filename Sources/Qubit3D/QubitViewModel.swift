import Combine
import Foundation
import QubitCore

struct BasisLine: Identifiable {
    let id: Int
    let label: String
    let magnitude: Double
    let probability: Double
    let phase: Double
}

struct CircuitOperation: Identifiable, Equatable {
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

    @Published private(set) var measurementCounts: [Int] = []

    @Published private(set) var operations: [CircuitOperation] = []
    @Published private(set) var cursor = 0
    @Published private(set) var isPlaying = false

    private var rng = SeededGenerator(seed: 0xACE5)

    var blochVectors: [SIMD3<Double>] {
        (0..<qubitCount).map { state.blochVector(of: $0) }
    }

    var qSphereEntries: [QSphereEntry] { state.qSphereEntries() }

    var basisLines: [BasisLine] {
        state.qSphereEntries().map { entry in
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
        if qubitCount < 2 {
            qubitCount = 2
        }
        operations = [
            CircuitOperation(id: UUID(), gate: .h, target: 0, control: nil),
            CircuitOperation(id: UUID(), gate: .x, target: 1, control: 0),
        ]
        cursor = operations.count
        selectedQubit = 0
        recompute()
    }

    func reset() {
        resetCircuit()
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
        var rebuilt = QuantumState(qubitCount: qubitCount)
        rng = SeededGenerator(seed: 0xACE5)

        for operation in operations.prefix(cursor) {
            if let control = operation.control {
                rebuilt.applyControlled(operation.gate, control: control, target: operation.target)
                applyNoise(to: &rebuilt, qubit: control)
            } else {
                rebuilt.apply(operation.gate, to: operation.target)
            }
            applyNoise(to: &rebuilt, qubit: operation.target)
        }

        state = rebuilt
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

    private func resetCircuit() {
        operations = []
        cursor = 0
        isPlaying = false
        recompute()
    }
}
