import Foundation

/// A multi-qubit Pauli operator described by the qubits it acts on.
///
/// `xEdges` carry an X factor, `zEdges` a Z factor (a qubit in both is Y),
/// and `sign` is +1 or -1.
public struct PauliTerm: Sendable {
    public var xEdges: [Int]
    public var zEdges: [Int]
    public var sign: Int

    public init(xEdges: [Int] = [], zEdges: [Int] = [], sign: Int = 1) {
        self.xEdges = xEdges
        self.zEdges = zEdges
        self.sign = sign
    }
}

/// A pure stabilizer state on `n` qubits, tracked with `n` commuting Pauli
/// generators packed into 64-bit words.
///
/// This is the scalable alternative to a dense statevector (which would need
/// `2^n` amplitudes): the full state is described by the generator tableau,
/// and single-qubit reduced states can still be computed exactly.
public struct StabilizerState: Sendable {
    public let qubitCount: Int

    private let wordCount: Int
    private var x: [[UInt64]]
    private var z: [[UInt64]]
    /// Phase exponent mod 4: generator = i^phase * X^x Z^z.
    private var phase: [Int]

    private struct ReducedBasis {
        var x: [[UInt64]]
        var z: [[UInt64]]
        /// transform[j][k]: generator k contributes to reduced row j.
        var transform: [[UInt64]]
        var pivots: [Int]
    }

    // MARK: - Initialization

    /// The product state `|0...0>`.
    public init(qubitCount: Int) {
        precondition(qubitCount >= 1, "A stabilizer state needs at least one qubit")
        self.qubitCount = qubitCount
        wordCount = (qubitCount + 63) / 64
        x = Array(repeating: [UInt64](repeating: 0, count: wordCount), count: qubitCount)
        z = Array(repeating: [UInt64](repeating: 0, count: wordCount), count: qubitCount)
        phase = Array(repeating: 0, count: qubitCount)
        for qubit in 0..<qubitCount {
            z[qubit][qubit >> 6] |= UInt64(1) << UInt64(qubit & 63)
        }
    }

    /// Builds the unique pure state with eigenvalue +1 (or -1) for each
    /// generator. Exactly one generator per qubit is required; they must be
    /// independent and mutually commuting.
    public init(qubitCount: Int, generators: [PauliTerm]) {
        precondition(qubitCount >= 1)
        precondition(generators.count == qubitCount, "Need exactly one generator per qubit")

        let words = (qubitCount + 63) / 64
        var xRows = Array(repeating: [UInt64](repeating: 0, count: words), count: qubitCount)
        var zRows = Array(repeating: [UInt64](repeating: 0, count: words), count: qubitCount)
        var phases = [Int](repeating: 0, count: qubitCount)

        for (row, generator) in generators.enumerated() {
            for qubit in generator.xEdges {
                precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
                xRows[row][qubit >> 6] |= UInt64(1) << UInt64(qubit & 63)
            }
            for qubit in generator.zEdges {
                precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
                zRows[row][qubit >> 6] |= UInt64(1) << UInt64(qubit & 63)
            }
            phases[row] = generator.sign < 0 ? 2 : 0
        }

        for a in 0..<qubitCount {
            for b in (a + 1)..<qubitCount {
                let anticommutes = Self.parity(xRows[a], zRows[b]) != Self.parity(zRows[a], xRows[b])
                precondition(!anticommutes, "Generators must commute")
            }
        }
        precondition(Self.isIndependent(x: xRows, z: zRows), "Generators must be independent")

        self.qubitCount = qubitCount
        wordCount = words
        self.x = xRows
        self.z = zRows
        self.phase = phases
    }

    // MARK: - Gates

    public mutating func applyH(_ qubit: Int) {
        precondition((0..<qubitCount).contains(qubit))
        let word = qubit >> 6
        let mask = UInt64(1) << UInt64(qubit & 63)
        for row in 0..<qubitCount {
            let xBit = x[row][word] & mask != 0
            let zBit = z[row][word] & mask != 0
            if xBit != zBit {
                x[row][word] ^= mask
                z[row][word] ^= mask
            }
            if xBit && zBit {
                phase[row] = (phase[row] + 2) % 4
            }
        }
    }

    public mutating func applyS(_ qubit: Int) {
        precondition((0..<qubitCount).contains(qubit))
        let word = qubit >> 6
        let mask = UInt64(1) << UInt64(qubit & 63)
        for row in 0..<qubitCount where x[row][word] & mask != 0 {
            z[row][word] ^= mask
            phase[row] = (phase[row] + 1) % 4
        }
    }

