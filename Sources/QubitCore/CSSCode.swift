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
}
