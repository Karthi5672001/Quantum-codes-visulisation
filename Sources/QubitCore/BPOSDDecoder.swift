import Foundation

/// Belief propagation with ordered-statistics post-processing (OSD-0).
///
/// Works for any CSS code, including non-graphlike ones such as color codes,
/// where syndrome matching does not apply (a qubit can touch more than two
/// checks). Min-sum BP runs on the Tanner graph; OSD-0 then solves the
/// syndrome exactly using the most reliable independent columns.
public struct BPOSDDecoder: Sendable {
    private let code: CSSCode
    private let prior: Double
    private let maxIterations: Int

    public init(code: CSSCode, prior: Double = 0.05, maxIterations: Int = 30) {
        self.code = code
        self.prior = prior
        self.maxIterations = maxIterations
    }

    public func correctX(xErrors: [Bool]) -> [Bool] {
        let syndrome = Self.syndromes(checks: code.zChecks, errors: xErrors)
        return decode(checkMatrix: code.zChecks, syndrome: syndrome)
    }

    public func correctZ(zErrors: [Bool]) -> [Bool] {
        let syndrome = Self.syndromes(checks: code.xChecks, errors: zErrors)
        return decode(checkMatrix: code.xChecks, syndrome: syndrome)
    }

    // MARK: - Decoding

    private func decode(checkMatrix: [[Int]], syndrome: [Bool]) -> [Bool] {
        let qubitCount = code.qubitCount
        guard !checkMatrix.isEmpty else {
            return [Bool](repeating: false, count: qubitCount)
        }

        var qubitChecks = [[Int]](repeating: [], count: qubitCount)
        for (checkIndex, check) in checkMatrix.enumerated() {
            for qubit in check {
                qubitChecks[qubit].append(checkIndex)
            }
        }

        func v2cPosition(qubit: Int, check: Int) -> Int {
            qubitChecks[qubit].firstIndex(of: check)!
        }
        func checkPosition(check: Int, qubit: Int) -> Int {
            checkMatrix[check].firstIndex(of: qubit)!
        }

        let clampedPrior = min(max(prior, 1e-3), 0.4)
        let channelLLR = log((1 - clampedPrior) / clampedPrior)

        var v2c = qubitChecks.map { [Double](repeating: channelLLR, count: $0.count) }
        var c2v = checkMatrix.map { [Double](repeating: 0, count: $0.count) }
        var posterior = [Double](repeating: channelLLR, count: qubitCount)

        for _ in 0..<maxIterations {
            // Check nodes (min-sum).
            for (checkIndex, check) in checkMatrix.enumerated() {
                for (position, qubit) in check.enumerated() {
                    var sign: Double = syndrome[checkIndex] ? -1 : 1
                    var magnitude = Double.infinity
                    for (otherPosition, otherQubit) in check.enumerated() where otherPosition != position {
                        let value = v2c[otherQubit][v2cPosition(qubit: otherQubit, check: checkIndex)]
                        if value < 0 { sign = -sign }
                        magnitude = min(magnitude, abs(value))
                    }
                    c2v[checkIndex][position] = sign * (magnitude.isInfinite ? 10 : magnitude)
                }
            }

            // Variable nodes.
            for qubit in 0..<qubitCount {
                var total = channelLLR
                for check in qubitChecks[qubit] {
                    total += c2v[check][checkPosition(check: check, qubit: qubit)]
                }
                posterior[qubit] = total
                for (position, check) in qubitChecks[qubit].enumerated() {
                    v2c[qubit][position] = total - c2v[check][checkPosition(check: check, qubit: qubit)]
                }
            }

            // A converged hard decision is still handed to OSD below: for
            // degenerate codes BP can converge on a valid but high-weight
            // logical-equivalent solution.
        }

        return osd0(
            checkMatrix: checkMatrix,
            syndrome: syndrome,
            posteriors: posterior,
            qubitCount: qubitCount
        )
    }

    /// OSD-0: order qubits by reliability, take the first independent columns
    /// as pivots, set all other qubits to zero, and solve for the pivots.
    private func osd0(
        checkMatrix: [[Int]],
        syndrome: [Bool],
        posteriors: [Double],
        qubitCount: Int
    ) -> [Bool] {
        let order = (0..<qubitCount).sorted { abs(posteriors[$0]) > abs(posteriors[$1]) }

        var rows = checkMatrix.map { check -> [Bool] in
            var row = [Bool](repeating: false, count: qubitCount)
            for qubit in check { row[qubit] = true }
            return row
        }
        var rhs = syndrome
        var pivotColumns: [Int] = []
        var rowIndex = 0

        for column in order {
            guard rowIndex < rows.count else { break }
            guard let pivot = (rowIndex..<rows.count).first(where: { rows[$0][column] }) else {
                continue
            }
            rows.swapAt(rowIndex, pivot)
            rhs.swapAt(rowIndex, pivot)

            for row in 0..<rows.count where row != rowIndex && rows[row][column] {
                for c in 0..<qubitCount {
                    rows[row][c] = rows[row][c] != rows[rowIndex][c]
                }
                rhs[row] = rhs[row] != rhs[rowIndex]
            }
            pivotColumns.append(column)
            rowIndex += 1
        }

        var correction = [Bool](repeating: false, count: qubitCount)
        for (index, column) in pivotColumns.enumerated() {
            correction[column] = rhs[index]
        }

        let pivotSet = Set(pivotColumns)
        let freeColumns = order.filter { !pivotSet.contains($0) }

        // Small free sets can be searched exhaustively, which enumerates the
        // entire solution space and returns the true minimum-weight solution.
        if freeColumns.count <= 14 {
            var best = correction
            var bestWeight = correction.reduce(0) { $0 + ($1 ? 1 : 0) }

            for mask in 1..<(1 << freeColumns.count) {
                var candidate = correction
                for (index, free) in freeColumns.enumerated() where (mask >> index) & 1 == 1 {
                    candidate[free].toggle()
                    for (row, column) in pivotColumns.enumerated() where rows[row][free] {
                        candidate[column].toggle()
                    }
                }
                let weight = candidate.reduce(0) { $0 + ($1 ? 1 : 0) }
                if weight < bestWeight {
                    bestWeight = weight
                    best = candidate
                }
            }
            return best
        }

        // Otherwise OSD combination sweep: try single free flips.
        var best = correction
        var bestWeight = correction.reduce(0) { $0 + ($1 ? 1 : 0) }
        for free in freeColumns.prefix(20) {
            var candidate = correction
            candidate[free].toggle()
            for (index, column) in pivotColumns.enumerated() where rows[index][free] {
                candidate[column].toggle()
            }
            let weight = candidate.reduce(0) { $0 + ($1 ? 1 : 0) }
            if weight < bestWeight {
                bestWeight = weight
                best = candidate
            }
        }
        return best
    }

    private static func syndromes(checks: [[Int]], errors: [Bool]) -> [Bool] {
        checks.map { check in
            check.reduce(false) { $0 != errors[$1] }
        }
    }
}
