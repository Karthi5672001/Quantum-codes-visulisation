import Foundation

/// One edge of a detector error model: a pair of detectors that a fault can
/// flip together, with the fault probability and the data error it implies
/// (as a set of qubits).
public struct DetectorEdge: Sendable {
    public var detectorA: Int
    public var detectorB: Int
    public var probability: Double
    public var dataError: [Bool]

    public init(detectorA: Int, detectorB: Int, probability: Double, dataError: [Bool]) {
        self.detectorA = detectorA
        self.detectorB = detectorB
        self.probability = probability
        self.dataError = dataError
    }
}

/// A detector error model (DEM) for a space-time decoding problem.
///
/// Each edge represents a likely fault connecting two detectors, weighted by
/// its probability. Decoding matches the observed detectors over these edges
/// and returns the combined data-error correction.
public struct DetectorErrorModel: Sendable {
    public let detectorCount: Int
    public let qubitCount: Int
    public let edges: [DetectorEdge]
    public let adjacency: [[(node: Int, qubit: Int)]]
    public let weights: [Double]

    init(detectorCount: Int, qubitCount: Int, edges: [DetectorEdge]) {
        self.detectorCount = detectorCount
        self.qubitCount = qubitCount
        self.edges = edges

        var adjacency = [[(node: Int, qubit: Int)]](repeating: [], count: detectorCount)
        for (index, edge) in edges.enumerated() {
            adjacency[edge.detectorA].append((edge.detectorB, index))
            adjacency[edge.detectorB].append((edge.detectorA, index))
        }
        self.adjacency = adjacency
        weights = edges.map { edge in
            let probability = min(max(edge.probability, 1e-12), 0.499)
            return -log(probability)
        }
    }

    /// Most likely data-error correction for a detector pattern.
    public func correction(for detectors: [Bool]) -> [Bool] {
        let matched = UnionFindDecoder.decode(
            defects: detectors,
            adjacency: adjacency,
            boundaryNode: nil,
            qubitCount: edges.count,
            weights: weights
        )

        var correction = [Bool](repeating: false, count: qubitCount)
        for (index, present) in matched.enumerated() where present {
            let dataError = edges[index].dataError
            for qubit in 0..<qubitCount {
                correction[qubit] = correction[qubit] != dataError[qubit]
            }
        }
        return correction
    }
}

extension ToricCode {
    /// One gate of a syndrome-extraction round.
    enum RoundGate {
        case h(Int)
        case cnot(control: Int, target: Int)
        case reset(Int)
        case measure(ancilla: Int, isVertex: Bool)
    }

    /// The extraction circuit for one round: X checks use ancilla |+> with
    /// CNOT(ancilla -> data); Z checks use ancilla |0> with CNOT(data -> ancilla).
    static func roundCircuit(_ lattice: ToricLattice) -> [RoundGate] {
        let dataCount = lattice.qubitCount
        let vertexCount = lattice.vertexCount
        let faceCount = lattice.faceCount
        let vertexAncilla = dataCount
        let faceAncilla = dataCount + vertexCount

        var gates: [RoundGate] = []
        for ancilla in vertexAncilla..<(dataCount + vertexCount + faceCount) {
            gates.append(.reset(ancilla))
        }
        for vertex in 0..<vertexCount {
            let ancilla = vertexAncilla + vertex
            gates.append(.h(ancilla))
            for edge in lattice.vertexEdges(vertex) {
                gates.append(.cnot(control: ancilla, target: edge))
            }
            gates.append(.h(ancilla))
        }
        for face in 0..<faceCount {
            let ancilla = faceAncilla + face
            for edge in lattice.faceEdges(face) {
                gates.append(.cnot(control: edge, target: ancilla))
            }
        }
        for vertex in 0..<vertexCount {
            gates.append(.measure(ancilla: vertexAncilla + vertex, isVertex: true))
        }
        for face in 0..<faceCount {
            gates.append(.measure(ancilla: faceAncilla + face, isVertex: false))
        }
        return gates
    }

