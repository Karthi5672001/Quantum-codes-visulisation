/// A matching decoder for graphlike CSS codes.
///
/// "Graphlike" means each qubit touches at most two checks of the type being
/// decoded; qubits touching fewer sit on a boundary and can match to it.
/// This covers the toric, surface and repetition codes.
public struct CSSMatchDecoder: Sendable {
    private let code: CSSCode
    private let xAdjacency: [[(node: Int, qubit: Int)]]
    private let zAdjacency: [[(node: Int, qubit: Int)]]
    private let xBoundaryNode: Int
    private let zBoundaryNode: Int

    public init(code: CSSCode) {
        self.code = code
        let xGraph = Self.adjacency(checks: code.xChecks, qubitCount: code.qubitCount)
        let zGraph = Self.adjacency(checks: code.zChecks, qubitCount: code.qubitCount)
        xAdjacency = xGraph.adjacency
        xBoundaryNode = xGraph.boundary
        zAdjacency = zGraph.adjacency
        zBoundaryNode = zGraph.boundary
    }

    /// Correction for X errors, from the violated Z checks.
    public func correctX(xErrors: [Bool]) -> [Bool] {
        let defects = Self.syndromes(checks: code.zChecks, errors: xErrors)
        return match(
            defects: defects,
            adjacency: zAdjacency,
            boundaryNode: zBoundaryNode,
            qubitCount: code.qubitCount
        )
    }

    /// Correction for Z errors, from the violated X checks.
    public func correctZ(zErrors: [Bool]) -> [Bool] {
        let defects = Self.syndromes(checks: code.xChecks, errors: zErrors)
        return match(
            defects: defects,
            adjacency: xAdjacency,
            boundaryNode: xBoundaryNode,
            qubitCount: code.qubitCount
        )
    }

    // MARK: - Internals

    private static func syndromes(checks: [[Int]], errors: [Bool]) -> [Bool] {
        checks.map { check in
            check.reduce(false) { $0 != errors[$1] }
        }
    }

    private static func adjacency(
        checks: [[Int]],
        qubitCount: Int
    ) -> (adjacency: [[(node: Int, qubit: Int)]], boundary: Int) {
        var incident = [[Int]](repeating: [], count: qubitCount)
        for (checkIndex, check) in checks.enumerated() {
            for qubit in check {
                incident[qubit].append(checkIndex)
            }
        }

        var adjacency = [[(node: Int, qubit: Int)]](repeating: [], count: checks.count)
        let boundary = checks.count

        for qubit in 0..<qubitCount {
            let attached = incident[qubit]
            precondition(attached.count <= 2, "Code is not graphlike for this check type")
            if attached.count == 2 {
                adjacency[attached[0]].append((attached[1], qubit))
                adjacency[attached[1]].append((attached[0], qubit))
            } else if attached.count == 1 {
                adjacency[attached[0]].append((boundary, qubit))
            }
        }

        return (adjacency, boundary)
    }

    /// Greedy nearest-neighbour matching by BFS, including the boundary node.
    private func match(
        defects: [Bool],
        adjacency: [[(node: Int, qubit: Int)]],
        boundaryNode: Int,
        qubitCount: Int
    ) -> [Bool] {
        var correction = [Bool](repeating: false, count: qubitCount)
        var pending = defects.indices.filter { defects[$0] }

        while let start = pending.first {
            var visited: [Int: (previous: Int, qubit: Int)] = [start: (start, -1)]
            var queue = [start]
            var cursor = 0
            var target: Int?

            while cursor < queue.count, target == nil {
                let node = queue[cursor]
                cursor += 1
                for (next, qubit) in adjacency[node] where visited[next] == nil {
                    visited[next] = (node, qubit)
                    if next == boundaryNode || pending.contains(next) {
                        target = next
                        break
                    }
                    queue.append(next)
                }
            }

            guard let found = target else { break }

            var node = found
            while node != start {
                let (previous, qubit) = visited[node]!
                if qubit >= 0 {
                    correction[qubit].toggle()
                }
                node = previous
            }

            // Sorted removal keeps matching deterministic across runs.
            pending.removeAll { $0 == start }
            if found != boundaryNode {
                pending.removeAll { $0 == found }
            }
        }

        return correction
    }
}

/// One snapshot of a CSS error-correction round, ready for visualization.
public struct CSSRound: Sendable {
    public let xErrors: [Bool]
    public let zErrors: [Bool]
    public let correctionX: [Bool]
    public let correctionZ: [Bool]
    public let residualX: [Bool]
    public let residualZ: [Bool]
    /// Violated X checks (caused by Z errors).
    public let xCheckSyndromes: [Bool]
    /// Violated Z checks (caused by X errors).
    public let zCheckSyndromes: [Bool]
    public let logicalFlips: LogicalFlips

