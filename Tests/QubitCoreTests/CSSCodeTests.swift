import Testing
import QubitCore

private func zeros(_ count: Int) -> [Bool] { [Bool](repeating: false, count: count) }

@Suite("CSS code framework")
struct CSSCodeTests {
    @Test("Toric code satisfies the CSS conditions")
    func toricCSS() {
        let code = CSSCode.toric(size: 3)
        #expect(code.qubitCount == 18)
        #expect(code.logicalQubitCount == 2)
        #expect(code.xChecks.count == 9)
        #expect(code.zChecks.count == 9)
    }

    @Test("Repetition code has one logical qubit")
    func repetitionCSS() {
        let code = CSSCode.repetition(size: 5)
        #expect(code.qubitCount == 5)
        #expect(code.logicalQubitCount == 1)
        #expect(code.xChecks.isEmpty)
        #expect(code.zChecks.count == 4)
    }

    @Test("Repetition decoder corrects a single bit flip")
    func repetitionSingleError() {
        var engine = CSSErrorCorrection(code: .repetition(size: 5))
        var xErrors = zeros(5)
        xErrors[2] = true
        let round = engine.process(xErrors: xErrors, zErrors: zeros(5))
        #expect(round.residualXQubits.isEmpty)
        #expect(round.logicalFlips.isEmpty)
    }

    @Test("A full logical X on the repetition code is undetected")
    func repetitionLogical() {
        var engine = CSSErrorCorrection(code: .repetition(size: 5))
        let xErrors = [Bool](repeating: true, count: 5)
        let round = engine.process(xErrors: xErrors, zErrors: zeros(5))
        #expect(round.violatedZChecks.isEmpty)
        #expect(round.logicalFlips.x == [true])
    }

    @Test("Toric CSS engine corrects a single error")
    func toricSingleError() {
        var engine = CSSErrorCorrection(code: .toric(size: 3))
        var xErrors = zeros(18)
        xErrors[0] = true
        let round = engine.process(xErrors: xErrors, zErrors: zeros(18))
        #expect(round.residualXQubits.isEmpty)
        #expect(round.logicalFlips.isEmpty)
    }

    @Test("Toric CSS engine detects a logical X loop")
    func toricLogical() {
        let code = CSSCode.toric(size: 3)
        var engine = CSSErrorCorrection(code: code)
        var xErrors = zeros(18)
        for qubit in code.logicalX[0] {
            xErrors[qubit] = true
        }
        let round = engine.process(xErrors: xErrors, zErrors: zeros(18))
        #expect(round.violatedZChecks.isEmpty)
        #expect(round.logicalFlips.x == [true, false])
        #expect(round.logicalFlips.z == [false, false])
    }

    @Test("Logical error rate grows with physical error rate")
    func monteCarlo() {
        let code = CSSCode.toric(size: 3)
        let low = CSSErrorCorrection.logicalErrorRate(code: code, errorRate: 0.01, rounds: 50, seed: 5)
        let high = CSSErrorCorrection.logicalErrorRate(code: code, errorRate: 0.4, rounds: 50, seed: 5)
        #expect(low < 0.1)
        #expect(high > 0.5)
        #expect(low < high)
    }

    @Test("Surface code encodes one logical qubit")
    func surfaceCodeLogicalCount() {
        for d in [3, 5, 7] {
            let code = CSSCode.surface(distance: d)
            #expect(code.qubitCount == d * d)
            #expect(code.logicalQubitCount == 1)
            let k = code.qubitCount
                - rank(code.xChecks, qubitCount: d * d)
                - rank(code.zChecks, qubitCount: d * d)
            #expect(k == 1)
        }
    }

    @Test("Surface code has exact distance d", arguments: [3, 5])
    func surfaceCodeDistance(d: Int) {
        let code = CSSCode.surface(distance: d)
        #expect(minimumLogicalWeight(of: code, zType: true) == d)
        #expect(minimumLogicalWeight(of: code, zType: false) == d)
    }

    @Test("Surface decoder corrects a boundary error")
    func surfaceBoundaryError() {
        let code = CSSCode.surface(distance: 5)
        var engine = CSSErrorCorrection(code: code)
        var xErrors = zeros(code.qubitCount)
        xErrors[0] = true
        let round = engine.process(xErrors: xErrors, zErrors: zeros(code.qubitCount))
        #expect(round.logicalFlips.isEmpty)
    }

    @Test("Surface logical Z is detected")
    func surfaceLogical() {
        let code = CSSCode.surface(distance: 3)
        var engine = CSSErrorCorrection(code: code)
        var zErrors = zeros(code.qubitCount)
        for qubit in code.logicalZ[0] {
            zErrors[qubit] = true
        }
        let round = engine.process(xErrors: zeros(code.qubitCount), zErrors: zErrors)
        #expect(round.violatedXChecks.isEmpty)
        #expect(round.logicalFlips.z == [true])
    }

