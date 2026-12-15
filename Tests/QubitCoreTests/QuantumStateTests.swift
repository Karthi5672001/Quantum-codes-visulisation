import Foundation
import Testing
import QubitCore

private let tolerance = 1e-12

private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < tolerance }
private func close(_ a: Complex, _ b: Complex) -> Bool { close(a.re, b.re) && close(a.im, b.im) }
private func close(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Bool {
    close(a.x, b.x) && close(a.y, b.y) && close(a.z, b.z)
}

@Suite("Quantum state evolution")
struct QuantumStateTests {
    @Test("All qubits start in |0>")
    func initialState() {
        let state = QuantumState(qubitCount: 3)
        #expect(state.amplitudes[0] == .one)
        #expect(state.totalProbability == 1)
        #expect(state.probability(ofBasisState: 5) == 0)
    }

    @Test("Hadamard creates an equal superposition")
    func hadamardSuperposition() {
        var state = QuantumState(qubitCount: 1)
        state.apply(.h, to: 0)
        let expected = 1 / 2.0.squareRoot()
        #expect(close(state.amplitudes[0].re, expected))
        #expect(close(state.amplitudes[1].re, expected))
    }

    @Test("Hadamard is its own inverse")
    func hadamardSquared() {
        var state = QuantumState(qubitCount: 2)
        state.apply(.h, to: 0)
        state.apply(.h, to: 0)
        #expect(close(state.amplitudes[0], .one))
        #expect(close(state.amplitudes[1], .zero))
    }

    @Test("Pauli X flips the qubit")
    func pauliX() {
        var state = QuantumState(qubitCount: 1)
        state.apply(.x, to: 0)
        #expect(state.amplitudes[0] == .zero)
        #expect(state.amplitudes[1] == .one)
    }

    @Test("Pauli Y on |0> gives i|1>")
    func pauliY() {
        var state = QuantumState(qubitCount: 1)
        state.apply(.y, to: 0)
        #expect(close(state.amplitudes[1], Complex(0, 1)))
    }

    @Test("Pauli Z adds a relative phase to |+>")
    func pauliZ() {
        var state = QuantumState(qubitCount: 1)
        state.apply(.h, to: 0)
        state.apply(.z, to: 0)
        let expected = -1 / 2.0.squareRoot()
        #expect(close(state.amplitudes[1].re, expected))
    }

    @Test("Bloch vector points to |0> for the ground state")
    func blochGroundState() {
        let state = QuantumState(qubitCount: 1)
        #expect(close(state.blochVector(of: 0), SIMD3(0, 0, 1)))
    }

    @Test("Bloch vector points along +X for |+>")
    func blochPlusState() {
        var state = QuantumState(qubitCount: 1)
        state.apply(.h, to: 0)
        #expect(close(state.blochVector(of: 0), SIMD3(1, 0, 0)))
    }

    @Test("S rotates |+> to |+i>")
    func blochYAxis() {
        var state = QuantumState(qubitCount: 1)
        state.apply(.h, to: 0)
        state.apply(.s, to: 0)
        #expect(close(state.blochVector(of: 0), SIMD3(0, 1, 0)))
    }

    @Test("Entangled qubits have maximally mixed local states")
    func bellState() {
        var state = QuantumState(qubitCount: 2)
        state.apply(.h, to: 0)
        state.applyControlled(.x, control: 0, target: 1)

        let inv = 1 / 2.0.squareRoot()
        #expect(close(state.amplitudes[0].re, inv))
        #expect(close(state.amplitudes[3].re, inv))
        #expect(state.amplitudes[1].magnitudeSquared < tolerance)
        #expect(state.amplitudes[2].magnitudeSquared < tolerance)

        for qubit in 0..<2 {
            #expect(close(state.blochVector(of: qubit), SIMD3(0, 0, 0)))
        }
    }

    @Test("Probability is conserved under a gate sequence")
    func probabilityConservation() {
        var state = QuantumState(qubitCount: 3)
        for gate in [Gate.h, .x, .s, .t, .y, .z] {
            state.apply(gate, to: 1)
        }
        #expect(close(state.totalProbability, 1))
    }

    @Test("Measurement of |0> is deterministic")
    func deterministicSampling() {
        let state = QuantumState(qubitCount: 2)
        var rng = SeededGenerator(seed: 1)
        for _ in 0..<10 {
            #expect(state.sampleBasisState(using: &rng) == 0)
        }
    }

    @Test("Measurement sampling follows the Born rule")
    func sampling() {
        var state = QuantumState(qubitCount: 1)
        state.apply(.h, to: 0)
        var rng = SeededGenerator(seed: 9)
        var counts = [0, 0]
        for _ in 0..<200 {
            counts[state.sampleBasisState(using: &rng)] += 1
        }
        #expect(counts[0] + counts[1] == 200)
        #expect(counts[0] > 50)
        #expect(counts[1] > 50)
    }

    @Test("Gates round-trip through Codable")
    func gateCodable() throws {
        let data = try JSONEncoder().encode(Gate.allCases)
        let decoded = try JSONDecoder().decode([Gate].self, from: data)
        #expect(decoded == Gate.allCases)
    }
}