    public var xErrorQubits: [Int] { xErrors.indices.filter { xErrors[$0] } }
    public var zErrorQubits: [Int] { zErrors.indices.filter { zErrors[$0] } }
    public var correctionXQubits: [Int] { correctionX.indices.filter { correctionX[$0] } }
    public var correctionZQubits: [Int] { correctionZ.indices.filter { correctionZ[$0] } }
    public var residualXQubits: [Int] { residualX.indices.filter { residualX[$0] } }
    public var residualZQubits: [Int] { residualZ.indices.filter { residualZ[$0] } }
    public var violatedXChecks: [Int] { xCheckSyndromes.indices.filter { xCheckSyndromes[$0] } }
    public var violatedZChecks: [Int] { zCheckSyndromes.indices.filter { zCheckSyndromes[$0] } }
}

/// Runs repeated error-correction rounds on any graphlike CSS code while
/// accumulating the logical Pauli frame.
public struct CSSErrorCorrection: Sendable {
    public let code: CSSCode
    private let decoder: CSSMatchDecoder
    public private(set) var logicalX: [Bool]
    public private(set) var logicalZ: [Bool]
    public private(set) var logicalFailures: Int

    public init(code: CSSCode) {
        self.code = code
        decoder = CSSMatchDecoder(code: code)
        logicalX = [Bool](repeating: false, count: code.logicalQubitCount)
        logicalZ = [Bool](repeating: false, count: code.logicalQubitCount)
        logicalFailures = 0
    }

    public mutating func reset() {
        logicalX = [Bool](repeating: false, count: code.logicalQubitCount)
        logicalZ = [Bool](repeating: false, count: code.logicalQubitCount)
        logicalFailures = 0
    }

    public mutating func process(xErrors: [Bool], zErrors: [Bool]) -> CSSRound {
        precondition(xErrors.count == code.qubitCount && zErrors.count == code.qubitCount)

        let xCheckSyndromes = Self.syndromes(checks: code.xChecks, errors: zErrors)
        let zCheckSyndromes = Self.syndromes(checks: code.zChecks, errors: xErrors)

        let correctionX = decoder.correctX(xErrors: xErrors)
        let correctionZ = decoder.correctZ(zErrors: zErrors)

        let residualX = Self.xor(xErrors, correctionX)
        let residualZ = Self.xor(zErrors, correctionZ)

        var flips = LogicalFlips(
            x: [Bool](repeating: false, count: code.logicalQubitCount),
            z: [Bool](repeating: false, count: code.logicalQubitCount)
        )
        for index in 0..<code.logicalQubitCount {
            flips.x[index] = Self.parity(of: residualX, over: code.logicalZ[index])
            flips.z[index] = Self.parity(of: residualZ, over: code.logicalX[index])
        }

        for index in 0..<code.logicalQubitCount {
            logicalX[index] = logicalX[index] != flips.x[index]
            logicalZ[index] = logicalZ[index] != flips.z[index]
        }
        if !flips.isEmpty {
            logicalFailures += 1
        }

        return CSSRound(
            xErrors: xErrors,
            zErrors: zErrors,
            correctionX: correctionX,
            correctionZ: correctionZ,
            residualX: residualX,
            residualZ: residualZ,
            xCheckSyndromes: xCheckSyndromes,
            zCheckSyndromes: zCheckSyndromes,
            logicalFlips: flips
        )
    }

    public mutating func runRound(rate: Double, using rng: inout SeededGenerator) -> CSSRound {
        var xErrors = [Bool](repeating: false, count: code.qubitCount)
        var zErrors = [Bool](repeating: false, count: code.qubitCount)
        for qubit in 0..<code.qubitCount {
            if Double.random(in: 0..<1, using: &rng) < rate { xErrors[qubit].toggle() }
            if Double.random(in: 0..<1, using: &rng) < rate { zErrors[qubit].toggle() }
        }
        return process(xErrors: xErrors, zErrors: zErrors)
    }

    public static func logicalErrorRate(
        code: CSSCode,
        errorRate: Double,
        rounds: Int,
        seed: UInt64 = 1
    ) -> Double {
        var engine = CSSErrorCorrection(code: code)
        var rng = SeededGenerator(seed: seed)
        var failures = 0
        for _ in 0..<rounds {
            if !engine.runRound(rate: errorRate, using: &rng).logicalFlips.isEmpty {
                failures += 1
            }
        }
        return rounds > 0 ? Double(failures) / Double(rounds) : 0
    }

    // MARK: - Helpers

    private static func syndromes(checks: [[Int]], errors: [Bool]) -> [Bool] {
        checks.map { check in
            check.reduce(false) { $0 != errors[$1] }
        }
    }

    private static func xor(_ lhs: [Bool], _ rhs: [Bool]) -> [Bool] {
        zip(lhs, rhs).map { $0 != $1 }
    }

    private static func parity(of errors: [Bool], over qubits: [Int]) -> Bool {
        qubits.reduce(false) { $0 != errors[$1] }
    }
}
