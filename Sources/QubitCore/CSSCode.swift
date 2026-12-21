/// A CSS stabilizer code: commuting X- and Z-type checks over a set of qubits,
/// plus one X/Z logical operator pair per encoded qubit.
///
/// Checks and logicals are sets of qubit indices. The initializer validates
/// the CSS commutation conditions, so an invalid code fails loudly.
public struct CSSCode: Sendable {
    public let qubitCount: Int
    public let xChecks: [[Int]]
    public let zChecks: [[Int]]
    public let logicalX: [[Int]]
    public let logicalZ: [[Int]]

    public init(
        qubitCount: Int,
        xChecks: [[Int]] = [],
        zChecks: [[Int]] = [],
        logicalX: [[Int]] = [],
        logicalZ: [[Int]] = []
    ) {
        precondition(qubitCount >= 1, "A CSS code needs at least one qubit")
        precondition(logicalX.count == logicalZ.count, "Logical operators must come in pairs")

        let normalizedX = xChecks.map { Self.normalize($0, qubitCount: qubitCount) }
        let normalizedZ = zChecks.map { Self.normalize($0, qubitCount: qubitCount) }
        let normalizedLX = logicalX.map { Self.normalize($0, qubitCount: qubitCount) }
        let normalizedLZ = logicalZ.map { Self.normalize($0, qubitCount: qubitCount) }

        for xCheck in normalizedX {
            for zCheck in normalizedZ {
                precondition(Self.overlap(xCheck, zCheck) % 2 == 0, "X and Z checks must commute")
            }
        }

        for (index, logical) in normalizedLX.enumerated() {
            for zCheck in normalizedZ {
                precondition(
                    Self.overlap(logical, zCheck) % 2 == 0,
                    "Logical X must commute with Z checks"
                )
            }
            for (other, otherLogical) in normalizedLZ.enumerated() {
                let expected = index == other ? 1 : 0
                precondition(
                    Self.overlap(logical, otherLogical) % 2 == expected,
                    "Logical X and Z must anticommute in pairs"
                )
            }
        }

        for logical in normalizedLZ {
            for xCheck in normalizedX {
                precondition(
                    Self.overlap(logical, xCheck) % 2 == 0,
                    "Logical Z must commute with X checks"
                )
            }
        }

        self.qubitCount = qubitCount
        self.xChecks = normalizedX
        self.zChecks = normalizedZ
        self.logicalX = normalizedLX
        self.logicalZ = normalizedLZ
    }

    public var logicalQubitCount: Int { logicalX.count }

    public static func overlap(_ lhs: [Int], _ rhs: [Int]) -> Int {
        let set = Set(rhs)
        return lhs.reduce(0) { $0 + (set.contains($1) ? 1 : 0) }
    }

    private static func normalize(_ qubits: [Int], qubitCount: Int) -> [Int] {
        let unique = Set(qubits)
        for qubit in unique {
            precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
        }
        return unique.sorted()
    }
}

extension CSSCode {
    /// The n-qubit repetition code, protecting against bit flips.
    ///
    /// Z checks compare neighbouring qubits; the single logical qubit has
    /// distance `n` against X errors and 1 against Z errors.
    public static func repetition(size: Int) -> CSSCode {
        precondition(size >= 2, "Repetition code needs at least two qubits")
        return CSSCode(
            qubitCount: size,
            zChecks: (0..<(size - 1)).map { [$0, $0 + 1] },
            logicalX: [Array(0..<size)],
            logicalZ: [[0]]
        )
    }

    /// The toric code on an L x L torus, expressed as a CSS code.
    public static func toric(size: Int) -> CSSCode {
        let lattice = ToricLattice(size: size)
        return CSSCode(
            qubitCount: lattice.qubitCount,
            xChecks: (0..<lattice.vertexCount).map { lattice.vertexEdges($0) },
            zChecks: (0..<lattice.faceCount).map { lattice.faceEdges($0) },
            logicalX: (0..<2).map { lattice.logicalXEdges($0) },
            logicalZ: (0..<2).map { lattice.logicalZEdges($0) }
        )
    }

