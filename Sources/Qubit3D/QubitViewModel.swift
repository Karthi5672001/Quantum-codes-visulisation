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
        }
    }

    @Published var selectedQubit = 0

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
    }

    func applyCNOT() {
        guard qubitCount > 1 else { return }
        state.applyControlled(.x, control: selectedQubit, target: partnerQubit)
    }

    func applyCZ() {
        guard qubitCount > 1 else { return }
        state.applyControlled(.z, control: selectedQubit, target: partnerQubit)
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
    }
}
