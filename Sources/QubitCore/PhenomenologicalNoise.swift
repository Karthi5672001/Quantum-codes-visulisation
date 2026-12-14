import Foundation

extension ToricCode {
    /// Logical error probability of a multi-round experiment with data errors
    /// and faulty syndrome measurements (phenomenological noise).
    ///
    /// Each round injects independent X and Z errors on every qubit with
    /// probability `dataErrorRate`, then measures every stabilizer, with each
    /// outcome flipped with probability `measurementErrorRate`. The final
    /// round is measured perfectly. Decoding is space-time matching with the
    /// Union-Find decoder.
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
            let xFailure = spaceTimeFailure(
                lattice: lattice,
                dataRate: dataErrorRate,
                measurementRate: measurementErrorRate,
                rounds: rounds,
                zSector: false,
                rng: &rng
            )
            let zFailure = spaceTimeFailure(
                lattice: lattice,
                dataRate: dataErrorRate,
                measurementRate: measurementErrorRate,
                rounds: rounds,
                zSector: true,
                rng: &rng
            )
            if xFailure || zFailure {
                failures += 1
            }
        }
        return trials > 0 ? Double(failures) / Double(trials) : 0
    }

    /// One sector of the space-time simulation: X errors (face checks, Z
    /// logicals) when `zSector` is false, Z errors (vertex checks, X logicals)
    /// when true.
    private static func spaceTimeFailure(
        lattice: ToricLattice,
        dataRate: Double,
        measurementRate: Double,
        rounds: Int,
        zSector: Bool,
        rng: inout SeededGenerator
    ) -> Bool {
        let qubitCount = lattice.qubitCount
        let checkCount = zSector ? lattice.vertexCount : lattice.faceCount
        let timeSlices = rounds + 1

        // Random faults: data errors before every measurement, plus noisy
        // measurement outcomes for all but the final (perfect) round.
        var dataErrors = [[Bool]](
            repeating: [Bool](repeating: false, count: qubitCount),
            count: timeSlices
        )
        for t in 0..<timeSlices {
            for qubit in 0..<qubitCount where Double.random(in: 0..<1, using: &rng) < dataRate {
                dataErrors[t][qubit] = true
            }
        }
        var measurementErrors = [[Bool]](
            repeating: [Bool](repeating: false, count: checkCount),
            count: rounds
        )
        for t in 0..<rounds {
            for check in 0..<checkCount where Double.random(in: 0..<1, using: &rng) < measurementRate {
                measurementErrors[t][check] = true
            }
        }

        // True syndromes of the cumulative data error.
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

        // Observed syndromes: noisy early, perfect at the end.
        var observed = trueSyndromes
        for t in 0..<rounds {
            for check in 0..<checkCount {
                observed[t][check] = observed[t][check] != measurementErrors[t][check]
            }
        }

        // Detectors: changes between consecutive observed slices.
        var detectors = [Bool](repeating: false, count: checkCount * timeSlices)
        var previous = [Bool](repeating: false, count: checkCount)
        for t in 0..<timeSlices {
            for check in 0..<checkCount {
                detectors[t * checkCount + check] = observed[t][check] != previous[check]
            }
            previous = observed[t]
        }

        // Space-time matching graph.
        let spatialEdgeCount = timeSlices * qubitCount
        var adjacency = [[(node: Int, qubit: Int)]](repeating: [], count: checkCount * timeSlices)

        // Temporal edges: a measurement error flips two consecutive detectors.
        for t in 0..<rounds {
            for check in 0..<checkCount {
                let a = t * checkCount + check
                let b = (t + 1) * checkCount + check
                let edge = spatialEdgeCount + t * checkCount + check
                adjacency[a].append((b, edge))
                adjacency[b].append((a, edge))
            }
        }

        // Spatial edges: a data error flips the two checks adjacent to a qubit.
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

        // Final residual: every injected data error XOR the spatial corrections.
        var residual = [Bool](repeating: false, count: qubitCount)
        for t in 0..<timeSlices {
            for qubit in 0..<qubitCount {
                residual[qubit] = residual[qubit] != dataErrors[t][qubit]
                residual[qubit] = residual[qubit] != correction[t * qubitCount + qubit]
            }
        }

        let logicals = zSector
            ? [lattice.logicalXEdges(0), lattice.logicalXEdges(1)]
            : [lattice.logicalZEdges(0), lattice.logicalZEdges(1)]
        for logical in logicals where logical.reduce(false, { $0 != residual[$1] }) {
            return true
        }
        return false
    }
}
