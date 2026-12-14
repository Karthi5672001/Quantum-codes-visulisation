import Combine
import QubitCore

final class ToricViewModel: ObservableObject {
    @Published var size = 7 {
        didSet {
            guard size != oldValue else { return }
            resetCode()
        }
    }

    @Published var errorRate = 0.05
    @Published var showLogicalX = true
    @Published var showLogicalZ = true

    @Published private(set) var lastRound: ToricRound?
    @Published private(set) var logicalX: [Bool] = [false, false]
    @Published private(set) var logicalZ: [Bool] = [false, false]
    @Published private(set) var logicalFailures = 0
    @Published private(set) var sampledLogicalErrorRate: Double?

    private var code = ToricCode(size: 7)
    private var rng = SeededGenerator(seed: 0xC0FFEE)

    var qubitCount: Int { code.lattice.qubitCount }

    var visualization: TorusVisualization {
        TorusVisualization(
            size: size,
            xErrorEdges: lastRound?.xErrorEdges ?? [],
            zErrorEdges: lastRound?.zErrorEdges ?? [],
            correctionXEdges: lastRound?.correctionXEdges ?? [],
            correctionZEdges: lastRound?.correctionZEdges ?? [],
            residualXEdges: lastRound?.residualXEdges ?? [],
            residualZEdges: lastRound?.residualZEdges ?? [],
            anyonVertices: lastRound?.anyonVertices ?? [],
            anyonFaces: lastRound?.anyonFaces ?? [],
            showLogicalX: showLogicalX,
            showLogicalZ: showLogicalZ
        )
    }

    func runRound() {
        let round = code.runRound(rate: errorRate, using: &rng)
        lastRound = round
        logicalX = code.logicalX
        logicalZ = code.logicalZ
        logicalFailures = code.logicalFailures
    }

    func sampleLogicalErrorRate(rounds: Int = 200) {
        sampledLogicalErrorRate = ToricCode.logicalErrorRate(
            size: size,
            errorRate: errorRate,
            rounds: rounds,
            seed: 7
        )
    }

    func reset() {
        resetCode()
    }

    private func resetCode() {
        code = ToricCode(size: size)
        rng = SeededGenerator(seed: 0xC0FFEE)
        lastRound = nil
        logicalX = [false, false]
        logicalZ = [false, false]
        logicalFailures = 0
        sampledLogicalErrorRate = nil
    }
}