    /// The rotated surface code of odd distance `d`, on a `d x d` array of
    /// data qubits (qubit `(a, b)` is `a + b * d`).
    ///
    /// Stabilizer centers sit on the dual grid at `(i + 0.5, j + 0.5)`. Interior
    /// centers are weight-4; boundary centers are weight-2 and alternate type,
    /// with X-type checks kept on the top/bottom edges and Z-type on the
    /// left/right edges.
    public static func surface(distance d: Int) -> CSSCode {
        precondition(d >= 3 && d % 2 == 1, "Rotated surface code needs an odd distance >= 3")

        var xChecks: [[Int]] = []
        var zChecks: [[Int]] = []

        for j in -1..<d {
            for i in -1..<d {
                var qubits: [Int] = []
                for b in [j, j + 1] where (0..<d).contains(b) {
                    for a in [i, i + 1] where (0..<d).contains(a) {
                        qubits.append(a + b * d)
                    }
                }
                guard qubits.count >= 2 else { continue }

                let isX = (i + j) % 2 == 0
                let onHorizontalBoundary = j == -1 || j == d - 1
                let onVerticalBoundary = i == -1 || i == d - 1

                if onHorizontalBoundary && !isX { continue }
                if onVerticalBoundary && isX { continue }

                if isX {
                    xChecks.append(qubits)
                } else {
                    zChecks.append(qubits)
                }
            }
        }

        let logicalZ = (0..<d).map { $0 + (d - 1) * d }  // top row
        let logicalX = (0..<d).map { $0 * d }            // left column

        return CSSCode(
            qubitCount: d * d,
            xChecks: xChecks,
            zChecks: zChecks,
            logicalX: [logicalX],
            logicalZ: [logicalZ]
        )
    }

    /// The 7-qubit Steane color code, the smallest triangular 6.6.6 color code.
    ///
    /// X and Z checks share the same three weight-4 faces; qubit 0 lies on all
    /// three faces, which is why the code has distance 3.
    public static func steane() -> CSSCode {
        let faces = [
            [0, 1, 2, 3],
            [0, 1, 4, 5],
            [0, 2, 4, 6],
        ]
        return CSSCode(
            qubitCount: 7,
            xChecks: faces,
            zChecks: faces,
            logicalX: [[0, 1, 2, 3, 4, 5, 6]],
            logicalZ: [[0, 1, 2, 3, 4, 5, 6]]
        )
    }

    /// The 9-qubit Shor code: three repetition blocks for bit flips, with
    /// phase-flip checks spanning pairs of blocks.
    public static func shor() -> CSSCode {
        CSSCode(
            qubitCount: 9,
            xChecks: [[0, 1, 2, 3, 4, 5], [3, 4, 5, 6, 7, 8]],
            zChecks: [[0, 1], [1, 2], [3, 4], [4, 5], [6, 7], [7, 8]],
            logicalX: [[0, 1, 2]],
            logicalZ: [[0, 3, 6]]
        )
    }

    /// The `[[15, 7, 3]]` quantum Hamming code, the self-dual CSS code built
    /// from the classical Hamming parity check. Seven logical qubits!
    public static func quantumHamming() -> CSSCode {
        let qubitCount = 15
        // Column `qubit` is the binary representation of qubit + 1.
        let checks: [[Int]] = (0..<4).map { row in
            (0..<qubitCount).filter { ((($0 + 1) >> row) & 1) == 1 }
        }
        let logicals = logicalOperators(qubitCount: qubitCount, xChecks: checks, zChecks: checks)
        return CSSCode(
            qubitCount: qubitCount,
            xChecks: checks,
            zChecks: checks,
            logicalX: logicals.logicalX,
            logicalZ: logicals.logicalZ
        )
    }

