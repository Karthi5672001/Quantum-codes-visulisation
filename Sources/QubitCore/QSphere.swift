import Foundation

/// One basis-state node of a Q-sphere visualization.
///
/// A Q-sphere places each computational basis state on a sphere: latitude is
/// set by Hamming weight, longitude spreads states of equal weight, distance
/// from the center is the amplitude magnitude, and color encodes phase.
public struct QSphereEntry: Equatable, Sendable {
    public let basisIndex: Int
    public let magnitude: Double
    public let probability: Double
    /// Relative phase in radians, in `(-pi, pi]`.
    public let phase: Double
    public let hammingWeight: Int
}

extension QuantumState {
    /// Basis states with non-negligible amplitude, for Q-sphere rendering.
    public func qSphereEntries(minimumProbability: Double = 1e-9) -> [QSphereEntry] {
        amplitudes.enumerated().compactMap { index, amplitude in
            let probability = amplitude.magnitudeSquared
            guard probability >= minimumProbability else { return nil }
            return QSphereEntry(
                basisIndex: index,
                magnitude: amplitude.magnitude,
                probability: probability,
                phase: atan2(amplitude.im, amplitude.re),
                hammingWeight: index.nonzeroBitCount
            )
        }
    }

    /// MSB-first bit string for a basis state, e.g. `"101"` for index 5 of 3 qubits.
    public func bitString(ofBasisState index: Int) -> String {
        precondition((0..<dimension).contains(index), "Basis-state index out of range")
        var bits = ""
        bits.reserveCapacity(qubitCount)
        for qubit in stride(from: qubitCount - 1, through: 0, by: -1) {
            bits.append((index >> qubit) & 1 == 1 ? "1" : "0")
        }
        return bits
    }
}
