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
/// generators.
///
/// This is the scalable alternative to a dense statevector (which would need
/// `2^n` amplitudes): the full state is described by the generator tableau,
/// and single-qubit reduced states can still be computed exactly.
public struct StabilizerState: Sendable {
    public let qubitCount: Int

    private var x: [[Bool]]
    private var z: [[Bool]]
    /// Phase exponent mod 4: generator = i^phase * X^x Z^z.
    private var phase: [Int]

    private struct ReducedBasis {
        var x: [[Bool]]
        var z: [[Bool]]
        /// transform[j][k]: generator k contributes to reduced row j.
        var transform: [[Bool]]
        var pivots: [Int]
    }

    // MARK: - Initialization

    /// The product state `|0...0>`.
    public init(qubitCount: Int) {
        precondition(qubitCount >= 1, "A stabilizer state needs at least one qubit")
        self.qubitCount = qubitCount
        x = Array(repeating: [Bool](repeating: false, count: qubitCount), count: qubitCount)
        z = Array(repeating: [Bool](repeating: false, count: qubitCount), count: qubitCount)
        phase = Array(repeating: 0, count: qubitCount)
        for qubit in 0..<qubitCount {
            z[qubit][qubit] = true
        }
    }

    /// Builds the unique pure state with eigenvalue +1 (or -1) for each
    /// generator. Exactly one generator per qubit is required; they must be
    /// independent and mutually commuting.
    public init(qubitCount: Int, generators: [PauliTerm]) {
        precondition(qubitCount >= 1)
        precondition(generators.count == qubitCount, "Need exactly one generator per qubit")

        var xRows = Array(repeating: [Bool](repeating: false, count: qubitCount), count: qubitCount)
        var zRows = Array(repeating: [Bool](repeating: false, count: qubitCount), count: qubitCount)
        var phases = [Int](repeating: 0, count: qubitCount)

        for (row, generator) in generators.enumerated() {
            for qubit in generator.xEdges {
                precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
                xRows[row][qubit] = true
            }
            for qubit in generator.zEdges {
                precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
                zRows[row][qubit] = true
            }
            phases[row] = generator.sign < 0 ? 2 : 0
        }

        for a in 0..<qubitCount {
            for b in (a + 1)..<qubitCount {
                precondition(
                    Self.symplectic(x1: xRows[a], z1: zRows[a], x2: xRows[b], z2: zRows[b]) == 0,
                    "Generators must commute"
                )
            }
        }
        precondition(Self.isIndependent(x: xRows, z: zRows), "Generators must be independent")

        self.qubitCount = qubitCount
        self.x = xRows
        self.z = zRows
        self.phase = phases
    }

    // MARK: - Gates

    public mutating func applyH(_ qubit: Int) {
        precondition((0..<qubitCount).contains(qubit))
        for row in 0..<qubitCount {
            let oldX = x[row][qubit]
            let oldZ = z[row][qubit]
            x[row][qubit] = oldZ
            z[row][qubit] = oldX
            if oldX && oldZ {
                phase[row] = (phase[row] + 2) % 4
            }
        }
    }

    public mutating func applyS(_ qubit: Int) {
        precondition((0..<qubitCount).contains(qubit))
        for row in 0..<qubitCount where x[row][qubit] {
            z[row][qubit].toggle()
            phase[row] = (phase[row] + 1) % 4
        }
    }

    public mutating func applyX(_ qubit: Int) {
        precondition((0..<qubitCount).contains(qubit))
        for row in 0..<qubitCount where z[row][qubit] {
            phase[row] = (phase[row] + 2) % 4
        }
    }

    public mutating func applyZ(_ qubit: Int) {
        precondition((0..<qubitCount).contains(qubit))
        for row in 0..<qubitCount where x[row][qubit] {
            phase[row] = (phase[row] + 2) % 4
        }
    }

