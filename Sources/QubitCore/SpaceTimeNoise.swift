import Foundation

/// Decoder choice for circuit-level (space-time) experiments.
public enum CircuitLevelDecoder: Sendable {
    /// Match over the decomposed DEM graph with independent fault
    /// probabilities per edge.
    case independentMatching
    /// Belief matching: BP over the mechanism DEM, then matching with
    /// BP-updated edge weights. Accounts for correlated (hook) faults.
    case beliefMatching(maxIterations: Int)
}

extension ToricCode {
    // MARK: - Noise models

    /// Logical error probability of a multi-round experiment with data errors
    /// and faulty syndrome measurements (phenomenological noise).
    public static func phenomenologicalLogicalErrorRate(
        size: Int,
        dataErrorRate: Double,
        measurementErrorRate: Double,
        rounds: Int,
        trials: Int,
        seed: UInt64 = 1
    ) -> Double {
        let lattice = ToricLattice(size: size)
        var rng = SeededGenerator(seed: seed)
        var failures = 0

        for _ in 0..<trials {
            let xData = randomDataErrors(qubitCount: lattice.qubitCount, slices: rounds + 1, rate: dataErrorRate, rng: &rng)
            let zData = randomDataErrors(qubitCount: lattice.qubitCount, slices: rounds + 1, rate: dataErrorRate, rng: &rng)
            let vertexMeasurement = randomMeasurementErrors(checkCount: lattice.vertexCount, rounds: rounds, rate: measurementErrorRate, rng: &rng)
            let faceMeasurement = randomMeasurementErrors(checkCount: lattice.faceCount, rounds: rounds, rate: measurementErrorRate, rng: &rng)

            let xFailure = spaceTimeFailure(lattice: lattice, dataErrors: xData, measurementErrors: faceMeasurement, zSector: false)
            let zFailure = spaceTimeFailure(lattice: lattice, dataErrors: zData, measurementErrors: vertexMeasurement, zSector: true)
            if xFailure || zFailure {
                failures += 1
            }
        }
        return trials > 0 ? Double(failures) / Double(trials) : 0
    }

    /// Logical error probability per experiment for a full syndrome-extraction
    /// circuit with depolarizing faults on every gate, plus measurement and
    /// reset errors.
    ///
    /// Faults are propagated as a Pauli frame, and decoding uses a detector
    /// error model built from single-fault propagation. The default decoder
    /// is belief matching, which models correlated faults as mechanisms;
    /// `independentMatching` reproduces the older per-edge matching.
    public static func circuitLevelLogicalErrorRate(
        size: Int,
        gateErrorRate: Double,
        rounds: Int,
        trials: Int,
        seed: UInt64 = 1,
        decoder: CircuitLevelDecoder = .beliefMatching(maxIterations: 20)
    ) -> Double {
        let lattice = ToricLattice(size: size)
        let decodeX: ([Bool]) -> [Bool]
        let decodeZ: ([Bool]) -> [Bool]
        switch decoder {
        case .independentMatching:
            let xModel = detectorErrorModel(lattice: lattice, rounds: rounds, errorRate: gateErrorRate, zSector: false)
            let zModel = detectorErrorModel(lattice: lattice, rounds: rounds, errorRate: gateErrorRate, zSector: true)
            decodeX = { xModel.correction(for: $0) }
            decodeZ = { zModel.correction(for: $0) }
        case .beliefMatching(let maxIterations):
            let xModel = mechanismDetectorErrorModel(lattice: lattice, rounds: rounds, errorRate: gateErrorRate, zSector: false)
            let zModel = mechanismDetectorErrorModel(lattice: lattice, rounds: rounds, errorRate: gateErrorRate, zSector: true)
            decodeX = { xModel.correction(for: $0, maxBPIterations: maxIterations) }
            decodeZ = { zModel.correction(for: $0, maxBPIterations: maxIterations) }
        }
        var rng = SeededGenerator(seed: seed)
        var failures = 0

        for _ in 0..<trials {
            let simulation = simulateRounds(lattice: lattice, rounds: rounds, errorRate: gateErrorRate, rng: &rng)

            let (xDetectors, xTotal) = spaceTimeDetectors(
                lattice: lattice,
                dataErrors: simulation.dataX,
                measurementErrors: simulation.faceFlips,
                zSector: false
            )
            let xResidual = zip(xTotal, decodeX(xDetectors)).map { $0 != $1 }

            let (zDetectors, zTotal) = spaceTimeDetectors(
                lattice: lattice,
                dataErrors: simulation.dataZ,
                measurementErrors: simulation.vertexFlips,
                zSector: true
            )
            let zResidual = zip(zTotal, decodeZ(zDetectors)).map { $0 != $1 }

            if logicalFailure(lattice: lattice, residual: xResidual, zSector: false)
                || logicalFailure(lattice: lattice, residual: zResidual, zSector: true) {
                failures += 1
            }
        }
        return trials > 0 ? Double(failures) / Double(trials) : 0
    }

