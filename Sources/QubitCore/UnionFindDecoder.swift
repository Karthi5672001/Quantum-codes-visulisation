/// Decoder for graphlike matching problems.
///
/// Exact matching is used whenever it is affordable: a bitmask DP for small
/// defect sets, then a bounded branch-and-bound search. The Union-Find
/// heuristic is the fallback when the search does not finish.
public enum UnionFindDecoder {
    /// Maximum defect count for exact matching by bitmask DP.
    public static let exactMatchingLimit = 12

    /// Maximum defect count for the branch-and-bound stage.
    private static let searchMatchingLimit = 40

    /// Maximum search nodes before falling back to Union-Find.
    private static let searchNodeBudget = 20_000

    /// - Parameters:
    ///   - defects: one flag per check node.
    ///   - adjacency: per check node, the neighbouring checks and the qubit
    ///     connecting them. A qubit touching only one check is an edge to
    ///     `boundaryNode`.
    ///   - boundaryNode: optional extra node standing for the code boundary.
    ///   - qubitCount: number of physical qubits.
    ///   - weights: optional per-qubit edge weights (lower is more likely).
    /// - Returns: a correction whose syndrome matches the defects.
    public static func decode(
        defects: [Bool],
        adjacency: [[(node: Int, qubit: Int)]],
        boundaryNode: Int?,
        qubitCount: Int,
        weights: [Double]? = nil
    ) -> [Bool] {
        if let exact = bitmaskMatching(
            defects: defects,
            adjacency: adjacency,
            boundaryNode: boundaryNode,
            qubitCount: qubitCount,
            weights: weights
        ) {
            return exact
        }
        if let searched = branchAndBoundMatching(
            defects: defects,
            adjacency: adjacency,
            boundaryNode: boundaryNode,
            qubitCount: qubitCount,
            weights: weights
        ) {
            return searched
        }
        return unionFindMatching(
            defects: defects,
            adjacency: adjacency,
            boundaryNode: boundaryNode,
            qubitCount: qubitCount,
            weights: weights
        )
    }

    // MARK: - Distances between defects

    /// Shortest-path distances between all defects (and to the boundary, when
    /// present), plus parent pointers for path reconstruction.
    private static func matchingDistances(
        defectNodes: [Int],
        adjacency: [[(node: Int, qubit: Int)]],
        boundaryNode: Int?,
        weights: [Double]?
    ) -> (distances: [[Double]], parents: [[(node: Int, qubit: Int)]]) {
        let count = defectNodes.count
        let nodeCount = adjacency.count
        let hasBoundary = boundaryNode != nil
        let graphNodeCount = nodeCount + (hasBoundary ? 1 : 0)
        let targetCount = count + (hasBoundary ? 1 : 0)

        var distances = [[Double]](
            repeating: [Double](repeating: .infinity, count: targetCount),
            count: count
        )
        var parents = [[(node: Int, qubit: Int)]]()

        for (sourceIndex, source) in defectNodes.enumerated() {
            var distance = [Double](repeating: .infinity, count: graphNodeCount)
            var parent = [(node: Int, qubit: Int)](repeating: (-1, -1), count: graphNodeCount)
            var visited = [Bool](repeating: false, count: graphNodeCount)
            distance[source] = 0

            for _ in 0..<graphNodeCount {
                var current = -1
                for node in 0..<graphNodeCount where !visited[node] && distance[node] < .infinity {
                    if current == -1 || distance[node] < distance[current] {
                        current = node
                    }
                }
                guard current >= 0 else { break }
                visited[current] = true
                guard current < nodeCount else { continue }

                for (next, qubit) in adjacency[current] {
                    let candidate = distance[current] + (weights?[qubit] ?? 1)
                    if candidate < distance[next] {
                        distance[next] = candidate
                        parent[next] = (current, qubit)
                    }
                }
            }

            parents.append(parent)
            for (targetIndex, target) in defectNodes.enumerated() where targetIndex != sourceIndex {
                distances[sourceIndex][targetIndex] = distance[target]
            }
            if let boundaryNode {
                distances[sourceIndex][count] = distance[boundaryNode]
            }
        }

        return (distances, parents)
    }

