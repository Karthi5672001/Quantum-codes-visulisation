import Foundation

extension CSSCode {
    private struct SpaceTimeGraph {
        var adjacency: [[(node: Int, qubit: Int)]]
        var boundaryNode: Int
        var edgeCount: Int
        var spatialEdgeCount: Int
    }

    /// Logical error probability for repeated noisy rounds of a CSS code.
    ///
    /// Each round injects X/Z data errors and flips stabilizer outcomes, and
    /// the whole history is decoded in space-time. Requires a graphlike code
    /// (each qubit touching at most two checks of a type); color codes should
    /// use BP+OSD instead.
    public func spaceTimeLogicalErrorRate(
        dataErrorRate: Double,
        measurementErrorRate: Double,
        rounds: Int,
        trials: Int,
        seed: UInt64 = 1
    ) -> Double {
        precondition(CSSErrorCorrection.isGraphlike(self), "Space-time matching requires a graphlike code")

        let xGraph = spaceTimeGraph(zSector: false, rounds: rounds)
        let zGraph = spaceTimeGraph(zSector: true, rounds: rounds)
        var rng = SeededGenerator(seed: seed)
        var failures = 0

        for _ in 0..<trials {
            let xData = Self.randomSlices(qubitCount: qubitCount, slices: rounds + 1, rate: dataErrorRate, rng: &rng)
            let zData = Self.randomSlices(qubitCount: qubitCount, slices: rounds + 1, rate: dataErrorRate, rng: &rng)
            let xMeasurement = Self.randomSlices(qubitCount: xChecks.count, slices: rounds, rate: measurementErrorRate, rng: &rng)
            let zMeasurement = Self.randomSlices(qubitCount: zChecks.count, slices: rounds, rate: measurementErrorRate, rng: &rng)

            let xFailure = spaceTimeSectorFailure(
                zSector: false,
                dataErrors: xData,
                measurementErrors: zMeasurement,
                graph: xGraph
            )
            let zFailure = spaceTimeSectorFailure(
                zSector: true,
                dataErrors: zData,
                measurementErrors: xMeasurement,
                graph: zGraph
            )
            if xFailure || zFailure {
                failures += 1
            }
        }
        return trials > 0 ? Double(failures) / Double(trials) : 0
    }

    // MARK: - Space-time graph

    private func spaceTimeGraph(zSector: Bool, rounds: Int) -> SpaceTimeGraph {
        let checks = zSector ? xChecks : zChecks
        let checkCount = checks.count
        let timeSlices = rounds + 1
        let boundaryNode = checkCount * timeSlices
        let nodeCount = boundaryNode + 1
        var adjacency = [[(node: Int, qubit: Int)]](repeating: [], count: nodeCount)
        let spatialEdgeCount = timeSlices * qubitCount

        var attached = [[Int]](repeating: [], count: qubitCount)
        for (checkIndex, check) in checks.enumerated() {
            for qubit in check {
                attached[qubit].append(checkIndex)
            }
        }

        for t in 0..<timeSlices {
            for qubit in 0..<qubitCount {
                let edge = t * qubitCount + qubit
                switch attached[qubit].count {
                case 2:
                    let a = t * checkCount + attached[qubit][0]
                    let b = t * checkCount + attached[qubit][1]
                    adjacency[a].append((b, edge))
                    adjacency[b].append((a, edge))
                case 1:
                    let a = t * checkCount + attached[qubit][0]
                    adjacency[a].append((boundaryNode, edge))
                    adjacency[boundaryNode].append((a, edge))
                default:
                    break
                }
            }
        }

        for t in 0..<rounds {
            for check in 0..<checkCount {
                let a = t * checkCount + check
                let b = (t + 1) * checkCount + check
                let edge = spatialEdgeCount + t * checkCount + check
                adjacency[a].append((b, edge))
                adjacency[b].append((a, edge))
            }
        }

        return SpaceTimeGraph(
            adjacency: adjacency,
            boundaryNode: boundaryNode,
            edgeCount: spatialEdgeCount + rounds * checkCount,
            spatialEdgeCount: spatialEdgeCount
        )
    }

    // MARK: - One sector

    private func spaceTimeSectorFailure(
        zSector: Bool,
        dataErrors: [[Bool]],
        measurementErrors: [[Bool]],
        graph: SpaceTimeGraph
    ) -> Bool {
        let checks = zSector ? xChecks : zChecks
        let checkCount = checks.count
        let rounds = measurementErrors.count
        let timeSlices = rounds + 1

        var cumulative = [Bool](repeating: false, count: qubitCount)
        var observed = [[Bool]](
            repeating: [Bool](repeating: false, count: checkCount),
            count: timeSlices
        )
        for t in 0..<timeSlices {
            for qubit in 0..<qubitCount {
                cumulative[qubit] = cumulative[qubit] != dataErrors[t][qubit]
            }
            for check in 0..<checkCount {
                var value = checks[check].reduce(false) { $0 != cumulative[$1] }
                if t < rounds {
                    value = value != measurementErrors[t][check]
                }
                observed[t][check] = value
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

        let matched = UnionFindDecoder.decode(
            defects: detectors,
            adjacency: graph.adjacency,
            boundaryNode: graph.boundaryNode,
            qubitCount: graph.edgeCount
        )

        var residual = cumulative
        for edge in 0..<graph.spatialEdgeCount where matched[edge] {
            let qubit = edge % qubitCount
            residual[qubit] = residual[qubit] != true
        }

        let logicals = zSector ? logicalX : logicalZ
        for logical in logicals where logical.reduce(false, { $0 != residual[$1] }) {
            return true
        }
        return false
    }

    private static func randomSlices(
        qubitCount: Int,
        slices: Int,
        rate: Double,
        rng: inout SeededGenerator
    ) -> [[Bool]] {
        (0..<slices).map { _ in
            (0..<qubitCount).map { _ in Double.random(in: 0..<1, using: &rng) < rate }
        }
    }
}