    /// Builds the detector error model for repeated rounds of the extraction
    /// circuit. `zSector` selects Z errors (vertex checks) or X errors (face
    /// checks).
    static func detectorErrorModel(
        lattice: ToricLattice,
        rounds: Int,
        errorRate: Double,
        zSector: Bool
    ) -> DetectorErrorModel {
        let circuit = roundCircuit(lattice)
        let checkCount = zSector ? lattice.vertexCount : lattice.faceCount
        let detectorCount = checkCount * (rounds + 1)

        struct EdgeKey: Hashable {
            var a: Int
            var b: Int
        }
        var accumulated: [EdgeKey: (probability: Double, qubit: Int?)] = [:]

        func accumulate(a: Int, b: Int, qubit: Int?, probability: Double) {
            let key = EdgeKey(a: min(a, b), b: max(a, b))
            var current = accumulated[key] ?? (0, nil)
            if let qubit, current.qubit == nil {
                current.qubit = qubit
            }
            current.probability += probability
            accumulated[key] = current
        }

        for fault in enumerateFaults(lattice: lattice, circuit: circuit, errorRate: errorRate) {
            let dataQubits = (0..<lattice.qubitCount).filter {
                zSector ? fault.dataZ[$0] : fault.dataX[$0]
            }
            let flippedChecks = zSector
                ? (0..<lattice.vertexCount).filter { fault.vertexFlips[$0] }
                : (0..<lattice.faceCount).filter { fault.faceFlips[$0] }

            for round in 0..<rounds {
                for qubit in dataQubits {
                    let (first, second) = zSector
                        ? lattice.edgeVertices(qubit)
                        : lattice.edgeFaces(qubit)
                    accumulate(
                        a: round * checkCount + first,
                        b: round * checkCount + second,
                        qubit: qubit,
                        probability: fault.probability
                    )
                }
                for check in flippedChecks {
                    accumulate(
                        a: round * checkCount + check,
                        b: (round + 1) * checkCount + check,
                        qubit: nil,
                        probability: fault.probability
                    )
                }
            }
        }

        let edges = accumulated
            .sorted { ($0.key.a, $0.key.b) < ($1.key.a, $1.key.b) }
            .map { key, value in
                var dataError = [Bool](repeating: false, count: lattice.qubitCount)
                if let qubit = value.qubit {
                    dataError[qubit] = true
                }
                return DetectorEdge(
                    detectorA: key.a,
                    detectorB: key.b,
                    probability: value.probability,
                    dataError: dataError
                )
            }

        return DetectorErrorModel(
            detectorCount: detectorCount,
            qubitCount: lattice.qubitCount,
            edges: edges
        )
    }

