import Testing
import QubitCore

@Suite("Stabilizer state")
struct StabilizerStateTests {
    @Test("The initial state has every Bloch vector pointing up")
    func initialState() {
        let state = StabilizerState(qubitCount: 3)
        #expect(state.blochVectors() == [SIMD3(0, 0, 1), SIMD3(0, 0, 1), SIMD3(0, 0, 1)])
    }

    @Test("Hadamard maps |0> to |+>")
    func hadamard() {
        var state = StabilizerState(qubitCount: 2)
        state.applyH(0)
        #expect(state.blochVectors() == [SIMD3(1, 0, 0), SIMD3(0, 0, 1)])
    }

    @Test("S rotates |+> to |+i>")
    func sGate() {
        var state = StabilizerState(qubitCount: 1)
        state.applyH(0)
        state.applyS(0)
        #expect(state.blochVectors() == [SIMD3(0, 1, 0)])
    }

    @Test("X flips |0> to |1>")
    func xGate() {
        var state = StabilizerState(qubitCount: 1)
        state.applyX(0)
        #expect(state.blochVectors() == [SIMD3(0, 0, -1)])
    }

    @Test("A Bell pair is maximally mixed locally")
    func bellPair() {
        var state = StabilizerState(qubitCount: 2)
        state.applyH(0)
        state.applyCNOT(control: 0, target: 1)
        #expect(state.blochVectors() == [SIMD3(0, 0, 0), SIMD3(0, 0, 0)])
    }

    @Test("The toric code ground state is maximally mixed on every qubit")
    func toricCodeGroundState() {
        let lattice = ToricLattice(size: 2)
        let state = StabilizerState(qubitCount: lattice.qubitCount, generators: toricGenerators(lattice))

        #expect(state.blochVectors().allSatisfy { $0 == SIMD3(0, 0, 0) })
        #expect(state.expectation(PauliTerm(zEdges: lattice.logicalZEdges(0))) == 1)
        #expect(state.expectation(PauliTerm(zEdges: lattice.logicalZEdges(1))) == 1)
        #expect(state.expectation(PauliTerm(xEdges: lattice.logicalXEdges(0))) == 0)
    }

    @Test("A logical X flips the logical Z value but no local vector")
    func logicalIsInvisibleLocally() {        let lattice = ToricLattice(size: 2)
        var state = StabilizerState(qubitCount: lattice.qubitCount, generators: toricGenerators(lattice))

        for edge in lattice.logicalXEdges(0) {
            state.applyX(edge)
        }

        #expect(state.blochVectors().allSatisfy { $0 == SIMD3(0, 0, 0) })
        #expect(state.expectation(PauliTerm(zEdges: lattice.logicalZEdges(0))) == -1)
        #expect(state.expectation(PauliTerm(zEdges: lattice.logicalZEdges(1))) == 1)
    }

    @Test("Stabilizer simulation matches a dense statevector")
    func matchesDenseStatevector() {
        let qubitCount = 3
        var dense = QuantumState(qubitCount: qubitCount)
        var stabilizer = StabilizerState(qubitCount: qubitCount)
        var rng = SeededGenerator(seed: 11)

        for _ in 0..<40 {
            let qubit = Int.random(in: 0..<qubitCount, using: &rng)
            switch Int.random(in: 0..<5, using: &rng) {
            case 0:
                dense.apply(.h, to: qubit)
                stabilizer.applyH(qubit)
            case 1:
                dense.apply(.s, to: qubit)
                stabilizer.applyS(qubit)
            case 2:
                dense.apply(.x, to: qubit)
                stabilizer.applyX(qubit)
            case 3:
                dense.apply(.z, to: qubit)
                stabilizer.applyZ(qubit)
            default:
                let target = (qubit + 1) % qubitCount
                dense.applyControlled(.x, control: qubit, target: target)
                stabilizer.applyCNOT(control: qubit, target: target)
            }
        }

        let denseVectors = (0..<qubitCount).map { dense.blochVector(of: $0) }
        for (denseVector, stabilizerVector) in zip(denseVectors, stabilizer.blochVectors()) {
            #expect(abs(denseVector.x - stabilizerVector.x) < 1e-9)
            #expect(abs(denseVector.y - stabilizerVector.y) < 1e-9)
            #expect(abs(denseVector.z - stabilizerVector.z) < 1e-9)
        }

        for _ in 0..<20 {
            var xEdges: [Int] = []
            var zEdges: [Int] = []
            for qubit in 0..<qubitCount {
                switch Int.random(in: 0..<3, using: &rng) {
                case 0: xEdges.append(qubit)
                case 1: zEdges.append(qubit)
                default: break
                }
            }
            let expected = denseExpectation(dense, xEdges: xEdges, zEdges: zEdges)
            let actual = stabilizer.expectation(PauliTerm(xEdges: xEdges, zEdges: zEdges))
            #expect(abs(Double(actual) - expected) < 1e-9)
        }
    }

    /// ⟨ψ|P|ψ⟩ computed directly from the dense amplitude vector, for Pauli
    /// terms with no Y factors (X and Z on distinct qubits).
    private func denseExpectation(_ state: QuantumState, xEdges: [Int], zEdges: [Int]) -> Double {
        var operated = state
        for qubit in xEdges { operated.apply(.x, to: qubit) }
        for qubit in zEdges { operated.apply(.z, to: qubit) }

        var value = Complex.zero
        for index in 0..<state.dimension {
            value = value + state.amplitudes[index].conjugate * operated.amplitudes[index]
        }
        return value.re
    }

    /// `2L^2` generators: all but one star, all but one plaquette, and the two
    /// Z logicals (which fix the |0>_L |0>_L state). On a torus, the full set
    /// of stars or plaquettes has one dependency, hence the dropped pair.
    private func toricGenerators(_ lattice: ToricLattice) -> [PauliTerm] {
        var generators: [PauliTerm] = []
        for vertex in 1..<lattice.vertexCount {
            generators.append(PauliTerm(xEdges: lattice.vertexEdges(vertex)))
        }
        for face in 1..<lattice.faceCount {
            generators.append(PauliTerm(zEdges: lattice.faceEdges(face)))
        }
        generators.append(PauliTerm(zEdges: lattice.logicalZEdges(0)))
        generators.append(PauliTerm(zEdges: lattice.logicalZEdges(1)))
        return generators
    }
}
