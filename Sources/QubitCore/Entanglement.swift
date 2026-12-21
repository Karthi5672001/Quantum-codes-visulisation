import Foundation

extension QuantumState {
    /// Schmidt coefficients across a bipartition, sorted descending.
    ///
    /// Supported when the smaller side of the split has at most one qubit
    /// (always true for a 3-qubit register), where the Gram matrix is 2x2.
    public func schmidtCoefficients(bipartition: [Int]) -> [Double] {
        let sideA = bipartition
        let sideB = (0..<qubitCount).filter { !sideA.contains($0) }
        precondition(!sideA.isEmpty && !sideB.isEmpty, "Bipartition must split the register")
        precondition(min(sideA.count, sideB.count) == 1, "Smaller side must be a single qubit")

        let dimA = 1 << sideA.count
        let dimB = 1 << sideB.count

        var matrix = [[Complex]](
            repeating: [Complex](repeating: .zero, count: dimB),
            count: dimA
        )
        for index in 0..<dimension {
            let row = extractBits(index, positions: sideA)
            let column = extractBits(index, positions: sideB)
            matrix[row][column] = amplitudes[index]
        }

        // Gram matrix of the smaller side.
        let gram: [[Complex]]
        if dimA <= dimB {
            gram = multiply(matrix, adjoint(matrix))
        } else {
            gram = multiply(adjoint(matrix), matrix)
        }

        let eigenvalues: [Double]
        switch gram.count {
        case 1:
            eigenvalues = [gram[0][0].re]
        case 2:
            let a = gram[0][0].re
            let d = gram[1][1].re
            let b = gram[0][1]
            let trace = a + d
            let determinant = a * d - b.magnitudeSquared
            let discriminant = max(trace * trace - 4 * determinant, 0)
            let root = discriminant.squareRoot()
            eigenvalues = [(trace + root) / 2, (trace - root) / 2]
        default:
            preconditionFailure("Only single-qubit bipartitions are supported")
        }

        return eigenvalues
            .map { max($0, 0).squareRoot() }
            .sorted(by: >)
    }

    /// Entanglement entropy in bits across a bipartition.
    public func entanglementEntropy(bipartition: [Int]) -> Double {
        let coefficients = schmidtCoefficients(bipartition: bipartition)
        return coefficients.reduce(0.0) { total, coefficient in
            let probability = coefficient * coefficient
            guard probability > 0 else { return total }
            return total - probability * log2(probability)
        }
    }

    private func extractBits(_ index: Int, positions: [Int]) -> Int {
        var result = 0
        for (offset, position) in positions.enumerated() where (index >> position) & 1 == 1 {
            result |= 1 << offset
        }
        return result
    }

    private func adjoint(_ matrix: [[Complex]]) -> [[Complex]] {
        guard !matrix.isEmpty else { return [] }
        return (0..<matrix[0].count).map { column in
            (0..<matrix.count).map { row in matrix[row][column].conjugate }
        }
    }

    private func multiply(_ lhs: [[Complex]], _ rhs: [[Complex]]) -> [[Complex]] {
        guard !lhs.isEmpty, !rhs.isEmpty else { return [] }
        return (0..<lhs.count).map { row in
            (0..<rhs[0].count).map { column in
                (0..<rhs.count).reduce(Complex.zero) { $0 + lhs[row][$1] * rhs[$1][column] }
            }
        }
    }
}

extension DensityMatrix {
    /// Entanglement entropy in bits of one qubit with the rest.
    public func entanglementEntropy(of qubit: Int) -> Double {
        let vector = blochVector(of: qubit)
        let length = (vector.x * vector.x + vector.y * vector.y + vector.z * vector.z).squareRoot()
        let probability = (1 + min(max(length, 0), 1)) / 2
        guard probability > 0 && probability < 1 else { return 0 }
        return -probability * log2(probability) - (1 - probability) * log2(1 - probability)
    }
}