    /// XORs the shortest paths for each pair into a correction.
    private static func correction(
        for pairs: [(Int, Int)],
        defectNodes: [Int],
        parents: [[(node: Int, qubit: Int)]],
        boundaryIndex: Int,
        boundaryNode: Int?,
        qubitCount: Int
    ) -> [Bool] {
        var correction = [Bool](repeating: false, count: qubitCount)
        for (first, partner) in pairs {
            let endpoint = partner == boundaryIndex ? (boundaryNode ?? -1) : defectNodes[partner]
            var node = endpoint
            let parent = parents[first]
            while node >= 0 && node != defectNodes[first] {
                let step = parent[node]
                if step.qubit >= 0 {
                    correction[step.qubit] = true
                }
                node = step.node
            }
        }
        return correction
    }

    // MARK: - Bitmask DP

    private static func bitmaskMatching(
        defects: [Bool],
        adjacency: [[(node: Int, qubit: Int)]],
        boundaryNode: Int?,
        qubitCount: Int,
        weights: [Double]?
    ) -> [Bool]? {
        let defectNodes = defects.indices.filter { defects[$0] }
        let count = defectNodes.count
        if count == 0 {
            return [Bool](repeating: false, count: qubitCount)
        }
        guard count <= exactMatchingLimit else { return nil }

        let hasBoundary = boundaryNode != nil
        let boundaryIndex = count
        let (distances, parents) = matchingDistances(
            defectNodes: defectNodes,
            adjacency: adjacency,
            boundaryNode: boundaryNode,
            weights: weights
        )

        let stateCount = 1 << count
        var best = [Double](repeating: .infinity, count: stateCount)
        var choice = [Int](repeating: -1, count: stateCount)
        best[0] = 0

        for mask in 1..<stateCount {
            let firstBit = mask & -mask
            let first = firstBit.trailingZeroBitCount
            let rest = mask ^ firstBit

            var partnerMask = rest
            while partnerMask != 0 {
                let bit = partnerMask & -partnerMask
                let partner = bit.trailingZeroBitCount
                partnerMask ^= bit

                let cost = best[rest ^ bit] + distances[first][partner]
                if cost < best[mask] {
                    best[mask] = cost
                    choice[mask] = partner
                }
            }

            if hasBoundary {
                let cost = best[rest] + distances[first][boundaryIndex]
                if cost < best[mask] {
                    best[mask] = cost
                    choice[mask] = boundaryIndex
                }
            }
        }

        guard choice[stateCount - 1] >= 0 else { return nil }

        var pairs: [(Int, Int)] = []
        var mask = stateCount - 1
        while mask != 0 {
            let firstBit = mask & -mask
            let first = firstBit.trailingZeroBitCount
            let partner = choice[mask]
            guard partner >= 0 else { return nil }
            pairs.append((first, partner))
            let rest = mask ^ firstBit
            mask = partner == boundaryIndex ? rest : rest ^ (1 << partner)
        }

        return correction(
            for: pairs,
            defectNodes: defectNodes,
            parents: parents,
            boundaryIndex: boundaryIndex,
            boundaryNode: boundaryNode,
            qubitCount: qubitCount
        )
    }

    // MARK: - Branch and bound

