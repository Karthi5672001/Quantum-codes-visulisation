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
    func logicalIsInvisibleLocally() {
        let lattice = ToricLattice(size: 2)
        var state = StabilizerState(qubitCount: lattice.qubitCount, generators: toricGenerators(lattice))

        for edge in lattice.logicalXEdges(0) {
            state.applyX(edge)
        }

        #expect(state.blochVectors().allSatisfy { $0 == SIMD3(0, 0, 0) })
        #expect(state.expectation(PauliTerm(zEdges: lattice.logicalZEdges(0))) == -1)
        #expect(state.expectation(PauliTerm(zEdges: lattice.logicalZEdges(1))) == 1)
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
