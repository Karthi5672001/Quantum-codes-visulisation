/// Which Pauli error to inject on a qubit.
public enum PauliKind: Sendable {
    case x
    case z
}

/// Logical Pauli flips for the two logical qubits (index 0 = A, 1 = B).
public struct LogicalFlips: Equatable, Sendable {
    public var x: [Bool]
    public var z: [Bool]

    public var isEmpty: Bool { !x.contains(true) && !z.contains(true) }

    public static let none = LogicalFlips(x: [false, false], z: [false, false])
}

/// A snapshot of one error-correction round, ready for visualization.
public struct ToricRound: Sendable {
    public let xErrors: [Bool]
    public let zErrors: [Bool]
    public let correctionX: [Bool]
    public let correctionZ: [Bool]
    public let residualX: [Bool]
    public let residualZ: [Bool]
    public let vertexSyndromes: [Bool]
    public let faceSyndromes: [Bool]
    public let logicalFlips: LogicalFlips

    public var xErrorEdges: [Int] { xErrors.indices.filter { xErrors[$0] } }
    public var zErrorEdges: [Int] { zErrors.indices.filter { zErrors[$0] } }
    public var correctionXEdges: [Int] { correctionX.indices.filter { correctionX[$0] } }
    public var correctionZEdges: [Int] { correctionZ.indices.filter { correctionZ[$0] } }
    public var residualXEdges: [Int] { residualX.indices.filter { residualX[$0] } }
    public var residualZEdges: [Int] { residualZ.indices.filter { residualZ[$0] } }
    public var anyonVertices: [Int] { vertexSyndromes.indices.filter { vertexSyndromes[$0] } }
    public var anyonFaces: [Int] { faceSyndromes.indices.filter { faceSyndromes[$0] } }
}

/// The toric code with a simple matching decoder and an accumulated logical frame.
///
/// The physical register is tracked at the Pauli level (not as a statevector),
/// so it scales to hundreds of qubits.
public struct ToricCode: Sendable {
    public let lattice: ToricLattice
    public private(set) var logicalX: [Bool]
    public private(set) var logicalZ: [Bool]
    public private(set) var logicalFailures: Int

    public init(size: Int) {
        lattice = ToricLattice(size: size)
        logicalX = [false, false]
        logicalZ = [false, false]
        logicalFailures = 0
    }

    public mutating func reset() {
        logicalX = [false, false]
        logicalZ = [false, false]
        logicalFailures = 0
    }

    // MARK: - Rounds

    /// Injects independent X and Z errors on each qubit with probability
    /// `rate`, then decodes and corrects them.
    public mutating func runRound(rate: Double, using rng: inout SeededGenerator) -> ToricRound {
        var xErrors = [Bool](repeating: false, count: lattice.qubitCount)
        var zErrors = [Bool](repeating: false, count: lattice.qubitCount)
        for edge in 0..<lattice.qubitCount {
            if Double.random(in: 0..<1, using: &rng) < rate { xErrors[edge].toggle() }
            if Double.random(in: 0..<1, using: &rng) < rate { zErrors[edge].toggle() }
        }
        return process(xErrors: xErrors, zErrors: zErrors)
    }

    /// Decodes explicit errors, updates the logical frame, and returns the round.
    public mutating func process(xErrors: [Bool], zErrors: [Bool]) -> ToricRound {
        precondition(xErrors.count == lattice.qubitCount && zErrors.count == lattice.qubitCount)

        let vertexSyndromes = self.vertexSyndromes(zErrors: zErrors)
        let faceSyndromes = self.faceSyndromes(xErrors: xErrors)

        // Z errors create vertex defects, X errors create face defects.
        let correctionZ = UnionFindDecoder.decode(
            defects: vertexSyndromes,
            adjacency: Self.vertexMatchingGraph(lattice),
            boundaryNode: nil,
            qubitCount: lattice.qubitCount
        )
        let correctionX = UnionFindDecoder.decode(
            defects: faceSyndromes,
            adjacency: Self.faceMatchingGraph(lattice),
            boundaryNode: nil,
            qubitCount: lattice.qubitCount
        )

        let residualX = xor(xErrors, correctionX)
        let residualZ = xor(zErrors, correctionZ)

        var flips = LogicalFlips(x: [false, false], z: [false, false])
        for index in 0..<2 {
            flips.x[index] = parity(of: residualX, over: lattice.logicalZEdges(index))
            flips.z[index] = parity(of: residualZ, over: lattice.logicalXEdges(index))
        }

        for index in 0..<2 {
            logicalX[index] = logicalX[index] != flips.x[index]
            logicalZ[index] = logicalZ[index] != flips.z[index]
        }
        if !flips.isEmpty { logicalFailures += 1 }

        return ToricRound(
            xErrors: xErrors,
            zErrors: zErrors,
            correctionX: correctionX,
            correctionZ: correctionZ,
            residualX: residualX,
            residualZ: residualZ,
            vertexSyndromes: vertexSyndromes,
            faceSyndromes: faceSyndromes,
            logicalFlips: flips
        )
    }

