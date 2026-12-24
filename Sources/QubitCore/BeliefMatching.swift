import Foundation

/// One graphlike component of a mechanism's detector pattern: a pair of
/// detectors (or a single detector, matched to the boundary) plus the data
/// error that component implies. The XOR of a mechanism's components is the
/// mechanism's full detector pattern.
public struct MechanismEdge: Sendable {
    public var detectors: [Int]
    public var dataError: [Bool]

    public init(detectors: [Int], dataError: [Bool]) {
        self.detectors = detectors
        self.dataError = dataError
    }
}

/// One error mechanism of a detector error model: a set of detectors it flips
/// together (a hyperedge when set size is not 2), its prior probability, the
/// data error it implies, and a decomposition into graphlike components.
public struct DetectorMechanism: Sendable {
    public var detectors: [Int]
    public var probability: Double
    public var dataError: [Bool]
    public var decomposition: [MechanismEdge]

    public init(
        detectors: [Int],
        probability: Double,
        dataError: [Bool],
        decomposition: [MechanismEdge]
    ) {
        self.detectors = detectors
        self.probability = probability
        self.dataError = dataError
        self.decomposition = decomposition
    }
}

/// The result of belief propagation on a mechanism detector error model.
public struct BeliefPropagationResult: Sendable {
    /// Hard decisions (posterior LLR < 0 means the mechanism probably fired).
    public var decision: [Bool]
    /// Posterior probability of each mechanism having fired.
    public var marginals: [Double]
    /// Whether the hard decisions reproduce the observed syndrome exactly.
    public var converged: Bool
}

/// A detector error model at the level of mechanisms (hyperedges), decoded
/// with belief matching (Higgott & Gidney, PRX 13, 031007 (2023)):
///
/// 1. Run sum-product belief propagation on the mechanism-detector factor
///    graph, conditioned on the observed syndrome.
/// 2. If the BP hard decisions satisfy the syndrome, use them directly.
/// 3. Otherwise build a matching graph whose edges are the mechanisms'
///    decomposed components, with each edge's probability taken as the sum
///    of the BP marginals of the mechanisms containing it, decode by
///    matching, and map the matched edges back to a data-error correction.
///
/// Step 1 is what makes this outperform plain matching under circuit noise:
/// a hook fault that flips several detectors at once is one mechanism with
/// one prior, so BP can assign it coherently instead of matching its
/// detector pairs independently.
public struct MechanismDetectorErrorModel: Sendable {
    public let detectorCount: Int
    public let qubitCount: Int
    public let mechanisms: [DetectorMechanism]
    /// Unique decomposed components across all mechanisms.
    public let edges: [MechanismEdge]

    private let mechanismEdges: [[Int]] // per mechanism: indices into `edges`
    private let matchingAdjacency: [[(node: Int, qubit: Int)]]
    private let mechanismFactorEdges: [[Int]] // per mechanism: factor-edge indices
    private let detectorFactorEdges: [[Int]] // per detector: factor-edge indices
    private let factorMechanism: [Int]
    private let priorLLRs: [Double]