    public mutating func applyCNOT(control: Int, target: Int) {
        precondition(control != target)
        precondition((0..<qubitCount).contains(control) && (0..<qubitCount).contains(target))
        for row in 0..<qubitCount {
            if x[row][control] { x[row][target].toggle() }
            if z[row][target] { z[row][control].toggle() }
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
        return (0..<qubitCount).map { qubit in
            let ex = expectation(term: PauliTerm(xEdges: [qubit]), basis: basis)
            let ey = expectation(term: PauliTerm(xEdges: [qubit], zEdges: [qubit]), basis: basis)
            let ez = expectation(term: PauliTerm(zEdges: [qubit]), basis: basis)
            return SIMD3(Double(ex), Double(ey), Double(ez))
        }
    }

    public func blochVector(of qubit: Int) -> SIMD3<Double> {
        precondition((0..<qubitCount).contains(qubit))
        return blochVectors()[qubit]
    }

    // MARK: - Expectation internals

    private func expectation(term: PauliTerm, basis: ReducedBasis) -> Int {
        var (px, pz) = bits(for: term)

        // Phase of the target in the i^p X^x Z^z representation: Y = i X Z.
        var targetPhase = 0
        for qubit in 0..<qubitCount where px[qubit] && pz[qubit] {
            targetPhase = (targetPhase + 1) % 4
        }

        // If the target anticommutes with any generator, its expectation is 0.
        for row in 0..<qubitCount {
            var parity = false
            for qubit in 0..<qubitCount {
                if (px[qubit] && z[row][qubit]) != (pz[qubit] && x[row][qubit]) {
                    parity.toggle()
                }
            }
            if parity { return 0 }
        }

        // Solve R c' = P in the row-reduced basis.
        var coefficients = [Bool](repeating: false, count: qubitCount)
        for (row, pivot) in basis.pivots.enumerated() {
            let bit = pivot < qubitCount ? px[pivot] : pz[pivot - qubitCount]
            guard bit else { continue }
            coefficients[row] = true
            for qubit in 0..<qubitCount {
                px[qubit] = px[qubit] != basis.x[row][qubit]
                pz[qubit] = pz[qubit] != basis.z[row][qubit]
            }
        }
        assert(!px.contains(true) && !pz.contains(true), "Commuting Pauli must lie in the stabilizer span")

        // Map back to a combination of the original generators.
        var combination = [Bool](repeating: false, count: qubitCount)
        for row in 0..<qubitCount where coefficients[row] {
            for qubit in 0..<qubitCount {
                combination[qubit] = combination[qubit] != basis.transform[row][qubit]
            }
        }

        // Phase of the generator product, in generator order.
        var accX = [Bool](repeating: false, count: qubitCount)
        var accZ = [Bool](repeating: false, count: qubitCount)
        var accPhase = 0
        for row in 0..<qubitCount where combination[row] {
            var dot = false
            for qubit in 0..<qubitCount where accZ[qubit] && x[row][qubit] {
                dot.toggle()
            }
            accPhase = (accPhase + phase[row] + (dot ? 2 : 0)) % 4
            for qubit in 0..<qubitCount {
                accX[qubit] = accX[qubit] != x[row][qubit]
                accZ[qubit] = accZ[qubit] != z[row][qubit]
            }
        }

        let difference = ((accPhase - targetPhase) % 4 + 4) % 4
        return difference == 0 ? 1 : -1
    }

    private func bits(for term: PauliTerm) -> (x: [Bool], z: [Bool]) {
        var px = [Bool](repeating: false, count: qubitCount)
        var pz = [Bool](repeating: false, count: qubitCount)
        for qubit in term.xEdges {
            precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
            px[qubit] = true
        }
        for qubit in term.zEdges {
            precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
            pz[qubit] = true
        }
        return (px, pz)
    }

    /// Row-reduces the generator matrix while tracking which generators make
    /// up each reduced row.
    private func reducedBasis() -> ReducedBasis {
        var rx = x
        var rz = z
        var transform = (0..<qubitCount).map { row in
            var bits = [Bool](repeating: false, count: qubitCount)
            bits[row] = true
            return bits
        }
        var pivots: [Int] = []
        var pivotRow = 0

        for column in 0..<(2 * qubitCount) {
            guard pivotRow < qubitCount else { break }

            var found = -1
            for row in pivotRow..<qubitCount {
                let bit = column < qubitCount ? rx[row][column] : rz[row][column - qubitCount]
                if bit {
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
                let bit = column < qubitCount ? rx[row][column] : rz[row][column - qubitCount]
                guard bit else { continue }
                for qubit in 0..<qubitCount {
                    rx[row][qubit] = rx[row][qubit] != rx[pivotRow][qubit]
                    rz[row][qubit] = rz[row][qubit] != rz[pivotRow][qubit]
                    transform[row][qubit] = transform[row][qubit] != transform[pivotRow][qubit]
                }
            }

            pivots.append(column)
            pivotRow += 1
        }

        return ReducedBasis(x: rx, z: rz, transform: transform, pivots: pivots)
    }

    // MARK: - Validation helpers

    private static func symplectic(x1: [Bool], z1: [Bool], x2: [Bool], z2: [Bool]) -> Int {
        var parity = false
        for qubit in 0..<x1.count {
            if (x1[qubit] && z2[qubit]) != (z1[qubit] && x2[qubit]) {
                parity.toggle()
            }
        }
        return parity ? 1 : 0
    }

    private static func isIndependent(x: [[Bool]], z: [[Bool]]) -> Bool {
        let count = x.count
        var rows: [[Bool]] = (0..<count).map { x[$0] + z[$0] }
        var rank = 0
        for column in 0..<(2 * count) {
            var found = -1
            for row in rank..<count where rows[row][column] {
                found = row
                break
            }
            guard found >= 0 else { continue }
            rows.swapAt(rank, found)
            for row in (rank + 1)..<count where rows[row][column] {
                for c in 0..<(2 * count) {
                    rows[row][c] = rows[row][c] != rows[rank][c]
                }
            }
            rank += 1
            if rank == count { break }
        }
        return rank == count
    }
}