    /// Fraction of rounds that produced a logical flip, over `rounds` trials.
    public static func logicalErrorRate(
        size: Int,
        errorRate: Double,
        rounds: Int,
        seed: UInt64 = 1
    ) -> Double {
        var code = ToricCode(size: size)
        var rng = SeededGenerator(seed: seed)
        var failures = 0
        for _ in 0..<rounds {
            if !code.runRound(rate: errorRate, using: &rng).logicalFlips.isEmpty {
                failures += 1
            }
        }
        return rounds > 0 ? Double(failures) / Double(rounds) : 0
    }

    /// One point of a threshold sweep: logical error rate for a lattice size
    /// at a given physical error rate.
    public struct ThresholdSample: Hashable, Sendable {
        public let size: Int
        public let errorRate: Double
        public let logicalErrorRate: Double
    }

    /// Samples the logical error rate across lattice sizes and error rates.
    ///
    /// Plotting the result shows the threshold: below it, larger codes
    /// suppress errors; above it, larger codes fail more often.
    public static func thresholdSweep(
        sizes: [Int],
        errorRates: [Double],
        rounds: Int,
        seed: UInt64 = 1
    ) -> [ThresholdSample] {
        var samples: [ThresholdSample] = []
        for (sizeIndex, size) in sizes.enumerated() {
            for (rateIndex, rate) in errorRates.enumerated() {
                let logical = logicalErrorRate(
                    size: size,
                    errorRate: rate,
                    rounds: rounds,
                    seed: seed &+ UInt64(sizeIndex &* 1_000 &+ rateIndex)
                )
                samples.append(ThresholdSample(size: size, errorRate: rate, logicalErrorRate: logical))
            }
        }
        return samples
    }

    /// Threshold sweep for phenomenological noise: data errors plus faulty
    /// measurements, with `L` rounds per experiment.
    public static func phenomenologicalThresholdSweep(
        sizes: [Int],
        errorRates: [Double],
        trials: Int,
        seed: UInt64 = 1
    ) -> [ThresholdSample] {
        var samples: [ThresholdSample] = []
        for (sizeIndex, size) in sizes.enumerated() {
            for (rateIndex, rate) in errorRates.enumerated() {
                let logical = phenomenologicalLogicalErrorRate(
                    size: size,
                    dataErrorRate: rate,
                    measurementErrorRate: rate,
                    rounds: max(size, 3),
                    trials: trials,
                    seed: seed &+ UInt64(sizeIndex &* 1_000 &+ rateIndex)
                )
                samples.append(ThresholdSample(size: size, errorRate: rate, logicalErrorRate: logical))
            }
        }
        return samples
    }

    // MARK: - Syndromes

    public func vertexSyndromes(zErrors: [Bool]) -> [Bool] {
        (0..<lattice.vertexCount).map { vertex in
            lattice.vertexEdges(vertex).reduce(false) { $0 != zErrors[$1] }
        }
    }

    public func faceSyndromes(xErrors: [Bool]) -> [Bool] {
        (0..<lattice.faceCount).map { face in
            lattice.faceEdges(face).reduce(false) { $0 != xErrors[$1] }
        }
    }

    // MARK: - Decoder graphs

    /// Matching graph for vertex defects: vertices are nodes, qubits are edges.
    static func vertexMatchingGraph(_ lattice: ToricLattice) -> [[(node: Int, qubit: Int)]] {
        (0..<lattice.vertexCount).map { vertex in
            lattice.vertexEdges(vertex).map { edge in
                let (a, b) = lattice.edgeVertices(edge)
                return (node: a == vertex ? b : a, qubit: edge)
            }
        }
    }

    /// Matching graph for face defects: faces are nodes, qubits are edges.
    static func faceMatchingGraph(_ lattice: ToricLattice) -> [[(node: Int, qubit: Int)]] {
        (0..<lattice.faceCount).map { face in
            lattice.faceEdges(face).map { edge in
                let (a, b) = lattice.edgeFaces(edge)
                return (node: a == face ? b : a, qubit: edge)
            }
        }
    }

    // MARK: - Helpers

    private func xor(_ lhs: [Bool], _ rhs: [Bool]) -> [Bool] {
        zip(lhs, rhs).map { $0 != $1 }
    }

    private func parity(of errors: [Bool], over edges: [Int]) -> Bool {
        edges.reduce(false) { $0 != errors[$1] }
    }
}
