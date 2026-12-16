import Foundation

/// A mixed quantum state as a dense density matrix.
///
/// Unlike a statevector, this represents decoherence exactly: noise channels
/// average over all Kraus branches instead of sampling one trajectory. It is
/// intended for small systems (a few qubits).
public struct DensityMatrix: Sendable {
    public let qubitCount: Int
    public internal(set) var elements: [Complex]

    /// The pure state `|0...0>`.
    public init(qubitCount: Int) {
        precondition(qubitCount >= 1, "A density matrix needs at least one qubit")
        self.qubitCount = qubitCount
        let dimension = 1 << qubitCount
        elements = [Complex](repeating: .zero, count: dimension * dimension)
        elements[0] = .one
    }

    /// The pure state `|psi><psi|` for a statevector.
    public init(state: QuantumState) {
        qubitCount = state.qubitCount
        let dimension = state.dimension
        elements = [Complex](repeating: .zero, count: dimension * dimension)
        for row in 0..<dimension {
            for column in 0..<dimension {
                elements[row * dimension + column] =
                    state.amplitudes[row] * state.amplitudes[column].conjugate
            }
        }
    }

    public var dimension: Int { 1 << qubitCount }

    public func element(row: Int, column: Int) -> Complex {
        elements[row * dimension + column]
    }

    public var trace: Double {
        var total = 0.0
        for index in 0..<dimension {
            total += element(row: index, column: index).re
        }
        return total
    }

    /// Diagonal entries: the measurement probabilities.
    public func probabilities() -> [Double] {
        (0..<dimension).map { element(row: $0, column: $0).re }
    }

    // MARK: - Gates

    /// Applies a single-qubit gate: `rho -> U rho U^dagger`.
    public mutating func apply(_ gate: Gate, to qubit: Int) {
        precondition((0..<qubitCount).contains(qubit))
        apply(gate.matrix, to: [qubit])
    }

    /// Applies a controlled gate: `rho -> U rho U^dagger`.
    public mutating func applyControlled(_ gate: Gate, control: Int, target: Int) {
        precondition(control != target)
        let base = gate.matrix
        var matrix = [[Complex]](
            repeating: [Complex](repeating: .zero, count: 4),
            count: 4
        )
        // Basis order: bit 0 is the control (qubits[0]), bit 1 the target.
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
        apply(matrix, to: [control, target])
    }

    /// Applies an arbitrary `2^m x 2^m` unitary to `m` qubits.
    public mutating func apply(_ matrix: [[Complex]], to qubits: [Int]) {
        let m = qubits.count
        let size = 1 << m
        precondition(matrix.count == size && matrix.allSatisfy { $0.count == size })
        precondition(qubits.allSatisfy { (0..<qubitCount).contains($0) })

        let masks = qubits.map { 1 << $0 }
        let targetMask = masks.reduce(0) { $0 | $1 }
        let d = dimension
        var updated = elements

        for rowBase in 0..<d where rowBase & targetMask == 0 {
            let rows = indices(from: rowBase, masks: masks)
            for columnBase in 0..<d where columnBase & targetMask == 0 {
                let columns = indices(from: columnBase, masks: masks)
                for a in 0..<size {
                    for b in 0..<size {
                        var value = Complex.zero
                        for a2 in 0..<size {
                            for b2 in 0..<size {
                                value = value
                                    + matrix[a][a2]
                                    * elements[rows[a2] * d + columns[b2]]
                                    * matrix[b][b2].conjugate
                            }
                        }
                        updated[rows[a] * d + columns[b]] = value
                    }
                }
            }
        }
        elements = updated
    }

    private func indices(from base: Int, masks: [Int]) -> [Int] {
        let size = 1 << masks.count
        return (0..<size).map { combination in
            var index = base
            for (position, mask) in masks.enumerated() where (combination >> position) & 1 == 1 {
                index |= mask
            }
            return index
        }
    }

    // MARK: - Noise channels