    /// Computes a symplectic basis of logical operators for a CSS code from its
    /// X and Z checks.    ///
    /// X logicals span the kernel of the Z checks modulo the X checks; Z
    /// logicals are chosen so that `X_i` and `Z_j` anticommute exactly when
    /// `i == j`.
    public static func logicalOperators(
        qubitCount: Int,
        xChecks: [[Int]],
        zChecks: [[Int]]
    ) -> (logicalX: [[Int]], logicalZ: [[Int]]) {
        let xRepresentatives = quotientBasis(checks: zChecks, modulo: xChecks, qubitCount: qubitCount)
        let zRepresentatives = quotientBasis(checks: xChecks, modulo: zChecks, qubitCount: qubitCount)
        precondition(xRepresentatives.count == zRepresentatives.count, "Logical counts must agree")
        let count = xRepresentatives.count
        guard count > 0 else { return ([], []) }

        // Pairing matrix P[i][j] = X_i . Z_j, then adjust Z to make it the identity.
        var pairing = [[Int]](repeating: [Int](repeating: 0, count: count), count: count)
        for i in 0..<count {
            for j in 0..<count {
                pairing[i][j] = overlap(xRepresentatives[i], zRepresentatives[j]) % 2
            }
        }
        guard let inverse = invertGF2(pairing) else {
            preconditionFailure("Logical operators must have a nondegenerate pairing")
        }

        var logicalZ = [[Int]](repeating: [], count: count)
        for j in 0..<count {
            var combined: [Int] = []
            for k in 0..<count where inverse[j][k] == 1 {
                combined = symmetricDifference(combined, zRepresentatives[k])
            }
            logicalZ[j] = combined
        }

        return (xRepresentatives, logicalZ)
    }

    /// Basis of `ker(checks)` modulo `rowspace(modulo)`.
    private static func quotientBasis(
        checks: [[Int]],
        modulo: [[Int]],
        qubitCount: Int
    ) -> [[Int]] {
        let moduloReduction = rrefRows(modulo, qubitCount: qubitCount)
        let checkReduction = rrefRows(checks, qubitCount: qubitCount)
        let checkPivots = Set(checkReduction.pivots)

        // Kernel basis of `checks`, reduced into the quotient by `modulo`.
        var reducedCandidates: [[Bool]] = []
        for free in 0..<qubitCount where !checkPivots.contains(free) {
            var vector = [Bool](repeating: false, count: qubitCount)
            vector[free] = true
            for (row, pivot) in checkReduction.pivots.enumerated() where checkReduction.rows[row][free] {
                vector[pivot] = true
            }
            for (row, pivot) in moduloReduction.pivots.enumerated() where vector[pivot] {
                for column in 0..<qubitCount {
                    vector[column] = vector[column] != moduloReduction.rows[row][column]
                }
            }
            if vector.contains(true) {
                reducedCandidates.append(vector)
            }
        }

        // Keep a maximal independent subset (Gaussian elimination).
        var echelon: [(vector: [Bool], pivot: Int)] = []
        for candidate in reducedCandidates {
            var vector = candidate
            for (basisVector, pivot) in echelon where vector[pivot] {
                for column in 0..<qubitCount {
                    vector[column] = vector[column] != basisVector[column]
                }
            }
            if let pivot = vector.firstIndex(of: true) {
                echelon.append((vector, pivot))
                echelon.sort { $0.pivot < $1.pivot }
            }
        }

        return echelon.map { entry in
            entry.vector.indices.filter { entry.vector[$0] }
        }
    }

    private static func rrefRows(
        _ rowSets: [[Int]],
        qubitCount: Int
    ) -> (rows: [[Bool]], pivots: [Int]) {
        var rows = rowSets.map { set -> [Bool] in
            var row = [Bool](repeating: false, count: qubitCount)
            for qubit in set { row[qubit] = true }
            return row
        }
        var pivots: [Int] = []
        var pivotRow = 0
        for column in 0..<qubitCount {
            guard let found = (pivotRow..<rows.count).first(where: { rows[$0][column] }) else {
                continue
            }
            rows.swapAt(pivotRow, found)
            for row in 0..<rows.count where row != pivotRow && rows[row][column] {
                for c in 0..<qubitCount {
                    rows[row][c] = rows[row][c] != rows[pivotRow][c]
                }
            }
            pivots.append(column)
            pivotRow += 1
        }
        return (rows, pivots)
    }

