import Testing
import QubitCore

private func zeros(_ count: Int) -> [Bool] { [Bool](repeating: false, count: count) }

private func overlap(_ lhs: [Int], _ rhs: [Int]) -> Int {
    let set = Set(rhs)
    return lhs.filter { set.contains($0) }.count
}

@Suite("Toric code lattice")
struct ToricLatticeTests {
    @Test("Counts and incidence are consistent")
    func structure() {
        let lattice = ToricLattice(size: 3)
        #expect(lattice.qubitCount == 18)
        #expect(lattice.vertexCount == 9)
        #expect(lattice.faceCount == 9)

        for vertex in 0..<lattice.vertexCount {
            let edges = lattice.vertexEdges(vertex)
            #expect(edges.count == 4)
            #expect(Set(edges).count == 4)
            for edge in edges {
                let (a, b) = lattice.edgeVertices(edge)
                #expect(a == vertex || b == vertex)
            }
        }

        for face in 0..<lattice.faceCount {
            let edges = lattice.faceEdges(face)
            #expect(edges.count == 4)
            #expect(Set(edges).count == 4)
            for edge in edges {
                let (a, b) = lattice.edgeFaces(edge)
                #expect(a == face || b == face)
            }
        }

        for edge in 0..<lattice.qubitCount {
            let (a, b) = lattice.edgeVertices(edge)
            #expect(a != b)
            let (p, q) = lattice.edgeFaces(edge)
            #expect(p != q)
        }
    }

    @Test("Logical operators anticommute in pairs and commute otherwise")
    func logicalAlgebra() {
        let lattice = ToricLattice(size: 4)
        for a in 0..<2 {
            for b in 0..<2 {
                let expected = a == b
                #expect((overlap(lattice.logicalZEdges(a), lattice.logicalXEdges(b)) % 2 == 1) == expected)
            }
        }
    }

    @Test("Logical operators commute with all stabilizers")
    func logicalsCommuteWithStabilizers() {
        let lattice = ToricLattice(size: 4)
        for index in 0..<2 {
            let zLogical = lattice.logicalZEdges(index)
            for vertex in 0..<lattice.vertexCount {
                #expect(overlap(zLogical, lattice.vertexEdges(vertex)) % 2 == 0)
            }

            let xLogical = lattice.logicalXEdges(index)
            for face in 0..<lattice.faceCount {
                #expect(overlap(xLogical, lattice.faceEdges(face)) % 2 == 0)
            }
        }
    }
}

@Suite("Toric code error correction")
struct ToricCodeTests {
    @Test("A single X error creates two face anyons")
    func singleXError() {
        var code = ToricCode(size: 3)
        var xErrors = zeros(code.lattice.qubitCount)
        xErrors[0] = true
        let round = code.process(xErrors: xErrors, zErrors: zeros(code.lattice.qubitCount))

        #expect(round.anyonFaces.count == 2)
        #expect(round.anyonVertices.isEmpty)
    }

    @Test("A single Z error creates two vertex anyons")
    func singleZError() {
        var code = ToricCode(size: 3)
        var zErrors = zeros(code.lattice.qubitCount)
        zErrors[5] = true
        let round = code.process(xErrors: zeros(code.lattice.qubitCount), zErrors: zErrors)

        #expect(round.anyonVertices.count == 2)
        #expect(round.anyonFaces.isEmpty)
    }

    @Test("The decoder removes a single error without a logical flip")
    func decodeSingleError() {
        var code = ToricCode(size: 3)
        var xErrors = zeros(code.lattice.qubitCount)
        xErrors[0] = true
        let round = code.process(xErrors: xErrors, zErrors: zeros(code.lattice.qubitCount))

        #expect(round.residualXEdges.isEmpty)
        #expect(round.logicalFlips.isEmpty)
        #expect(code.logicalFailures == 0)
    }

    @Test("A full logical X loop flips logical A and is detected")
    func logicalXLoop() {
        var code = ToricCode(size: 3)
        var xErrors = zeros(code.lattice.qubitCount)
        for edge in code.lattice.logicalXEdges(0) { xErrors[edge] = true }

        let round = code.process(xErrors: xErrors, zErrors: zeros(code.lattice.qubitCount))
        #expect(round.anyonFaces.isEmpty)          // a logical has no syndrome
        #expect(round.logicalFlips.x == [true, false])
        #expect(round.logicalFlips.z == [false, false])
    }

    @Test("A full logical Z loop flips logical B and is detected")
    func logicalZLoop() {
        var code = ToricCode(size: 3)
        var zErrors = zeros(code.lattice.qubitCount)
        for edge in code.lattice.logicalZEdges(1) { zErrors[edge] = true }

        let round = code.process(xErrors: zeros(code.lattice.qubitCount), zErrors: zErrors)
        #expect(round.anyonVertices.isEmpty)
        #expect(round.logicalFlips.z == [false, true])
        #expect(round.logicalFlips.x == [false, false])
    }

    @Test("Low error rates correct far better than high ones")
    func monteCarlo() {
        let low = ToricCode.logicalErrorRate(size: 5, errorRate: 0.01, rounds: 100, seed: 42)
        let high = ToricCode.logicalErrorRate(size: 5, errorRate: 0.4, rounds: 100, seed: 42)
        #expect(low < 0.05)
        #expect(high > 0.5)
        #expect(low < high)
    }

    @Test("A threshold sweep returns one sample per size and rate")
    func thresholdSweep() {
        let samples = ToricCode.thresholdSweep(
            sizes: [3, 5],
            errorRates: [0.01, 0.2],
            rounds: 20,
            seed: 3
        )
        #expect(samples.count == 4)
        #expect(Set(samples.map(\.size)) == [3, 5])
        #expect(samples.allSatisfy { (0...1).contains($0.logicalErrorRate) })
    }

    @Test("A phenomenological threshold sweep returns one sample per point")
    func phenomenologicalThresholdSweep() {
        let samples = ToricCode.phenomenologicalThresholdSweep(
            sizes: [3],
            errorRates: [0.01, 0.05],
            trials: 5,
            seed: 4
        )
        #expect(samples.count == 2)
        #expect(samples.allSatisfy { (0...1).contains($0.logicalErrorRate) })
    }
}
