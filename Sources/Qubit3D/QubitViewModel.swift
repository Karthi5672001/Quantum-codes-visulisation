import Combine
import QubitCore

struct BasisLine: Identifiable {
    let id: Int
    let label: String
    let magnitude: Double
    let probability: Double
    let phase: Double
}

final class QubitViewModel: ObservableObject {
    @Published private(set) var state = QuantumState(qubitCount: 2)

    @Published var qubitCount = 2 {
        didSet {
            guard qubitCount != oldValue else { return }
            selectedQubit = min(selectedQubit, qubitCount - 1)
            state = QuantumState(qubitCount: qubitCount)
            measurementCounts = []
        }
    }

    @Published var selectedQubit = 0

    @Published var depolarizingRate = 0.0
    @Published var t1Gamma = 0.0
    @Published var t2Gamma = 0.0
    @Published private(set) var measurementCounts: [Int] = []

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

    func apply(_ gate: Gate) {
        state.apply(gate, to: selectedQubit)
        applyNoise(to: selectedQubit)
        measurementCounts = []
    }

    func applyCNOT() {
        guard qubitCount > 1 else { return }
        state.applyControlled(.x, control: selectedQubit, target: partnerQubit)
        applyNoise(to: selectedQubit)
        applyNoise(to: partnerQubit)
        measurementCounts = []
    }

    func applyCZ() {
        guard qubitCount > 1 else { return }
        state.applyControlled(.z, control: selectedQubit, target: partnerQubit)
        applyNoise(to: selectedQubit)
        applyNoise(to: partnerQubit)
        measurementCounts = []
    }

    func measure(shots: Int = 1000) {
        var counts = [Int](repeating: 0, count: state.dimension)
        for _ in 0..<shots {
            counts[state.sampleBasisState(using: &rng)] += 1
        }
        measurementCounts = counts
    }

    private func applyNoise(to qubit: Int) {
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

    func prepareBellState() {
        if qubitCount < 2 {
            qubitCount = 2
        }
        state = QuantumState(qubitCount: qubitCount)
        state.apply(.h, to: 0)
        state.applyControlled(.x, control: 0, target: 1)
        selectedQubit = 0
    }

    func reset() {
        state = QuantumState(qubitCount: qubitCount)
        measurementCounts = []
    }
}