    /// Threshold sweep for circuit-level noise: full syndrome-extraction
    /// circuit with depolarizing gate faults, L rounds per experiment.
    public static func circuitLevelThresholdSweep(
        sizes: [Int],
        errorRates: [Double],
        trials: Int,
        seed: UInt64 = 1,
        decoder: CircuitLevelDecoder = .beliefMatching(maxIterations: 20)
    ) -> [ThresholdSample] {
        var samples: [ThresholdSample] = []
        for (sizeIndex, size) in sizes.enumerated() {
            for (rateIndex, rate) in errorRates.enumerated() {
                let logical = circuitLevelLogicalErrorRate(
                    size: size,
                    gateErrorRate: rate,
                    rounds: max(size, 3),
                    trials: trials,
                    seed: seed &+ UInt64(sizeIndex &* 1_000 &+ rateIndex),
                    decoder: decoder
                )
                samples.append(ThresholdSample(size: size, errorRate: rate, logicalErrorRate: logical))
            }
        }
        return samples
    }

    // MARK: - Space-time decoding

    /// Turns a per-round error history into space-time detectors.
    ///
    /// `dataErrors` has one entry per time slice (the last slice is the final
    /// perfect measurement); `measurementErrors` has one entry per noisy round.
    static func spaceTimeDetectors(
        lattice: ToricLattice,
        dataErrors: [[Bool]],
        measurementErrors: [[Bool]],
        zSector: Bool
    ) -> (detectors: [Bool], totalDataError: [Bool]) {
        let qubitCount = lattice.qubitCount
        let checkCount = zSector ? lattice.vertexCount : lattice.faceCount
        let rounds = measurementErrors.count
        let timeSlices = rounds + 1

        var cumulative = [Bool](repeating: false, count: qubitCount)
        var trueSyndromes = [[Bool]](
            repeating: [Bool](repeating: false, count: checkCount),
            count: timeSlices
        )
        for t in 0..<timeSlices {
            for qubit in 0..<qubitCount {
                cumulative[qubit] = cumulative[qubit] != dataErrors[t][qubit]
            }
            for check in 0..<checkCount {
                let edges = zSector ? lattice.vertexEdges(check) : lattice.faceEdges(check)
                trueSyndromes[t][check] = edges.reduce(false) { $0 != cumulative[$1] }
            }
        }

        var observed = trueSyndromes
        for t in 0..<rounds {
            for check in 0..<checkCount {
                observed[t][check] = observed[t][check] != measurementErrors[t][check]
            }
        }

        var detectors = [Bool](repeating: false, count: checkCount * timeSlices)
        var previous = [Bool](repeating: false, count: checkCount)
        for t in 0..<timeSlices {
            for check in 0..<checkCount {
                detectors[t * checkCount + check] = observed[t][check] != previous[check]
            }
            previous = observed[t]
        }

        return (detectors, cumulative)
    }