    /// Builds the mechanism-level detector error model used by belief
    /// matching: one mechanism per distinct (detector pattern, data error)
    /// pair a single fault can produce in any round, with the pattern
    /// decomposed into graphlike components.
    public static func mechanismDetectorErrorModel(
        lattice: ToricLattice,
        rounds: Int,
        errorRate: Double,
        zSector: Bool
    ) -> MechanismDetectorErrorModel {
        let circuit = roundCircuit(lattice)
        let checkCount = zSector ? lattice.vertexCount : lattice.faceCount
        let detectorCount = checkCount * (rounds + 1)
        let qubitCount = lattice.qubitCount

        struct MechanismKey: Hashable {
            var detectors: [Int]
            var dataWords: [UInt64]
        }
        func words(_ bits: [Bool]) -> [UInt64] {
            var result = [UInt64](repeating: 0, count: (bits.count + 63) / 64)
            for (index, bit) in bits.enumerated() where bit {
                result[index >> 6] |= UInt64(1) << UInt64(index & 63)
            }
            return result
        }

        var accumulated: [MechanismKey: (probability: Double, decomposition: [MechanismEdge])] = [:]

        for fault in enumerateFaults(lattice: lattice, circuit: circuit, errorRate: errorRate) {
            let dataQubits = (0..<qubitCount).filter {
                zSector ? fault.dataZ[$0] : fault.dataX[$0]
            }
            let flippedChecks = zSector
                ? (0..<lattice.vertexCount).filter { fault.vertexFlips[$0] }
                : (0..<lattice.faceCount).filter { fault.faceFlips[$0] }
            guard !dataQubits.isEmpty || !flippedChecks.isEmpty else { continue }

            for round in 0..<rounds {
                var components: [MechanismEdge] = []
                for qubit in dataQubits {
                    let (first, second) = zSector
                        ? lattice.edgeVertices(qubit)
                        : lattice.edgeFaces(qubit)
                    var dataError = [Bool](repeating: false, count: qubitCount)
                    dataError[qubit] = true
                    let a = round * checkCount + first
                    let b = round * checkCount + second
                    components.append(MechanismEdge(detectors: [min(a, b), max(a, b)], dataError: dataError))
                }
                for check in flippedChecks {
                    components.append(MechanismEdge(
                        detectors: [round * checkCount + check, (round + 1) * checkCount + check],
                        dataError: [Bool](repeating: false, count: qubitCount)
                    ))
                }

                let decomposition = decompose(components: components)
                var detectorParity = [Bool](repeating: false, count: detectorCount)
                for component in decomposition {
                    for detector in component.detectors {
                        detectorParity[detector].toggle()
                    }
                }
                let detectors = detectorParity.indices.filter { detectorParity[$0] }
                guard !detectors.isEmpty else { continue }

                var dataError = [Bool](repeating: false, count: qubitCount)
                for qubit in dataQubits { dataError[qubit] = true }

                let key = MechanismKey(detectors: detectors, dataWords: words(dataError))
                if var current = accumulated[key] {
                    // Independent mechanisms with the same effect combine by XOR convolution.
                    current.probability = current.probability * (1 - fault.probability)
                        + fault.probability * (1 - current.probability)
                    accumulated[key] = current
                } else {
                    accumulated[key] = (fault.probability, decomposition)
                }
            }
        }

        let mechanisms = accumulated
            .sorted { lhs, rhs in
                if lhs.key.detectors != rhs.key.detectors {
                    return lhs.key.detectors.lexicographicallyPrecedes(rhs.key.detectors)
                }
                return lhs.key.dataWords.lexicographicallyPrecedes(rhs.key.dataWords)
            }
            .map { key, value in
                var dataError = [Bool](repeating: false, count: qubitCount)
                for qubit in 0..<qubitCount
                where key.dataWords[qubit >> 6] & (UInt64(1) << UInt64(qubit & 63)) != 0 {
                    dataError[qubit] = true
                }
                return DetectorMechanism(
                    detectors: key.detectors,
                    probability: value.probability,
                    dataError: dataError,
                    decomposition: value.decomposition
                )
            }

        return MechanismDetectorErrorModel(
            detectorCount: detectorCount,
            qubitCount: qubitCount,
            mechanisms: mechanisms
        )
    }

    /// XOR-merges components that share a detector until all remaining
    /// components are detector-disjoint pairs or singletons. The XOR of the
    /// merged components' detector sets is the XOR of the originals.
    private static func decompose(components: [MechanismEdge]) -> [MechanismEdge] {
        var components = components.filter { !$0.detectors.isEmpty }
        var searching = true
        while searching {
            searching = false
            var firstSeen: [Int: Int] = [:]
            mergeLoop: for (j, component) in components.enumerated() {
                for detector in component.detectors {
                    guard let i = firstSeen[detector] else {
                        firstSeen[detector] = j
                        continue
                    }
                    var mergedDetectors = Set(components[i].detectors)
                    for other in components[j].detectors {
                        if !mergedDetectors.insert(other).inserted {
                            mergedDetectors.remove(other)
                        }
                    }
                    var mergedData = components[i].dataError
                    for qubit in 0..<mergedData.count where components[j].dataError[qubit] {
                        mergedData[qubit].toggle()
                    }
                    var rest: [MechanismEdge] = []
                    for (k, candidate) in components.enumerated() where k != i && k != j {
                        rest.append(candidate)
                    }
                    if !mergedDetectors.isEmpty {
                        rest.append(MechanismEdge(detectors: mergedDetectors.sorted(), dataError: mergedData))
                    }
                    components = rest
                    searching = true
                    break mergeLoop
                }
            }
        }
        return components
    }

