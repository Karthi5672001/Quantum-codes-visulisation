/// A near-optimal Union-Find decoder for graphlike matching problems.
///
/// Clusters grow around defects until each is neutral (even defect parity, or
/// connected to the boundary), then each cluster's spanning tree is peeled to
/// leave a correction that pairs the defects up.
public enum UnionFindDecoder {
    /// - Parameters:
    ///   - defects: one flag per check node.
    ///   - adjacency: per check node, the neighbouring checks and the qubit
    ///     connecting them. A qubit touching only one check is an edge to
    ///     `boundaryNode`.
    ///   - boundaryNode: optional extra node standing for the code boundary.
    ///   - qubitCount: number of physical qubits.
    ///   - weights: optional per-qubit edge weights (lower is more likely).
    ///     Clusters grow one weight layer at a time; with no weights every
    ///     edge has weight 1 and growth is uniform.
    /// - Returns: a correction whose syndrome matches the defects.
    public static func decode(
        defects: [Bool],
        adjacency: [[(node: Int, qubit: Int)]],
        boundaryNode: Int?,
        qubitCount: Int,
        weights: [Double]? = nil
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

            // Grow only the cheapest layer, so low-weight edges are used first.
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
        // absorb an odd path, while every real check keeps degree parity
        // equal to its defect parity.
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
