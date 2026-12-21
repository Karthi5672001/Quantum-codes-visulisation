import Testing
import QubitCore

@Suite("Multi-qubit gates")
struct MultiQubitGateTests {
    private func basisState(_ index: Int, qubitCount: Int = 3) -> QuantumState {
        var state = QuantumState(qubitCount: qubitCount)
        for qubit in 0..<qubitCount where (index >> qubit) & 1 == 1 {
            state.apply(.x, to: qubit)
        }
        return state
    }

    private func isIdentity(_ matrix: [[Complex]]) -> Bool {
        let size = matrix.count
        for row in 0..<size {
            for column in 0..<size {
                let expected: Complex = row == column ? .one : .zero
                if (matrix[row][column] - expected).magnitude > 1e-12 { return false }
            }
        }
        return true
    }

    private func product(_ a: [[Complex]], _ b: [[Complex]]) -> [[Complex]] {
        let size = a.count
        return (0..<size).map { row in
            (0..<size).map { column in
                (0..<size).reduce(Complex.zero) { $0 + a[row][$1] * b[$1][column] }
            }
        }
    }

    @Test("Every gate matrix is unitary", arguments: MultiQubitGate.allCases)
    func unitarity(gate: MultiQubitGate) {
        for parameter in [0.0, Double.pi / 4, Double.pi / 2] {
            let matrix = gate.matrix(parameter: parameter)
            let adjoint = (0..<8).map { row in
                (0..<8).map { column in matrix[column][row].conjugate }
            }
            #expect(isIdentity(product(matrix, adjoint)))
        }
    }

    @Test("Toffoli flips the target only when both controls are set")
    func toffoli() {
        for input in 0..<8 {
            var state = basisState(input)
            state.apply(MultiQubitGate.toffoli.matrix(), to: [0, 1, 2])
            let expected = (input & 3) == 3 ? input ^ 4 : input
            #expect(abs(state.amplitudes[expected].re - 1) < 1e-12)
        }
    }

    @Test("Fredkin swaps the targets only when the control is set")
    func fredkin() {
        for input in 0..<8 {
            var state = basisState(input)
            state.apply(MultiQubitGate.fredkin.matrix(), to: [0, 1, 2])

            var expected = input
            if input & 1 == 1 {
                let a = (input >> 1) & 1
                let b = (input >> 2) & 1
                expected = (input & 1) | (b << 1) | (a << 2)
            }
            #expect(abs(state.amplitudes[expected].re - 1) < 1e-12)
        }
    }

    @Test("CCZ phases only the all-ones state")
    func ccz() {
        for input in 0..<8 {
            var state = basisState(input)
            state.apply(MultiQubitGate.ccz.matrix(), to: [0, 1, 2])
            let expected = input == 7 ? -1.0 : 1.0
            #expect(abs(state.amplitudes[input].re - expected) < 1e-12)
        }
    }

    @Test("Margolus matches Toffoli's truth table with a relative phase")
    func margolus() {
        let toffoli = MultiQubitGate.toffoli.matrix()
        let margolus = MultiQubitGate.margolus.matrix()
        for input in 0..<8 {
            var a = basisState(input)
            a.apply(toffoli, to: [0, 1, 2])
            var b = basisState(input)
            b.apply(margolus, to: [0, 1, 2])

            let supportA = a.amplitudes.indices.filter { a.amplitudes[$0].magnitude > 1e-9 }
            let supportB = b.amplitudes.indices.filter { b.amplitudes[$0].magnitude > 1e-9 }
            #expect(supportA == supportB)
        }
        // The doubly-controlled block differs by a phase.
        #expect(abs(margolus[7][3].im - 1) < 1e-12)
    }

    @Test("MAJ computes the majority into the third bit")
    func majority() {
        var outputs = Set<Int>()
        for input in 0..<8 {
            var state = basisState(input)
            state.apply(MultiQubitGate.majority.matrix(), to: [0, 1, 2])

            let a = input & 1
            let b = (input >> 1) & 1
            let c = (input >> 2) & 1
            let majority = (a & b) | (a & c) | (b & c)
            let expected = (a ^ c) | ((b ^ c) << 1) | (majority << 2)
            outputs.insert(expected)
            #expect(abs(state.amplitudes[expected].re - 1) < 1e-12)
        }
        #expect(outputs.count == 8)  // reversible
    }

    @Test("Deutsch(pi/2) equals Toffoli")
    func deutschToffoli() {
        let deutsch = MultiQubitGate.deutsch.matrix(parameter: .pi / 2)
        let toffoli = MultiQubitGate.toffoli.matrix()
        for row in 0..<8 {
            for column in 0..<8 {
                #expect((deutsch[row][column] - toffoli[row][column]).magnitude < 1e-12)
            }
        }
    }

    @Test("CCRz(0) is the identity and CCRz(pi) phases the controlled block")
    func ccrz() {
        #expect(isIdentity(MultiQubitGate.ccrz.matrix(parameter: 0)))
        let matrix = MultiQubitGate.ccrz.matrix(parameter: .pi)
        #expect(abs(matrix[3][3].im + 1) < 1e-12)  // -i
        #expect(abs(matrix[7][7].im - 1) < 1e-12)  // +i
    }

    @Test("Rotation gates match their matrices")
    func rotations() {
        var state = QuantumState(qubitCount: 1)
        state.applyRotation(.y, angle: .pi / 2, to: 0)
        // Ry(pi/2)|0> = (|0> + |1>)/sqrt(2)
        #expect(abs(state.amplitudes[0].re - 1 / 2.0.squareRoot()) < 1e-12)
        #expect(abs(state.amplitudes[1].re - 1 / 2.0.squareRoot()) < 1e-12)

        var zState = QuantumState(qubitCount: 1)
        zState.apply(.h, to: 0)
        zState.applyRotation(.z, angle: .pi, to: 0)
        // Rz(pi)|+> = |->, i.e. Bloch x -> -x (up to phase)
        #expect(abs(zState.blochVector(of: 0).x + 1) < 1e-12)
    }
}
