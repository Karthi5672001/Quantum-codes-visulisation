import Testing
import QubitCore

private let tolerance = 1e-12
private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < tolerance }

@Suite("Q-sphere projection")
struct QSphereTests {
    @Test("The ground state is a single node at the north pole")
    func groundState() {
        let state = QuantumState(qubitCount: 2)
        let entries = state.qSphereEntries()
        #expect(entries.count == 1)
        #expect(entries[0].basisIndex == 0)
        #expect(entries[0].hammingWeight == 0)
        #expect(close(entries[0].magnitude, 1))
        #expect(close(entries[0].probability, 1))
        #expect(close(entries[0].phase, 0))
    }

    @Test("A Bell state has two equal nodes on opposite latitude rings")
    func bellState() {
        var state = QuantumState(qubitCount: 2)
        state.apply(.h, to: 0)
        state.applyControlled(.x, control: 0, target: 1)

        let entries = state.qSphereEntries()
        #expect(entries.count == 2)
        #expect(entries.map(\.basisIndex) == [0, 3])
        #expect(entries.map(\.hammingWeight) == [0, 2])
        for entry in entries {
            #expect(close(entry.magnitude, 1 / 2.0.squareRoot()))
            #expect(close(entry.probability, 0.5))
        }
    }

    @Test("Relative phase is reported after a Z gate")
    func phase() {
        var state = QuantumState(qubitCount: 1)
        state.apply(.h, to: 0)
        state.apply(.z, to: 0)

        let entries = state.qSphereEntries()
        #expect(entries.count == 2)
        #expect(close(entries[1].magnitude, 1 / 2.0.squareRoot()))
        #expect(close(abs(entries[1].phase), .pi))
    }

    @Test("Bit strings are MSB first")
    func bitStrings() {
        let state = QuantumState(qubitCount: 3)
        #expect(state.bitString(ofBasisState: 0) == "000")
        #expect(state.bitString(ofBasisState: 1) == "001")
        #expect(state.bitString(ofBasisState: 5) == "101")
        #expect(state.bitString(ofBasisState: 7) == "111")
    }

    @Test("Negligible amplitudes are filtered out")
    func filtering() {
        var state = QuantumState(qubitCount: 2)
        state.apply(.h, to: 0)
        #expect(state.qSphereEntries().count == 2)
        #expect(state.qSphereEntries(minimumProbability: 0.6).isEmpty)
    }
}
