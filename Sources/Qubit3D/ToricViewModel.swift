import Combine
import QubitCore

enum ToricDisplay: String, CaseIterable, Identifiable {
    case torus = "Torus"
    case qubits = "Qubits"
    case threshold = "Threshold"

    var id: String { rawValue }
}

/// Clifford gates available in the 98-qubit playground.
enum PlaygroundGate: String, CaseIterable, Identifiable {
    case h = "H"
    case s = "S"
    case x = "X"
    case z = "Z"

    var id: String { rawValue }
}

@MainActor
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
    @Published var display: ToricDisplay = .torus

    @Published private(set) var lastRound: ToricRound?
    @Published private(set) var logicalX: [Bool] = [false, false]
    @Published private(set) var logicalZ: [Bool] = [false, false]
    @Published private(set) var logicalFailures = 0
    @Published private(set) var thresholdSamples: [ToricCode.ThresholdSample] = []
    @Published private(set) var isSweeping = false

    @Published var selectedGate: PlaygroundGate = .h
    @Published private(set) var playgroundVectors: [SIMD3<Double>] = []
    @Published private(set) var logicalExpectations: [Int] = [0, 0, 0, 0]

    private var code = ToricCode(size: 7)
    private var rng = SeededGenerator(seed: 0xC0FFEE)
    private var playground: StabilizerState

    init() {
        playground = StabilizerState(qubitCount: 2 * 7 * 7)
        refreshPlayground()
    }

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

    // MARK: - Error correction

    func runRound() {
        let round = code.runRound(rate: errorRate, using: &rng)
        lastRound = round
        logicalX = code.logicalX
        logicalZ = code.logicalZ
        logicalFailures = code.logicalFailures
    }

    func runThresholdSweep(rounds: Int = 200) {
        guard !isSweeping else { return }
        isSweeping = true
        let rates = (0...16).map { Double($0) / 100.0 }
        Task {
            let samples = await Task.detached(priority: .userInitiated) {
                ToricCode.thresholdSweep(
                    sizes: [3, 5, 7],
                    errorRates: rates,
                    rounds: rounds,
                    seed: 0xBEEF
                )
            }.value
            thresholdSamples = samples
            isSweeping = false
        }
    }

    func reset() {
        resetCode()
    }

    // MARK: - 98-qubit playground

    func applyPlaygroundGate(to edge: Int) {
        switch selectedGate {
        case .h: playground.applyH(edge)
        case .s: playground.applyS(edge)
        case .x: playground.applyX(edge)
        case .z: playground.applyZ(edge)
        }
        refreshPlayground()
    }

    func hadamardAll() {
        for qubit in 0..<playground.qubitCount {
            playground.applyH(qubit)
        }
        refreshPlayground()
    }

    func cnotLayer() {
        let lattice = code.lattice
        for y in 0..<size {
            for x in 0..<size {
                playground.applyCNOT(
                    control: lattice.horizontalEdge(x: x, y: y),
                    target: lattice.verticalEdge(x: x, y: y)
                )
            }
        }
        refreshPlayground()
    }

    /// Prepares the toric code ground state |0>_L |0>_L from its generators:
    /// all but one star, all but one plaquette, and the two Z logicals.
    func prepareCodeState() {
        let lattice = code.lattice
        var generators: [PauliTerm] = []
        for vertex in 1..<lattice.vertexCount {
            generators.append(PauliTerm(xEdges: lattice.vertexEdges(vertex)))
        }
        for face in 1..<lattice.faceCount {
            generators.append(PauliTerm(zEdges: lattice.faceEdges(face)))
        }
        generators.append(PauliTerm(zEdges: lattice.logicalZEdges(0)))
        generators.append(PauliTerm(zEdges: lattice.logicalZEdges(1)))

        playground = StabilizerState(qubitCount: lattice.qubitCount, generators: generators)
        refreshPlayground()
    }

    func applyLogicalX(_ index: Int) {
        for edge in code.lattice.logicalXEdges(index) {
            playground.applyX(edge)
        }
        refreshPlayground()
    }

    func applyLogicalZ(_ index: Int) {
        for edge in code.lattice.logicalZEdges(index) {
            playground.applyZ(edge)
        }
        refreshPlayground()
    }

    func resetPlayground() {
        playground = StabilizerState(qubitCount: 2 * size * size)
        refreshPlayground()
    }

    private func refreshPlayground() {
        playgroundVectors = playground.blochVectors()
        let lattice = code.lattice
        logicalExpectations = playground.expectations([
            PauliTerm(xEdges: lattice.logicalXEdges(0)),
            PauliTerm(zEdges: lattice.logicalZEdges(0)),
            PauliTerm(xEdges: lattice.logicalXEdges(1)),
            PauliTerm(zEdges: lattice.logicalZEdges(1)),
        ])
    }

    // MARK: - Reset

    private func resetCode() {
        code = ToricCode(size: size)
        rng = SeededGenerator(seed: 0xC0FFEE)
        lastRound = nil
        logicalX = [false, false]
        logicalZ = [false, false]
        logicalFailures = 0
        playground = StabilizerState(qubitCount: 2 * size * size)
        refreshPlayground()
    }
}
