import Foundation
import Testing
import QubitCore

@Suite("Entanglement measures")
struct EntanglementTests {
    private let tolerance = 1e-12

    @Test("Bell pair has maximal entropy")
    func bellPair() {
        var state = QuantumState(qubitCount: 2)
        state.apply(.h, to: 0)
        state.applyControlled(.x, control: 0, target: 1)

        let coefficients = state.schmidtCoefficients(bipartition: [0])
        #expect(abs(coefficients[0] - 1 / 2.0.squareRoot()) < tolerance)
        #expect(abs(coefficients[1] - 1 / 2.0.squareRoot()) < tolerance)
        #expect(abs(state.entanglementEntropy(bipartition: [0]) - 1) < tolerance)
    }

    @Test("Product state has no entanglement")
    func productState() {
        var state = QuantumState(qubitCount: 3)
        state.apply(.h, to: 1)
        state.apply(.s, to: 2)

        for qubit in 0..<3 {
            #expect(abs(state.entanglementEntropy(bipartition: [qubit])) < tolerance)
        }
    }

    @Test("GHZ has one bit across every bipartition")
    func ghz() {
        var state = QuantumState(qubitCount: 3)
        state.apply(.h, to: 0)
        state.applyControlled(.x, control: 0, target: 1)
        state.applyControlled(.x, control: 1, target: 2)

        #expect(abs(state.entanglementEntropy(bipartition: [0]) - 1) < tolerance)
        #expect(abs(state.entanglementEntropy(bipartition: [0, 1]) - 1) < tolerance)
    }

    @Test("W state entropy matches the reduced state")
    func wState() {
        // |W> = (|001> + |010> + |100>) / sqrt(3)
        var state = QuantumState(qubitCount: 3)
        state.applyRotation(.y, angle: 2 * acos((2.0 / 3.0).squareRoot()), to: 0)
        state.apply(.x, to: 0)
        state.apply(Self.controlledRotationY(.pi / 2), to: [0, 1])
        state.apply(.x, to: 1)
        state.apply(MultiQubitGate.toffoli.matrix(), to: [0, 1, 2])
        state.apply(.x, to: 0)
        state.apply(.x, to: 1)

        // rho_q = diag(2/3, 1/3): S = h(2/3) ~ 0.9183.
        let expected = -(2.0 / 3) * log2(2.0 / 3) - (1.0 / 3) * log2(1.0 / 3)
        #expect(abs(state.entanglementEntropy(bipartition: [0]) - expected) < 1e-9)
    }

    @Test("Density matrix entropy is maximal for the maximally mixed state")
    func densityEntropy() {
        var pure = DensityMatrix(qubitCount: 1)
        #expect(abs(pure.entanglementEntropy(of: 0)) < tolerance)

        pure.applyDepolarizing(0.75, to: 0)
        #expect(abs(pure.entanglementEntropy(of: 0) - 1) < tolerance)
    }

    private static func controlledRotationY(_ angle: Double) -> [[Complex]] {
        let base = RotationAxis.y.matrix(angle: angle)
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
}