    private static func invertGF2(_ matrix: [[Int]]) -> [[Int]]? {
        let n = matrix.count
        var a = matrix.map { $0.map { $0 % 2 } }
        var inverse = (0..<n).map { i in (0..<n).map { j in i == j ? 1 : 0 } }

        for column in 0..<n {
            guard let pivot = (column..<n).first(where: { a[$0][column] == 1 }) else {
                return nil
            }
            a.swapAt(column, pivot)
            inverse.swapAt(column, pivot)
            for row in 0..<n where row != column && a[row][column] == 1 {
                for c in 0..<n {
                    a[row][c] ^= a[column][c]
                    inverse[row][c] ^= inverse[column][c]
                }
            }
        }
        return inverse
    }

    private static func symmetricDifference(_ lhs: [Int], _ rhs: [Int]) -> [Int] {
        Array(Set(lhs).symmetricDifference(Set(rhs))).sorted()
    }

    /// Hypergraph product of two classical codes: a CSS code with
    /// `n1*n2 + m1*m2` qubits and `k1*k2 + (n1-k1)*(n2-k2)` logical qubits.
    public static func hypergraphProduct(_ first: ClassicalCode, _ second: ClassicalCode) -> CSSCode {
        let n1 = first.qubitCount
        let m1 = first.checks.count
        let n2 = second.qubitCount
        let m2 = second.checks.count
        let dataCount = n1 * n2
        let qubitCount = dataCount + m1 * m2

        func dataQubit(_ a: Int, _ b: Int) -> Int { a * n2 + b }
        func checkQubit(_ a: Int, _ b: Int) -> Int { dataCount + a * m2 + b }

        // X checks: H1 on data-data plus H2^T on check-check.
        var xChecks: [[Int]] = []
        for check1 in 0..<m1 {
            for qubit2 in 0..<n2 {
                var support: [Int] = []
                for qubit1 in first.checks[check1] {
                    support.append(dataQubit(qubit1, qubit2))
                }
                for check2 in 0..<m2 where second.checks[check2].contains(qubit2) {
                    support.append(checkQubit(check1, check2))
                }
                xChecks.append(support)
            }
        }

        // Z checks: H2 on data-data plus H1^T on check-check.
        var zChecks: [[Int]] = []
        for qubit1 in 0..<n1 {
            for check2 in 0..<m2 {
                var support: [Int] = []
                for qubit2 in second.checks[check2] {
                    support.append(dataQubit(qubit1, qubit2))
                }
                for check1 in 0..<m1 where first.checks[check1].contains(qubit1) {
                    support.append(checkQubit(check1, check2))
                }
                zChecks.append(support)
            }
        }

        let logicals = logicalOperators(qubitCount: qubitCount, xChecks: xChecks, zChecks: zChecks)
        return CSSCode(
            qubitCount: qubitCount,
            xChecks: xChecks,
            zChecks: zChecks,
            logicalX: logicals.logicalX,
            logicalZ: logicals.logicalZ
        )
    }
}

/// A classical binary linear code given by its parity-check matrix.
public struct ClassicalCode: Sendable {
    public let qubitCount: Int
    public let checks: [[Int]]

    public init(qubitCount: Int, checks: [[Int]]) {
        precondition(qubitCount >= 1, "A classical code needs at least one bit")
        self.qubitCount = qubitCount
        self.checks = checks.map { Array(Set($0)).sorted() }
    }

    /// The `[2^r - 1, 2^r - 1 - r, 3]` Hamming code.
    public static func hamming(parityChecks r: Int) -> ClassicalCode {
        precondition(r >= 2, "Hamming code needs at least two parity checks")
        let qubitCount = (1 << r) - 1
        let checks = (0..<r).map { row in
            (0..<qubitCount).filter { ((($0 + 1) >> row) & 1) == 1 }
        }
        return ClassicalCode(qubitCount: qubitCount, checks: checks)
    }
}
