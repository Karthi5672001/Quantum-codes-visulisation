import Testing
import QubitCore

@Suite("Density matrix")
struct DensityMatrixTests {
    @Test("A pure state matches its statevector Bloch vectors")
    func pureState() {
        var state = QuantumState(qubitCount: 2)
        state.apply(.h, to: 0)
        state.applyControlled(.x, control: 0, target: 1)

        let density = DensityMatrix(state: state)
        #expect(abs(density.trace - 1) < 1e-12)
        for qubit in 0..<2 {
            let fromState = state.blochVector(of: qubit)
            let fromDensity = density.blochVector(of: qubit)
            #expect(abs(fromState.x - fromDensity.x) < 1e-12)
            #expect(abs(fromState.y - fromDensity.y) < 1e-12)
            #expect(abs(fromState.z - fromDensity.z) < 1e-12)
        }
    }

    @Test("Unitary gates match the statevector evolution")
    func gateEquivalence() {
        var state = QuantumState(qubitCount: 2)
        var density = DensityMatrix(qubitCount: 2)

        let gates: [(Gate, Int)] = [(.h, 0), (.s, 1), (.x, 0), (.t, 1), (.y, 0), (.z, 1)]
        for (gate, qubit) in gates {
            state.apply(gate, to: qubit)
            density.apply(gate, to: qubit)
        }
        state.applyControlled(.x, control: 0, target: 1)
        density.applyControlled(.x, control: 0, target: 1)

        for qubit in 0..<2 {
            let a = state.blochVector(of: qubit)
            let b = density.blochVector(of: qubit)
            #expect(abs(a.x - b.x) < 1e-9)
            #expect(abs(a.y - b.y) < 1e-9)
            #expect(abs(a.z - b.z) < 1e-9)
        }
    }

    @Test("Amplitude damping relaxes smoothly")
    func amplitudeDamping() {
        var density = DensityMatrix(qubitCount: 1)
        density.apply(.x, to: 0)  // |1>
        density.applyAmplitudeDamping(1, to: 0)
        #expect(abs(density.trace - 1) < 1e-12)
        #expect(abs(density.blochVector(of: 0).z - 1) < 1e-12)

        var half = DensityMatrix(qubitCount: 1)
        half.apply(.x, to: 0)
        half.applyAmplitudeDamping(0.5, to: 0)
        #expect(abs(half.blochVector(of: 0).z) < 1e-12)

        // |+> under gamma = 0.5 has Bloch vector (1/sqrt(2), 0, 0.5).
        var plus = DensityMatrix(qubitCount: 1)
        plus.apply(.h, to: 0)
        plus.applyAmplitudeDamping(0.5, to: 0)
        let vector = plus.blochVector(of: 0)
        #expect(abs(vector.x - 1 / 2.0.squareRoot()) < 1e-12)
        #expect(abs(vector.z - 0.5) < 1e-12)
    }

    @Test("Phase damping kills coherence")
    func phaseDamping() {
        var density = DensityMatrix(qubitCount: 1)
        density.apply(.h, to: 0)
        density.applyPhaseDamping(1, to: 0)
        let vector = density.blochVector(of: 0)
        #expect(abs(vector.x) < 1e-12)
        #expect(abs(vector.y) < 1e-12)
        #expect(abs(vector.z) < 1e-12)
    }

    @Test("The 3/4 depolarizing point gives the maximally mixed state")
    func depolarizing() {
        var density = DensityMatrix(qubitCount: 1)
        density.applyDepolarizing(0.75, to: 0)
        let vector = density.blochVector(of: 0)
        #expect(abs(vector.x) < 1e-12)
        #expect(abs(vector.y) < 1e-12)
        #expect(abs(vector.z) < 1e-12)
        #expect(abs(density.trace - 1) < 1e-12)
    }

    @Test("The trace is preserved through gates and channels")
    func tracePreservation() {
        var density = DensityMatrix(qubitCount: 2)
        var rng = SeededGenerator(seed: 3)
        density.apply(.h, to: 0)
        density.applyControlled(.x, control: 0, target: 1)
        density.applyAmplitudeDamping(0.3, to: 1)
        density.applyPhaseDamping(0.4, to: 0)
        density.applyDepolarizing(0.2, to: 1)
        _ = rng
        #expect(abs(density.trace - 1) < 1e-12)
    }

    @Test("Measurement counts follow the diagonal")
    func measurement() {
        var density = DensityMatrix(qubitCount: 1)
        density.apply(.h, to: 0)
        var rng = SeededGenerator(seed: 4)
        let counts = density.measurementCounts(shots: 200, using: &rng)
        #expect(counts[0] + counts[1] == 200)
        #expect(counts[0] > 50)
        #expect(counts[1] > 50)
    }
}