    public mutating func applyX(_ qubit: Int) {
        precondition((0..<qubitCount).contains(qubit))
        let word = qubit >> 6
        let mask = UInt64(1) << UInt64(qubit & 63)
        for row in 0..<qubitCount where z[row][word] & mask != 0 {
            phase[row] = (phase[row] + 2) % 4
        }
    }

    public mutating func applyZ(_ qubit: Int) {
        precondition((0..<qubitCount).contains(qubit))
        let word = qubit >> 6
        let mask = UInt64(1) << UInt64(qubit & 63)
        for row in 0..<qubitCount where x[row][word] & mask != 0 {
            phase[row] = (phase[row] + 2) % 4
        }
    }

    public mutating func applyCNOT(control: Int, target: Int) {
        precondition(control != target)
        precondition((0..<qubitCount).contains(control) && (0..<qubitCount).contains(target))
        let controlWord = control >> 6
        let controlMask = UInt64(1) << UInt64(control & 63)
        let targetWord = target >> 6
        let targetMask = UInt64(1) << UInt64(target & 63)
        for row in 0..<qubitCount {
            if x[row][controlWord] & controlMask != 0 {
                x[row][targetWord] ^= targetMask
            }
            if z[row][targetWord] & targetMask != 0 {
                z[row][controlWord] ^= controlMask
            }
        }
    }

    // MARK: - Expectation values

    /// The expectation of a Pauli term: -1, 0, or +1.
    public func expectation(_ term: PauliTerm) -> Int {
        expectation(term: term, basis: reducedBasis())
    }

    /// The expectations of several Pauli terms, sharing one row reduction.
    public func expectations(_ terms: [PauliTerm]) -> [Int] {
        let basis = reducedBasis()
        return terms.map { expectation(term: $0, basis: basis) }
    }

    /// Reduced Bloch vector `(⟨X⟩, ⟨Y⟩, ⟨Z⟩)` for every qubit.
    ///
    /// A stabilizer state's single-qubit reduced state is either pure (unit
    /// vector) or maximally mixed (zero), so components are exactly 0 or +-1.
    public func blochVectors() -> [SIMD3<Double>] {
        let basis = reducedBasis()
        var vectors = [SIMD3<Double>](repeating: .zero, count: qubitCount)
        for qubit in 0..<qubitCount {
            vectors[qubit] = blochVector(of: qubit, basis: basis)
        }
        return vectors
    }

    public func blochVector(of qubit: Int) -> SIMD3<Double> {
        precondition((0..<qubitCount).contains(qubit))
        return blochVector(of: qubit, basis: reducedBasis())
    }

    private func blochVector(of qubit: Int, basis: ReducedBasis) -> SIMD3<Double> {
        let word = qubit >> 6
        let mask = UInt64(1) << UInt64(qubit & 63)

        // The reduced state is pure in at most one direction: all generators
        // must project onto that same Pauli (or the identity).
        var allX = true
        var allZ = true
        var allXY = true
        for row in 0..<qubitCount {
            let xBit = x[row][word] & mask != 0
            let zBit = z[row][word] & mask != 0
            if xBit { allX = false }
            if zBit { allZ = false }
            if xBit != zBit { allXY = false }
        }

        if allX && allZ { return .zero }

        let term: PauliTerm
        let direction: SIMD3<Double>
        if allX {
            term = PauliTerm(zEdges: [qubit])
            direction = SIMD3(0, 0, 1)
        } else if allZ {
            term = PauliTerm(xEdges: [qubit])
            direction = SIMD3(1, 0, 0)
        } else if allXY {
            term = PauliTerm(xEdges: [qubit], zEdges: [qubit])
            direction = SIMD3(0, 1, 0)
        } else {
            return .zero
        }

        return direction * Double(expectation(term: term, basis: basis))
    }

    // MARK: - Expectation internals