    /// Depolarizing channel: with probability `probability`, one of X/Y/Z.
    public mutating func applyDepolarizing(_ probability: Double, to qubit: Int) {
        precondition((0...1).contains(probability))
        let weight = probability / 3
        let keep = (1 - probability).squareRoot()
        let scale = weight.squareRoot()

        let identity: [[Complex]] = [[.one, .zero], [.zero, .one]]
        let x: [[Complex]] = [[.zero, .one], [.one, .zero]]
        let y: [[Complex]] = [[.zero, Complex(0, -1)], [Complex(0, 1), .zero]]
        let z: [[Complex]] = [[.one, .zero], [.zero, Complex(-1, 0)]]

        applyKraus([
            identity.map { $0.map { $0 * Complex(keep) } },
            x.map { $0.map { $0 * Complex(scale) } },
            y.map { $0.map { $0 * Complex(scale) } },
            z.map { $0.map { $0 * Complex(scale) } },
        ], to: qubit)
    }

    /// Amplitude damping (T1 relaxation).
    public mutating func applyAmplitudeDamping(_ gamma: Double, to qubit: Int) {
        precondition((0...1).contains(gamma))
        let survival = (1 - gamma).squareRoot()
        let decay = gamma.squareRoot()
        applyKraus([
            [[.one, .zero], [.zero, Complex(survival)]],
            [[.zero, Complex(decay)], [.zero, .zero]],
        ], to: qubit)
    }

    /// Phase damping (T2 dephasing).
    public mutating func applyPhaseDamping(_ gamma: Double, to qubit: Int) {
        precondition((0...1).contains(gamma))
        let survival = (1 - gamma).squareRoot()
        let decay = gamma.squareRoot()
        applyKraus([
            [[.one, .zero], [.zero, Complex(survival)]],
            [[.zero, .zero], [.zero, Complex(decay)]],
        ], to: qubit)
    }

    /// Applies the channel `rho -> sum K rho K^dagger`.
    private mutating func applyKraus(_ operators: [[[Complex]]], to qubit: Int) {
        let mask = 1 << qubit
        let d = dimension
        var accumulated = [Complex](repeating: .zero, count: d * d)

        for op in operators {
            for rowBase in 0..<d where rowBase & mask == 0 {
                let rows = [rowBase, rowBase | mask]
                for columnBase in 0..<d where columnBase & mask == 0 {
                    let columns = [columnBase, columnBase | mask]
                    for a in 0..<2 {
                        for b in 0..<2 {
                            var value = Complex.zero
                            for a2 in 0..<2 {
                                for b2 in 0..<2 {
                                    value = value
                                        + op[a][a2]
                                        * elements[rows[a2] * d + columns[b2]]
                                        * op[b][b2].conjugate
                                }
                            }
                            accumulated[rows[a] * d + columns[b]] =
                                accumulated[rows[a] * d + columns[b]] + value
                        }
                    }
                }
            }
        }

        elements = accumulated
    }

    // MARK: - Observables

    /// Reduced Bloch vector `(⟨X⟩, ⟨Y⟩, ⟨Z⟩)` for one qubit.
    public func blochVector(of qubit: Int) -> SIMD3<Double> {
        precondition((0..<qubitCount).contains(qubit))
        let mask = 1 << qubit
        let d = dimension
        var rho00 = 0.0
        var rho11 = 0.0
        var rho01 = Complex.zero
        for index in 0..<d where index & mask == 0 {
            let partner = index | mask
            rho00 += element(row: index, column: index).re
            rho11 += element(row: partner, column: partner).re
            rho01 = rho01 + element(row: index, column: partner)
        }
        return SIMD3(2 * rho01.re, -2 * rho01.im, rho00 - rho11)
    }

    public func blochVectors() -> [SIMD3<Double>] {
        (0..<qubitCount).map { blochVector(of: $0) }
    }

    /// Samples measurement outcomes from the diagonal probabilities.
    public func measurementCounts(shots: Int, using rng: inout SeededGenerator) -> [Int] {
        let diagonal = probabilities()
        var counts = [Int](repeating: 0, count: diagonal.count)
        for _ in 0..<shots {
            let threshold = Double.random(in: 0..<1, using: &rng)
            var cumulative = 0.0
            var outcome = diagonal.count - 1
            for (index, probability) in diagonal.enumerated() {
                cumulative += probability
                if threshold < cumulative {
                    outcome = index
                    break
                }
            }
            counts[outcome] += 1
        }
        return counts
    }
}