    /// Decodes one sector of a multi-round experiment with the unweighted
    /// space-time graph.
    private static func spaceTimeFailure(
        lattice: ToricLattice,
        dataErrors: [[Bool]],
        measurementErrors: [[Bool]],
        zSector: Bool
    ) -> Bool {
        let qubitCount = lattice.qubitCount
        let checkCount = zSector ? lattice.vertexCount : lattice.faceCount
        let rounds = measurementErrors.count
        let timeSlices = rounds + 1

        let (detectors, totalDataError) = spaceTimeDetectors(
            lattice: lattice,
            dataErrors: dataErrors,
            measurementErrors: measurementErrors,
            zSector: zSector
        )

        let spatialEdgeCount = timeSlices * qubitCount
        var adjacency = [[(node: Int, qubit: Int)]](repeating: [], count: checkCount * timeSlices)

        for t in 0..<rounds {
            for check in 0..<checkCount {
                let a = t * checkCount + check
                let b = (t + 1) * checkCount + check
                let edge = spatialEdgeCount + t * checkCount + check
                adjacency[a].append((b, edge))
                adjacency[b].append((a, edge))
            }
        }

        for t in 0..<timeSlices {
            for qubit in 0..<qubitCount {
                let (first, second) = zSector ? lattice.edgeVertices(qubit) : lattice.edgeFaces(qubit)
                let a = t * checkCount + first
                let b = t * checkCount + second
                let edge = t * qubitCount + qubit
                adjacency[a].append((b, edge))
                adjacency[b].append((a, edge))
            }
        }

        let totalEdges = spatialEdgeCount + rounds * checkCount
        let correction = UnionFindDecoder.decode(
            defects: detectors,
            adjacency: adjacency,
            boundaryNode: nil,
            qubitCount: totalEdges
        )

        var residual = totalDataError
        for t in 0..<timeSlices {
            for qubit in 0..<qubitCount {
                residual[qubit] = residual[qubit] != correction[t * qubitCount + qubit]
            }
        }

        return logicalFailure(lattice: lattice, residual: residual, zSector: zSector)
    }

    /// Whether a residual error contains a logical operator.
    static func logicalFailure(lattice: ToricLattice, residual: [Bool], zSector: Bool) -> Bool {
        let logicals = zSector
            ? [lattice.logicalXEdges(0), lattice.logicalXEdges(1)]
            : [lattice.logicalZEdges(0), lattice.logicalZEdges(1)]
        for logical in logicals where logical.reduce(false, { $0 != residual[$1] }) {
            return true
        }
        return false
    }

    // MARK: - Random error generation

    private static func randomDataErrors(
        qubitCount: Int,
        slices: Int,
        rate: Double,
        rng: inout SeededGenerator
    ) -> [[Bool]] {
        (0..<slices).map { _ in
            (0..<qubitCount).map { _ in Double.random(in: 0..<1, using: &rng) < rate }
        }
    }

    private static func randomMeasurementErrors(
        checkCount: Int,
        rounds: Int,
        rate: Double,
        rng: inout SeededGenerator
    ) -> [[Bool]] {
        (0..<rounds).map { _ in
            (0..<checkCount).map { _ in Double.random(in: 0..<1, using: &rng) < rate }
        }
    }

    // MARK: - Circuit-level simulation

    private struct CircuitRoundData {
        var dataX: [[Bool]]
        var dataZ: [[Bool]]
        var vertexFlips: [[Bool]]
        var faceFlips: [[Bool]]
    }

    /// A Pauli frame over the circuit's data and ancilla qubits.
    struct PauliFrame {
        var x: [Bool]
        var z: [Bool]

        init(qubitCount: Int) {
            x = [Bool](repeating: false, count: qubitCount)
            z = [Bool](repeating: false, count: qubitCount)
        }

        mutating func applyH(_ qubit: Int) {
            swap(&x[qubit], &z[qubit])
        }

        mutating func applyCNOT(control: Int, target: Int) {
            if x[control] { x[target].toggle() }
            if z[target] { z[control].toggle() }
        }

        mutating func clear(_ qubit: Int) {
            x[qubit] = false
            z[qubit] = false
        }
    }