    public init(detectorCount: Int, qubitCount: Int, mechanisms: [DetectorMechanism]) {
        self.detectorCount = detectorCount
        self.qubitCount = qubitCount
        self.mechanisms = mechanisms

        struct EdgeKey: Hashable {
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

        var uniqueEdges: [MechanismEdge] = []
        var edgeIndexByKey: [EdgeKey: Int] = [:]
        var resolvedMechanismEdges: [[Int]] = []
        resolvedMechanismEdges.reserveCapacity(mechanisms.count)

        for mechanism in mechanisms {
            var indices: [Int] = []
            var seen = Set<Int>()
            for component in mechanism.decomposition where !component.detectors.isEmpty {
                let key = EdgeKey(detectors: component.detectors, dataWords: words(component.dataError))
                let index: Int
                if let existing = edgeIndexByKey[key] {
                    index = existing
                } else {
                    index = uniqueEdges.count
                    edgeIndexByKey[key] = index
                    uniqueEdges.append(component)
                }
                if seen.insert(index).inserted {
                    indices.append(index)
                }
            }
            resolvedMechanismEdges.append(indices)
        }
        edges = uniqueEdges
        mechanismEdges = resolvedMechanismEdges

        let boundary = detectorCount
        var adjacency = [[(node: Int, qubit: Int)]](repeating: [], count: detectorCount)
        for (index, edge) in uniqueEdges.enumerated() {
            if edge.detectors.count == 2 {
                adjacency[edge.detectors[0]].append((edge.detectors[1], index))
                adjacency[edge.detectors[1]].append((edge.detectors[0], index))
            } else if edge.detectors.count == 1 {
                adjacency[edge.detectors[0]].append((boundary, index))
            }
        }
        matchingAdjacency = adjacency

        var factorMechanism: [Int] = []
        var mechFactorEdges = [[Int]](repeating: [], count: mechanisms.count)
        var detFactorEdges = [[Int]](repeating: [], count: detectorCount)
        for (mechanismIndex, mechanism) in mechanisms.enumerated() {
            for detector in mechanism.detectors.sorted() where detector < detectorCount {
                let factorIndex = factorMechanism.count
                factorMechanism.append(mechanismIndex)
                mechFactorEdges[mechanismIndex].append(factorIndex)
                detFactorEdges[detector].append(factorIndex)
            }
        }
        self.factorMechanism = factorMechanism
        mechanismFactorEdges = mechFactorEdges
        detectorFactorEdges = detFactorEdges

        priorLLRs = mechanisms.map { mechanism in
            let p = min(max(mechanism.probability, 1e-12), 1 - 1e-12)
            return min(max(log((1 - p) / p), -50), 50)
        }
    }

    /// Sum-product belief propagation conditioned on `syndrome`, with the
    /// flooding schedule. Runs until the hard decisions reproduce the
    /// syndrome or `maxIterations` message updates have been performed.
    public func beliefPropagation(
        for syndrome: [Bool],
        maxIterations: Int = 20
    ) -> BeliefPropagationResult {
        let factorCount = factorMechanism.count
        var varToCheck = [Double](repeating: 0, count: factorCount)
        var checkToVar = [Double](repeating: 0, count: factorCount)
        for index in 0..<factorCount {
            varToCheck[index] = priorLLRs[factorMechanism[index]]
        }

        func posteriorLLRs() -> [Double] {
            var posterior = priorLLRs
            for index in 0..<factorCount {
                posterior[factorMechanism[index]] += checkToVar[index]
            }
            return posterior
        }

        func satisfiesSyndrome(_ decision: [Bool]) -> Bool {
            for detector in 0..<detectorCount {
                var parity = false
                for factorIndex in detectorFactorEdges[detector] {
                    parity = parity != decision[factorMechanism[factorIndex]]
                }
                if parity != syndrome[detector] { return false }
            }
            return true
        }

        var posterior = priorLLRs
        var decision = [Bool](repeating: false, count: mechanisms.count)
        var converged = false

        for iteration in 0...maxIterations {
            posterior = posteriorLLRs()
            decision = posterior.map { $0 < 0 }
            if satisfiesSyndrome(decision) {
                converged = true
                break
            }
            if iteration == maxIterations { break }

            // Variable-to-check: posterior minus the incoming check message.
            for index in 0..<factorCount {
                let message = posterior[factorMechanism[index]] - checkToVar[index]
                varToCheck[index] = min(max(message, -50), 50)
            }

            // Check-to-variable (sum-product): for each detector, the message
            // to a mechanism combines the other mechanisms' messages through
            // prod tanh(L/2), with the syndrome contributing the sign.
            for detector in 0..<detectorCount {
                let edges = detectorFactorEdges[detector]
                guard !edges.isEmpty else { continue }
                let degree = edges.count
                var prefix = [Double](repeating: 1, count: degree)
                var suffix = [Double](repeating: 1, count: degree)
                for position in 0..<degree {
                    let value = tanh(0.5 * varToCheck[edges[position]])
                    let clamped = min(max(value, -(1 - 1e-12)), 1 - 1e-12)
                    prefix[position] = clamped * (position > 0 ? prefix[position - 1] : 1)
                }
                for position in stride(from: degree - 1, through: 0, by: -1) {
                    let value = tanh(0.5 * varToCheck[edges[position]])
                    let clamped = min(max(value, -(1 - 1e-12)), 1 - 1e-12)
                    suffix[position] = clamped * (position + 1 < degree ? suffix[position + 1] : 1)
                }
                let sign: Double = syndrome[detector] ? -1 : 1
                for position in 0..<degree {
                    let others = (position > 0 ? prefix[position - 1] : 1)
                        * (position + 1 < degree ? suffix[position + 1] : 1)
                    let clamped = min(max(others, -(1 - 1e-12)), 1 - 1e-12)
                    let atanh = 0.5 * log((1 + clamped) / (1 - clamped))
                    let message = sign * 2 * atanh
                    checkToVar[edges[position]] = min(max(message, -50), 50)
                }
            }
        }

        let marginals = posterior.map { llr -> Double in
            // Probability the mechanism fired: 1 / (1 + exp(LLR)).
            if llr >= 0 {
                let expValue = exp(-llr)
                return expValue / (1 + expValue)
            } else {
                let expValue = exp(llr)
                return 1 / (1 + expValue)
            }
        }
        return BeliefPropagationResult(decision: decision, marginals: marginals, converged: converged)
    }

    /// Most likely data-error correction for a detector pattern, decoded by
    /// belief matching.
    public func correction(for syndrome: [Bool], maxBPIterations: Int = 20) -> [Bool] {
        let result = beliefPropagation(for: syndrome, maxIterations: maxBPIterations)

        var correction = [Bool](repeating: false, count: qubitCount)
        if result.converged {
            for (index, present) in result.decision.enumerated() where present {
                let dataError = mechanisms[index].dataError
                for qubit in 0..<qubitCount where dataError[qubit] {
                    correction[qubit].toggle()
                }
            }
            return correction
        }

        // Edge probabilities are the summed marginals of the mechanisms
        // whose decomposition contains the edge.
        var edgeProbabilities = [Double](repeating: 0, count: edges.count)
        for mechanismIndex in 0..<mechanisms.count {
            let marginal = result.marginals[mechanismIndex]
            guard marginal > 0 else { continue }
            for edgeIndex in mechanismEdges[mechanismIndex] {
                edgeProbabilities[edgeIndex] += marginal
            }
        }
        let weights = edgeProbabilities.map { probability in
            -log(min(max(probability, 1e-12), 1 - 1e-12))
        }

        let matched = UnionFindDecoder.decode(
            defects: syndrome,
            adjacency: matchingAdjacency,
            boundaryNode: detectorCount,
            qubitCount: edges.count,
            weights: weights
        )
        for (index, present) in matched.enumerated() where present {
            let dataError = edges[index].dataError
            for qubit in 0..<qubitCount where dataError[qubit] {
                correction[qubit].toggle()
            }
        }
        return correction
    }
}