    /// Searches pairings depth-first with a nearest-neighbour lower bound and
    /// a greedy upper bound. Returns nil if the node budget is exhausted.
    private static func branchAndBoundMatching(
        defects: [Bool],
        adjacency: [[(node: Int, qubit: Int)]],
        boundaryNode: Int?,
        qubitCount: Int,
        weights: [Double]?
    ) -> [Bool]? {
        let defectNodes = defects.indices.filter { defects[$0] }
        let count = defectNodes.count
        guard count > exactMatchingLimit, count <= searchMatchingLimit else { return nil }

        let hasBoundary = boundaryNode != nil
        let boundaryIndex = count
        let (distances, parents) = matchingDistances(
            defectNodes: defectNodes,
            adjacency: adjacency,
            boundaryNode: boundaryNode,
            weights: weights
        )

        // Greedy upper bound.
        var bestCost = Double.infinity
        var bestPairs: [(Int, Int)] = []
        do {
            var remaining = Array(0..<count)
            var cost = 0.0
            var pairs: [(Int, Int)] = []
            while !remaining.isEmpty {
                let first = remaining[0]
                var partner = boundaryIndex
                var bestDistance = hasBoundary ? distances[first][boundaryIndex] : .infinity
                var partnerPosition = -1
                for (position, other) in remaining.enumerated().dropFirst()
                where distances[first][other] < bestDistance {
                    bestDistance = distances[first][other]
                    partner = other
                    partnerPosition = position
                }
                pairs.append((first, partner))
                cost += bestDistance
                if partnerPosition >= 0 {
                    remaining.remove(at: partnerPosition)
                }
                remaining.removeFirst()
            }
            bestCost = cost
            bestPairs = pairs
        }

        var nodes = 0
        var aborted = false
        var currentPairs: [(Int, Int)] = []

        func search(_ remaining: [Int], _ cost: Double) {
            if aborted { return }
            nodes += 1
            if nodes > searchNodeBudget {
                aborted = true
                return
            }

            if remaining.isEmpty {
                if cost < bestCost {
                    bestCost = cost
                    bestPairs = currentPairs
                }
                return
            }

            // Lower bound: every remaining point contributes at least half of
            // its nearest-partner distance.
            var bound = cost
            var nearestSum = 0.0
            for point in remaining {
                var nearest = hasBoundary ? distances[point][boundaryIndex] : .infinity
                for other in remaining where other != point {
                    nearest = min(nearest, distances[point][other])
                }
                nearestSum += nearest
            }
            bound += nearestSum / 2
            if bound >= bestCost { return }

            let first = remaining[0]
            var rest = remaining
            rest.removeFirst()

            var candidates: [(cost: Double, partner: Int)] = rest.map { (distances[first][$0], $0) }
            if hasBoundary {
                candidates.append((distances[first][boundaryIndex], boundaryIndex))
            }
            candidates.sort { $0.cost < $1.cost }

            for candidate in candidates {
                if cost + candidate.cost >= bestCost { break }
                currentPairs.append((first, candidate.partner))
                var next = rest
                if candidate.partner != boundaryIndex {
                    next.removeAll { $0 == candidate.partner }
                }
                search(next, cost + candidate.cost)
                currentPairs.removeLast()
                if aborted { return }
            }
        }

        search(Array(0..<count), 0)

        guard !aborted else { return nil }
        return correction(
            for: bestPairs,
            defectNodes: defectNodes,
            parents: parents,
            boundaryIndex: boundaryIndex,
            boundaryNode: boundaryNode,
            qubitCount: qubitCount
        )
    }

    // MARK: - Union-Find matching