    private static func simulateRounds(
        lattice: ToricLattice,
        rounds: Int,
        errorRate: Double,
        rng: inout SeededGenerator
    ) -> CircuitRoundData {
        let dataCount = lattice.qubitCount
        let vertexCount = lattice.vertexCount
        let faceCount = lattice.faceCount
        let vertexAncilla = dataCount
        let faceAncilla = dataCount + vertexCount
        let circuitQubitCount = dataCount + vertexCount + faceCount

        var frame = PauliFrame(qubitCount: circuitQubitCount)
        var snapshotsX: [[Bool]] = []
        var snapshotsZ: [[Bool]] = []
        var vertexFlips: [[Bool]] = []
        var faceFlips: [[Bool]] = []

        for _ in 0..<rounds {
            // Reset all ancillas, with reset faults.
            for qubit in vertexAncilla..<circuitQubitCount {
                frame.clear(qubit)
                injectSingleQubitFault(on: qubit, rate: errorRate, frame: &frame, rng: &rng)
            }

            // X-type checks: ancilla |+>, CNOT(ancilla -> data), H.
            for vertex in 0..<vertexCount {
                let ancilla = vertexAncilla + vertex
                frame.applyH(ancilla)
                injectSingleQubitFault(on: ancilla, rate: errorRate, frame: &frame, rng: &rng)
                for edge in lattice.vertexEdges(vertex) {
                    frame.applyCNOT(control: ancilla, target: edge)
                    injectTwoQubitFault(ancilla, edge, rate: errorRate, frame: &frame, rng: &rng)
                }
                frame.applyH(ancilla)
                injectSingleQubitFault(on: ancilla, rate: errorRate, frame: &frame, rng: &rng)
            }

            // Z-type checks: ancilla |0>, CNOT(data -> ancilla).
            for face in 0..<faceCount {
                let ancilla = faceAncilla + face
                for edge in lattice.faceEdges(face) {
                    frame.applyCNOT(control: edge, target: ancilla)
                    injectTwoQubitFault(edge, ancilla, rate: errorRate, frame: &frame, rng: &rng)
                }
            }

            // Measure every ancilla in Z.
            var vertexOutcomes = [Bool](repeating: false, count: vertexCount)
            for vertex in 0..<vertexCount {
                let ancilla = vertexAncilla + vertex
                var flip = frame.x[ancilla]
                if Double.random(in: 0..<1, using: &rng) < errorRate { flip.toggle() }
                vertexOutcomes[vertex] = flip
                frame.clear(ancilla)
            }

            var faceOutcomes = [Bool](repeating: false, count: faceCount)
            for face in 0..<faceCount {
                let ancilla = faceAncilla + face
                var flip = frame.x[ancilla]
                if Double.random(in: 0..<1, using: &rng) < errorRate { flip.toggle() }
                faceOutcomes[face] = flip
                frame.clear(ancilla)
            }

            snapshotsX.append(Array(frame.x[0..<dataCount]))
            snapshotsZ.append(Array(frame.z[0..<dataCount]))
            vertexFlips.append(vertexOutcomes)
            faceFlips.append(faceOutcomes)
        }

        // Per-slice data error increments; the final slice is empty because the
        // last measurement already saw the final frame.
        var dataX = [[Bool]](repeating: [Bool](repeating: false, count: dataCount), count: rounds + 1)
        var dataZ = [[Bool]](repeating: [Bool](repeating: false, count: dataCount), count: rounds + 1)
        var previousX = [Bool](repeating: false, count: dataCount)
        var previousZ = [Bool](repeating: false, count: dataCount)
        for t in 0..<rounds {
            dataX[t] = zip(snapshotsX[t], previousX).map { $0 != $1 }
            dataZ[t] = zip(snapshotsZ[t], previousZ).map { $0 != $1 }
            previousX = snapshotsX[t]
            previousZ = snapshotsZ[t]
        }

        return CircuitRoundData(
            dataX: dataX,
            dataZ: dataZ,
            vertexFlips: vertexFlips,
            faceFlips: faceFlips
        )
    }

    private static func injectSingleQubitFault(
        on qubit: Int,
        rate: Double,
        frame: inout PauliFrame,
        rng: inout SeededGenerator
    ) {
        guard Double.random(in: 0..<1, using: &rng) < rate else { return }
        applyRandomPauli(to: qubit, frame: &frame, rng: &rng)
    }

    private static func injectTwoQubitFault(
        _ first: Int,
        _ second: Int,
        rate: Double,
        frame: inout PauliFrame,
        rng: inout SeededGenerator
    ) {
        guard Double.random(in: 0..<1, using: &rng) < rate else { return }
        var firstPauli = Int.random(in: 0..<4, using: &rng)
        let secondPauli = Int.random(in: 0..<4, using: &rng)
        if firstPauli == 0 && secondPauli == 0 {
            firstPauli = 1
        }
        apply(pauli: firstPauli, to: first, frame: &frame)
        apply(pauli: secondPauli, to: second, frame: &frame)
    }

    private static func applyRandomPauli(
        to qubit: Int,
        frame: inout PauliFrame,
        rng: inout SeededGenerator
    ) {
        apply(pauli: Int.random(in: 1..<4, using: &rng), to: qubit, frame: &frame)
    }

    /// 1 = X, 2 = Z, 3 = Y.
    static func apply(pauli: Int, to qubit: Int, frame: inout PauliFrame) {
        if pauli == 1 || pauli == 3 { frame.x[qubit].toggle() }
        if pauli == 2 || pauli == 3 { frame.z[qubit].toggle() }
    }
}