    // MARK: Fault enumeration

    private struct Fault {
        var dataX: [Bool]
        var dataZ: [Bool]
        var vertexFlips: [Bool]
        var faceFlips: [Bool]
        var probability: Double
    }

    private static func enumerateFaults(
        lattice: ToricLattice,
        circuit: [RoundGate],
        errorRate: Double
    ) -> [Fault] {
        var faults: [Fault] = []

        for (index, gate) in circuit.enumerated() {
            switch gate {
            case .h(let qubit):
                for pauli in 1..<4 {
                    faults.append(runFault(
                        lattice: lattice,
                        circuit: circuit,
                        after: index,
                        paulis: [(qubit, pauli)],
                        probability: errorRate / 3
                    ))
                }
            case .cnot(let control, let target):
                for first in 0..<4 {
                    for second in 0..<4 where !(first == 0 && second == 0) {
                        faults.append(runFault(
                            lattice: lattice,
                            circuit: circuit,
                            after: index,
                            paulis: [(control, first), (target, second)],
                            probability: errorRate / 15
                        ))
                    }
                }
            case .reset(let ancilla):
                for pauli in 1..<4 {
                    faults.append(runFault(
                        lattice: lattice,
                        circuit: circuit,
                        after: index,
                        paulis: [(ancilla, pauli)],
                        probability: errorRate / 3
                    ))
                }
            case .measure(let ancilla, let isVertex):
                var fault = Fault(
                    dataX: [Bool](repeating: false, count: lattice.qubitCount),
                    dataZ: [Bool](repeating: false, count: lattice.qubitCount),
                    vertexFlips: [Bool](repeating: false, count: lattice.vertexCount),
                    faceFlips: [Bool](repeating: false, count: lattice.faceCount),
                    probability: errorRate
                )
                if isVertex {
                    fault.vertexFlips[ancilla - lattice.qubitCount] = true
                } else {
                    fault.faceFlips[ancilla - lattice.qubitCount - lattice.vertexCount] = true
                }
                faults.append(fault)
            }
        }

        return faults
    }

    private static func runFault(
        lattice: ToricLattice,
        circuit: [RoundGate],
        after index: Int,
        paulis: [(qubit: Int, pauli: Int)],
        probability: Double
    ) -> Fault {
        let dataCount = lattice.qubitCount
        let vertexCount = lattice.vertexCount
        let faceCount = lattice.faceCount
        let circuitQubitCount = dataCount + vertexCount + faceCount

        var frame = PauliFrame(qubitCount: circuitQubitCount)
        for (qubit, pauli) in paulis {
            apply(pauli: pauli, to: qubit, frame: &frame)
        }

        var vertexFlips = [Bool](repeating: false, count: vertexCount)
        var faceFlips = [Bool](repeating: false, count: faceCount)

        for gateIndex in (index + 1)..<circuit.count {
            switch circuit[gateIndex] {
            case .h(let qubit):
                frame.applyH(qubit)
            case .cnot(let control, let target):
                frame.applyCNOT(control: control, target: target)
            case .reset(let ancilla):
                frame.clear(ancilla)
            case .measure(let ancilla, let isVertex):
                if frame.x[ancilla] {
                    if isVertex {
                        vertexFlips[ancilla - dataCount] = true
                    } else {
                        faceFlips[ancilla - dataCount - vertexCount] = true
                    }
                }
                frame.clear(ancilla)
            }
        }

        return Fault(
            dataX: Array(frame.x[0..<dataCount]),
            dataZ: Array(frame.z[0..<dataCount]),
            vertexFlips: vertexFlips,
            faceFlips: faceFlips,
            probability: probability
        )
    }
}