    @Test("Steane color code has one logical qubit at distance 3")
    func steane() {
        let code = CSSCode.steane()
        #expect(code.qubitCount == 7)
        #expect(code.logicalQubitCount == 1)
        #expect(minimumLogicalWeight(of: code, zType: true) == 3)
        #expect(minimumLogicalWeight(of: code, zType: false) == 3)
    }

    @Test("Shor code has one logical qubit at distance 3")
    func shor() {
        let code = CSSCode.shor()
        #expect(code.qubitCount == 9)
        #expect(code.logicalQubitCount == 1)
        #expect(minimumLogicalWeight(of: code, zType: true) == 3)
        #expect(minimumLogicalWeight(of: code, zType: false) == 3)
    }

    @Test("Quantum Hamming code has seven logical qubits at distance 3")
    func quantumHamming() {
        let code = CSSCode.quantumHamming()
        #expect(code.qubitCount == 15)
        #expect(code.logicalQubitCount == 7)
        #expect(minimumLogicalWeight(of: code, zType: true) == 3)
        #expect(minimumLogicalWeight(of: code, zType: false) == 3)
    }

    @Test("Hypergraph product of Hamming codes has 16 logical qubits")
    func hypergraphProductHamming() {
        let hamming = ClassicalCode.hamming(parityChecks: 3)
        let code = CSSCode.hypergraphProduct(hamming, hamming)
        #expect(code.qubitCount == 58)
        #expect(code.logicalQubitCount == 16)
    }

    @Test("Hypergraph product of repetition codes has one logical qubit")
    func hypergraphProductRepetition() {
        let repetition = ClassicalCode(qubitCount: 3, checks: [[0, 1], [1, 2]])
        let code = CSSCode.hypergraphProduct(repetition, repetition)
        #expect(code.qubitCount == 13)
        #expect(code.logicalQubitCount == 1)
    }

    @Test("Union-Find corrections always match the syndrome")
    func unionFindValidity() {
        let code = CSSCode.surface(distance: 5)
        let decoder = CSSMatchDecoder(code: code)
        var rng = SeededGenerator(seed: 3)

        for _ in 0..<20 {
            var xErrors = [Bool](repeating: false, count: code.qubitCount)
            for qubit in 0..<code.qubitCount where Bool.random(using: &rng) {
                xErrors[qubit] = true
            }

            let correction = decoder.correctX(xErrors: xErrors)
            let residual = zip(xErrors, correction).map { $0 != $1 }
            for check in code.zChecks {
                #expect(check.reduce(false) { $0 != residual[$1] } == false)
            }
        }
    }
}

// MARK: - Test helpers

@Suite("Union-Find decoder")
struct UnionFindDecoderTests {
    @Test("Weighted growth prefers cheap edges")
    func weightedGrowth() {
        // Square of checks: edges 0-1 and 2-3 expensive, 1-2 and 3-0 cheap.
        let adjacency: [[(node: Int, qubit: Int)]] = [
            [(1, 0), (3, 3)],
            [(0, 0), (2, 1)],
            [(1, 1), (3, 2)],
            [(2, 2), (0, 3)],
        ]
        let weights = [10.0, 1.0, 10.0, 1.0]
        let correction = UnionFindDecoder.decode(
            defects: [true, true, true, true],
            adjacency: adjacency,
            boundaryNode: nil,
            qubitCount: 4,
            weights: weights
        )
        let cost = zip(correction, weights).reduce(0.0) { $0 + ($1.0 ? $1.1 : 0) }
        #expect(cost <= 2)
    }

    @Test("Weighted corrections still match the syndrome")
    func weightedValidity() {        // Ring of 8 checks; edge q connects check q and q+1.
        var adjacency = [[(node: Int, qubit: Int)]](repeating: [], count: 8)
        var weights = [Double](repeating: 0, count: 8)
        var rng = SeededGenerator(seed: 7)
        for qubit in 0..<8 {
            let a = qubit
            let b = (qubit + 1) % 8
            adjacency[a].append((b, qubit))
            adjacency[b].append((a, qubit))
            weights[qubit] = Double.random(in: 0.5...5, using: &rng)
        }

        var defects = [Bool](repeating: false, count: 8)
        for _ in 0..<5 {
            defects[Int.random(in: 0..<8, using: &rng)].toggle()
            defects[Int.random(in: 0..<8, using: &rng)].toggle()
        }

        let correction = UnionFindDecoder.decode(
            defects: defects,
            adjacency: adjacency,
            boundaryNode: nil,
            qubitCount: 8,
            weights: weights
        )

        var syndrome = [Bool](repeating: false, count: 8)
        for qubit in 0..<8 where correction[qubit] {
            syndrome[qubit].toggle()
            syndrome[(qubit + 1) % 8].toggle()
        }
        #expect(syndrome == defects)
    }

