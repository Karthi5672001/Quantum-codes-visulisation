import Foundation

/// A pure state of a quantum register, stored as a dense amplitude vector.
///
/// Qubit `0` is the least-significant bit of the basis-state index, so
/// `|q1 q0⟩` maps to index `q1 * 2 + q0`.
public struct QuantumState: Sendable {
    public let qubitCount: Int
    public internal(set) var amplitudes: [Complex]

    /// The all-zero state `|0...0⟩`.
    public init(qubitCount: Int) {
        precondition(qubitCount >= 1, "A quantum state needs at least one qubit")
        self.qubitCount = qubitCount
        var amplitudes = Array(repeating: Complex.zero, count: 1 << qubitCount)
        amplitudes[0] = .one
        self.amplitudes = amplitudes
    }

    public init(amplitudes: [Complex]) {
        precondition(!amplitudes.isEmpty && (amplitudes.count & (amplitudes.count - 1)) == 0,
                     "Amplitude count must be a power of two")
        self.amplitudes = amplitudes
        self.qubitCount = amplitudes.count.trailingZeroBitCount
    }

    public var dimension: Int { amplitudes.count }

    /// Applies a single-qubit gate to `qubit`.
    public mutating func apply(_ gate: Gate, to qubit: Int) {
        precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
        let matrix = gate.matrix
        let qubitStride = 1 << qubit
        let blockSize = qubitStride << 1
        for blockStart in stride(from: 0, to: dimension, by: blockSize) {
            for offset in 0..<qubitStride {
                let low = blockStart + offset
                let high = low + qubitStride
                let a = amplitudes[low]
                let b = amplitudes[high]
                amplitudes[low] = matrix[0][0] * a + matrix[0][1] * b
                amplitudes[high] = matrix[1][0] * a + matrix[1][1] * b
            }
        }
    }

    /// Applies a single-qubit gate to `target` only when `control` is `|1⟩`.
    public mutating func applyControlled(_ gate: Gate, control: Int, target: Int) {
        precondition(control != target, "Control and target must differ")
        precondition((0..<qubitCount).contains(control), "Control index out of range")
        precondition((0..<qubitCount).contains(target), "Target index out of range")
        let matrix = gate.matrix
        let controlMask = 1 << control
        let targetMask = 1 << target
        for index in 0..<dimension {
            guard index & controlMask != 0, index & targetMask == 0 else { continue }
            let paired = index | targetMask
            let a = amplitudes[index]
            let b = amplitudes[paired]
            amplitudes[index] = matrix[0][0] * a + matrix[0][1] * b
            amplitudes[paired] = matrix[1][0] * a + matrix[1][1] * b
        }
    }

    /// Applies an arbitrary `2^m x 2^m` unitary to `m` qubits.
    ///
    /// Matrix index bit `p` corresponds to `qubits[p]`.
    public mutating func apply(_ matrix: [[Complex]], to qubits: [Int]) {
        let m = qubits.count
        let size = 1 << m
        precondition(m >= 1, "At least one qubit is required")
        precondition(matrix.count == size && matrix.allSatisfy { $0.count == size },
                     "Matrix size must match the qubit count")
        precondition(Set(qubits).count == m, "Qubits must be distinct")
        precondition(qubits.allSatisfy { (0..<qubitCount).contains($0) }, "Qubit index out of range")

        let masks = qubits.map { 1 << $0 }
        let targetMask = masks.reduce(0) { $0 | $1 }

        for base in 0..<dimension where base & targetMask == 0 {
            var indices = [Int](repeating: base, count: size)
            for (position, mask) in masks.enumerated() {
                for index in 0..<size where (index >> position) & 1 == 1 {
                    indices[index] |= mask
                }
            }

            let old = indices.map { amplitudes[$0] }
            for row in 0..<size {
                var value = Complex.zero
                for column in 0..<size {
                    value = value + matrix[row][column] * old[column]
                }
                amplitudes[indices[row]] = value
            }
        }
    }

    public func probability(ofBasisState index: Int) -> Double {
        precondition((0..<dimension).contains(index), "Basis-state index out of range")
        return amplitudes[index].magnitudeSquared
    }

    public var totalProbability: Double {
        amplitudes.reduce(0) { $0 + $1.magnitudeSquared }
    }

    /// Samples a computational-basis measurement outcome according to the
    /// Born rule. Does not modify the state.
    public func sampleBasisState(using rng: inout SeededGenerator) -> Int {
        let threshold = Double.random(in: 0..<1, using: &rng)
        var cumulative = 0.0
        for (index, amplitude) in amplitudes.enumerated() {
            cumulative += amplitude.magnitudeSquared
            if threshold < cumulative { return index }
        }
        return dimension - 1
    }

    /// The reduced Bloch vector `(⟨X⟩, ⟨Y⟩, ⟨Z⟩)` for one qubit.
    ///
    /// The length is 1 for a pure local state and 0 for a maximally mixed one.
    public func blochVector(of qubit: Int) -> SIMD3<Double> {
        precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
        let mask = 1 << qubit
        var rho00 = 0.0
        var rho11 = 0.0
        var rho01 = Complex.zero
        for index in 0..<dimension where index & mask == 0 {
            let partner = index | mask
            rho00 += amplitudes[index].magnitudeSquared
            rho11 += amplitudes[partner].magnitudeSquared
            rho01 = rho01 + amplitudes[index] * amplitudes[partner].conjugate
        }
        return SIMD3(2 * rho01.re, -2 * rho01.im, rho00 - rho11)
    }
}