    private static func unionFindMatching(
        defects: [Bool],
        adjacency: [[(node: Int, qubit: Int)]],
        boundaryNode: Int?,
        qubitCount: Int,
        weights: [Double]?
    ) -> [Bool] {
        let checkCount = adjacency.count
        let nodeCount = checkCount + (boundaryNode == nil ? 0 : 1)

        func isDefect(_ node: Int) -> Bool {
            node < checkCount && defects[node]
        }

        var parent = Array(0..<nodeCount)
        var parity = [Int](repeating: 0, count: nodeCount)
        for node in 0..<checkCount where defects[node] {
            parity[node] = 1
        }
        var onBoundary = [Bool](repeating: false, count: nodeCount)
        if let boundaryNode {
            onBoundary[boundaryNode] = true
        }
        var treeEdges = [[(qubit: Int, a: Int, b: Int)]](repeating: [], count: nodeCount)

        func find(_ start: Int) -> Int {
            var node = start
            while parent[node] != node {
                parent[node] = parent[parent[node]]
                node = parent[node]
            }
            return node
        }

        func union(_ first: Int, _ second: Int) {
            var a = find(first)
            var b = find(second)
            guard a != b else { return }
            if a > b { swap(&a, &b) }
            parent[b] = a
            parity[a] = (parity[a] + parity[b]) % 2
            onBoundary[a] = onBoundary[a] || onBoundary[b]
            treeEdges[a].append(contentsOf: treeEdges[b])
            treeEdges[b].removeAll()
        }

        var claimedQubits = Set<Int>()

        func edgeWeight(_ qubit: Int) -> Double {
            weights?[qubit] ?? 1
        }

        while true {
            var oddRoots = Set<Int>()
            for node in 0..<nodeCount {
                let root = find(node)
                if parity[root] == 1 && !onBoundary[root] {
                    oddRoots.insert(root)
                }
            }
            if oddRoots.isEmpty { break }

            var candidates: [(a: Int, b: Int, qubit: Int, weight: Double)] = []
            for node in 0..<nodeCount {
                guard oddRoots.contains(find(node)) else { continue }
                for (next, qubit) in adjacency[node] where !claimedQubits.contains(qubit) {
                    candidates.append((node, next, qubit, edgeWeight(qubit)))
                }
            }
            if candidates.isEmpty { break }

            let minimumWeight = candidates.map(\.weight).min() ?? 0
            for edge in candidates where edge.weight <= minimumWeight + 1e-12 {
                claimedQubits.insert(edge.qubit)
                guard find(edge.a) != find(edge.b) else { continue }
                union(edge.a, edge.b)
                let root = find(edge.a)
                treeEdges[root].append((edge.qubit, edge.a, edge.b))
            }
        }

        // Peel every final cluster: keep an edge iff one side of the tree has
        // odd defect parity. Rooting at the boundary (when present) lets it
        // absorb an odd path, while every real check keeps degree parity equal
        // to its defect parity.
        var correction = [Bool](repeating: false, count: qubitCount)
        for node in 0..<nodeCount where find(node) == node && !treeEdges[node].isEmpty {
            let edges = treeEdges[node]

            var graph: [Int: [(neighbor: Int, edge: Int)]] = [:]
            for (index, edge) in edges.enumerated() {
                graph[edge.a, default: []].append((edge.b, index))
                graph[edge.b, default: []].append((edge.a, index))
            }

            var start = node
            if let boundaryNode, onBoundary[node] {
                start = boundaryNode
            }

            var parentNode: [Int: Int] = [:]
            var parentEdge: [Int: Int] = [:]
            var order: [Int] = []
            var stack = [start]
            var visited: Set<Int> = [start]
            while let current = stack.popLast() {
                order.append(current)
                for (neighbor, edgeIndex) in graph[current] ?? [] where !visited.contains(neighbor) {
                    visited.insert(neighbor)
                    parentNode[neighbor] = current
                    parentEdge[neighbor] = edgeIndex
                    stack.append(neighbor)
                }
            }

            var subtree = [Int: Int]()
            for current in order.reversed() {
                var parity = isDefect(current) ? 1 : 0
                for (neighbor, _) in graph[current] ?? [] where parentNode[neighbor] == current {
                    parity ^= subtree[neighbor] ?? 0
                }
                subtree[current] = parity
            }

            for current in order {
                guard let edgeIndex = parentEdge[current] else { continue }
                if subtree[current] == 1 {
                    correction[edges[edgeIndex].qubit] = true
                }
            }
        }

        return correction
    }
}