    @Test("Exact matching finds the optimal pairing")
    func exactOptimality() {
        // Path 0-1-2-3-4-5, unit weights, defects at 0, 2, 3 and 5.
        // Optimal pairing: 0-2 and 3-5, total cost 4.
        var adjacency = [[(node: Int, qubit: Int)]](repeating: [], count: 6)
        for qubit in 0..<5 {
            adjacency[qubit].append((qubit + 1, qubit))
            adjacency[qubit + 1].append((qubit, qubit))
        }
        var defects = [Bool](repeating: false, count: 6)
        for node in [0, 2, 3, 5] {
            defects[node] = true
        }

        let correction = UnionFindDecoder.decode(
            defects: defects,
            adjacency: adjacency,
            boundaryNode: nil,
            qubitCount: 5,
            weights: [Double](repeating: 1, count: 5)
        )
        #expect(correction.filter { $0 }.count == 4)
    }

    @Test("Large defect sets fall back to Union-Find with a valid syndrome")
    func largeDefectFallback() {
        var adjacency = [[(node: Int, qubit: Int)]](repeating: [], count: 40)
        for qubit in 0..<40 {
            let a = qubit
            let b = (qubit + 1) % 40
            adjacency[a].append((b, qubit))
            adjacency[b].append((a, qubit))
        }
        var defects = [Bool](repeating: false, count: 40)
        for node in 0..<18 {
            defects[node] = true
        }

        let correction = UnionFindDecoder.decode(
            defects: defects,
            adjacency: adjacency,
            boundaryNode: nil,
            qubitCount: 40
        )

        var syndrome = [Bool](repeating: false, count: 40)
        for qubit in 0..<40 where correction[qubit] {
            syndrome[qubit].toggle()
            syndrome[(qubit + 1) % 40].toggle()
        }
        #expect(syndrome == defects)
    }

    @Test("Branch and bound matches optimally beyond the DP limit")
    func branchAndBoundOptimality() {
        // Ring of 14 checks with alternating weights; every node is a defect.
        // Optimal pairing costs 7 (seven weight-1 edges).
        var adjacency = [[(node: Int, qubit: Int)]](repeating: [], count: 14)
        var weights = [Double](repeating: 0, count: 14)
        for qubit in 0..<14 {
            let a = qubit
            let b = (qubit + 1) % 14
            adjacency[a].append((b, qubit))
            adjacency[b].append((a, qubit))
            weights[qubit] = qubit % 2 == 0 ? 1 : 2
        }

        let correction = UnionFindDecoder.decode(
            defects: [Bool](repeating: true, count: 14),
            adjacency: adjacency,
            boundaryNode: nil,
            qubitCount: 14,
            weights: weights
        )
        let cost = zip(correction, weights).reduce(0.0) { $0 + ($1.0 ? $1.1 : 0) }
        #expect(cost == 7)
    }
}

/// GF(2) rank of a set of check rows.
private func rank(_ checks: [[Int]], qubitCount: Int) -> Int {
    var matrix = checks.map { check in
        (0..<qubitCount).map { check.contains($0) }
    }
    var rank = 0
    for column in 0..<qubitCount {
        guard let pivot = matrix.indices.dropFirst(rank).first(where: { matrix[$0][column] }) else {
            continue
        }
        matrix.swapAt(rank, pivot)
        for row in matrix.indices where row != rank && matrix[row][column] {
            for c in 0..<qubitCount {
                matrix[row][c] = matrix[row][c] != matrix[rank][c]
            }
        }
        rank += 1
    }
    return rank
}

/// Exact minimum weight of a logical operator, by BFS over the group of
/// (check syndrome, logical class) values. `zType` selects Z logicals.
/// Returns nil when the group is too large to enumerate.
private func minimumLogicalWeight(of code: CSSCode, zType: Bool) -> Int? {
    let checks = zType ? code.xChecks : code.zChecks
    let logicals = zType ? code.logicalX : code.logicalZ
    let logicalCount = code.logicalQubitCount
    let bitCount = checks.count + logicalCount
    guard bitCount <= 18 else { return nil }

    var generators: [Int] = []
    for qubit in 0..<code.qubitCount {
        var mask = 0
        for (index, check) in checks.enumerated() where check.contains(qubit) {
            mask |= 1 << index
        }
        for logical in 0..<logicalCount where logicals[logical].contains(qubit) {
            mask |= 1 << (checks.count + logical)
        }
        generators.append(mask)
    }

    let stateCount = 1 << bitCount
    var distance = [Int](repeating: Int.max, count: stateCount)
    distance[0] = 0
    var queue = [0]
    var cursor = 0
    while cursor < queue.count {
        let state = queue[cursor]
        cursor += 1
        for generator in generators {
            let next = state ^ generator
            if distance[next] == Int.max {
                distance[next] = distance[state] + 1
                queue.append(next)
            }
        }
    }

    let checkMask = (1 << checks.count) - 1
    var best = Int.max
    for state in 0..<stateCount where state & checkMask == 0 && state & ~checkMask != 0 {
        best = min(best, distance[state])
    }
    return best == Int.max ? nil : best
}