    private func expectation(term: PauliTerm, basis: ReducedBasis) -> Int {
        var px = [UInt64](repeating: 0, count: wordCount)
        var pz = [UInt64](repeating: 0, count: wordCount)
        for qubit in term.xEdges {
            precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
            px[qubit >> 6] |= UInt64(1) << UInt64(qubit & 63)
        }
        for qubit in term.zEdges {
            precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
            pz[qubit >> 6] |= UInt64(1) << UInt64(qubit & 63)
        }

        // Phase of the target: Y = i X Z, so each Y site contributes i.
        var targetPhase = 0
        for word in 0..<wordCount {
            targetPhase = (targetPhase + (px[word] & pz[word]).nonzeroBitCount) % 4
        }

        // If the target anticommutes with any generator, its expectation is 0.
        for row in 0..<qubitCount {
            if Self.parity(px, z[row]) != Self.parity(pz, x[row]) {
                return 0
            }
        }

        // Solve R c' = P in the row-reduced basis.
        var coefficients = [Bool](repeating: false, count: qubitCount)
        for (row, pivot) in basis.pivots.enumerated() {
            let bitSet = pivot < qubitCount ? Self.bit(px, pivot) : Self.bit(pz, pivot - qubitCount)
            guard bitSet else { continue }
            coefficients[row] = true
            Self.xorInto(&px, basis.x[row])
            Self.xorInto(&pz, basis.z[row])
        }
        assert(px.allSatisfy { $0 == 0 } && pz.allSatisfy { $0 == 0 },
               "Commuting Pauli must lie in the stabilizer span")

        // Map back to a combination of the original generators.
        var combination = [UInt64](repeating: 0, count: wordCount)
        for row in 0..<qubitCount where coefficients[row] {
            Self.xorInto(&combination, basis.transform[row])
        }

        // Phase of the generator product, in generator order.
        var accX = [UInt64](repeating: 0, count: wordCount)
        var accZ = [UInt64](repeating: 0, count: wordCount)
        var accPhase = 0
        for row in 0..<qubitCount where Self.bit(combination, row) {
            let dot = Self.parity(accZ, x[row])
            accPhase = (accPhase + phase[row] + (dot ? 2 : 0)) % 4
            Self.xorInto(&accX, x[row])
            Self.xorInto(&accZ, z[row])
        }

        let difference = ((accPhase - targetPhase) % 4 + 4) % 4
        return difference == 0 ? 1 : -1
    }

    /// Row-reduces the generator matrix while tracking which generators make
    /// up each reduced row.
    private func reducedBasis() -> ReducedBasis {
        var rx = x
        var rz = z
        var transform = (0..<qubitCount).map { row in
            var bits = [UInt64](repeating: 0, count: wordCount)
            bits[row >> 6] = UInt64(1) << UInt64(row & 63)
            return bits
        }
        var pivots: [Int] = []
        var pivotRow = 0

        for column in 0..<(2 * qubitCount) {
            guard pivotRow < qubitCount else { break }
            let bitIndex = column < qubitCount ? column : column - qubitCount
            let columnWord = bitIndex >> 6
            let columnMask = UInt64(1) << UInt64(bitIndex & 63)

            var found = -1
            for row in pivotRow..<qubitCount {
                let bits = column < qubitCount ? rx[row] : rz[row]
                if bits[columnWord] & columnMask != 0 {
                    found = row
                    break
                }
            }
            guard found >= 0 else { continue }

            if found != pivotRow {
                rx.swapAt(pivotRow, found)
                rz.swapAt(pivotRow, found)
                transform.swapAt(pivotRow, found)
            }

            for row in 0..<qubitCount where row != pivotRow {
                let bits = column < qubitCount ? rx[row] : rz[row]
                guard bits[columnWord] & columnMask != 0 else { continue }
                Self.xorInto(&rx[row], rx[pivotRow])
                Self.xorInto(&rz[row], rz[pivotRow])
                Self.xorInto(&transform[row], transform[pivotRow])
            }

            pivots.append(column)
            pivotRow += 1
        }

        return ReducedBasis(x: rx, z: rz, transform: transform, pivots: pivots)
    }

    // MARK: - Bit helpers

    private static func bit(_ bits: [UInt64], _ index: Int) -> Bool {
        bits[index >> 6] & (UInt64(1) << UInt64(index & 63)) != 0
    }

    /// Parity of the bitwise overlap of two packed bit vectors.
    private static func parity(_ lhs: [UInt64], _ rhs: [UInt64]) -> Bool {
        var result: UInt64 = 0
        for word in 0..<lhs.count {
            result ^= lhs[word] & rhs[word]
        }
        return result.nonzeroBitCount % 2 == 1
    }

    private static func xorInto(_ target: inout [UInt64], _ source: [UInt64]) {
        for word in 0..<target.count {
            target[word] ^= source[word]
        }
    }

    private static func isIndependent(x: [[UInt64]], z: [[UInt64]]) -> Bool {
        let count = x.count
        let words = x[0].count
        var rows = (0..<count).map { x[$0] + z[$0] }
        var rank = 0
        for column in 0..<(2 * words * 64) {
            let word = column >> 6
            let mask = UInt64(1) << UInt64(column & 63)
            var found = -1
            for row in rank..<count where rows[row][word] & mask != 0 {
                found = row
                break
            }
            guard found >= 0 else { continue }
            rows.swapAt(rank, found)
            for row in (rank + 1)..<count where rows[row][word] & mask != 0 {
                for w in 0..<(2 * words) {
                    rows[row][w] ^= rows[rank][w]
                }
            }
            rank += 1
            if rank == count { break }
        }
        return rank == count
    }
}
