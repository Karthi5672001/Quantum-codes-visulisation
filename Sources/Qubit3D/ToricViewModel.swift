import AppKit
import Combine
import QubitCore
import UniformTypeIdentifiers

enum ToricDisplay: String, CaseIterable, Identifiable {
    case torus = "Torus"
    case qubits = "Qubits"
    case threshold = "Threshold"

    var id: String { rawValue }
}

enum NoiseMode: String, CaseIterable, Identifiable {
    case codeCapacity = "Code capacity"
    case phenomenological = "Measurement noise"
    case circuitLevel = "Circuit noise"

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

struct InspectedCell: Equatable {
    var x: Int
    var y: Int
}

struct BraidState: Equatable {
    var eVertex: Int
    var mFace: Int
    var step: Int
    var phase: Int
    var fused: Bool
}

enum EdgeStatus {
    case idle
    case xError
    case zError
    case both
    case correction
    case residual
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
    @Published private(set) var logicalState = QuantumState(qubitCount: 2)
    @Published private(set) var logicalFailures = 0
    @Published private(set) var thresholdSamples: [ToricCode.ThresholdSample] = []
    @Published private(set) var isSweeping = false
    @Published var noiseMode: NoiseMode = .codeCapacity {
        didSet {
            guard noiseMode != oldValue else { return }
            thresholdSamples = []
        }
    }

    @Published var selectedGate: PlaygroundGate = .h
    @Published private(set) var playgroundVectors: [SIMD3<Double>] = []
    @Published private(set) var logicalExpectations: [Int] = [0, 0, 0, 0]
    @Published private(set) var isDemoRunning = false
    @Published private(set) var demoCaption: String?

    @Published private(set) var inspectedCell: InspectedCell?
    @Published private(set) var braid: BraidState?
    @Published private(set) var braidMessage: String?
    @Published private(set) var isBraiding = false

    private var code = ToricCode(size: 7)
    private var rng = SeededGenerator(seed: 0xC0FFEE)
    private var playground: StabilizerState

    init() {
        playground = StabilizerState(qubitCount: 2 * 7 * 7)
        refreshPlayground()
    }

    var qubitCount: Int { code.lattice.qubitCount }

    var logicalQSphereEntries: [QSphereEntry] { logicalState.qSphereEntries() }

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
            showLogicalZ: showLogicalZ,
            braidEVertex: braid?.eVertex,
            braidMFace: braid?.mFace,
            braidFused: braid?.fused ?? false
        )
    }

    // MARK: - Error correction

    func runRound() {
        let round = code.runRound(rate: errorRate, using: &rng)
        lastRound = round
        logicalX = code.logicalX
        logicalZ = code.logicalZ
        logicalFailures = code.logicalFailures

        for index in 0..<2 {
            if round.logicalFlips.x[index] { logicalState.apply(.x, to: index) }
            if round.logicalFlips.z[index] { logicalState.apply(.z, to: index) }
        }
    }

    func runThresholdSweep() {
        guard !isSweeping else { return }
        isSweeping = true
        let mode = noiseMode
        Task {
            let samples = await Task.detached(priority: .userInitiated) {
                switch mode {
                case .codeCapacity:
                    ToricCode.thresholdSweep(
                        sizes: [3, 5, 7],
                        errorRates: (0...16).map { Double($0) / 100.0 },
                        rounds: 200,
                        seed: 0xBEEF
                    )
                case .phenomenological:
                    ToricCode.phenomenologicalThresholdSweep(
                        sizes: [3, 5, 7],
                        errorRates: (0...16).map { Double($0) * 0.005 },
                        trials: 100,
                        seed: 0xBEEF
                    )
                case .circuitLevel:
                    ToricCode.circuitLevelThresholdSweep(
                        sizes: [3, 5, 7],
                        errorRates: (0...16).map { Double($0) * 0.0025 },
                        trials: 60,
                        seed: 0xBEEF
                    )
                }
            }.value
            thresholdSamples = samples
            isSweeping = false
        }
    }

    /// Writes the threshold sweep samples to a CSV file chosen by the user.
    func exportThresholdSamples() {
        guard !thresholdSamples.isEmpty else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "threshold-sweep.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        var csv = "lattice_size,physical_error_rate,logical_error_rate\n"
        for sample in thresholdSamples {
            csv += "\(sample.size),\(sample.errorRate),\(sample.logicalErrorRate)\n"
        }
        try? csv.write(to: url, atomically: true, encoding: .utf8)
    }

    func reset() {
        resetCode()
    }

    // MARK: - Stabilizer inspector

    func inspect(cellX: Int, cellY: Int) {
        inspectedCell = InspectedCell(x: code.lattice.wrap(cellX), y: code.lattice.wrap(cellY))
    }

    func clearInspector() {
        inspectedCell = nil
    }

    var inspectedStarEdges: [Int] {
        guard let cell = inspectedCell else { return [] }
        return code.lattice.vertexEdges(code.lattice.vertex(x: cell.x, y: cell.y))
    }

    var inspectedPlaquetteEdges: [Int] {
        guard let cell = inspectedCell else { return [] }
        return code.lattice.faceEdges(code.lattice.face(x: cell.x, y: cell.y))
    }

    var inspectedStarValue: Int {
        guard let cell = inspectedCell, let round = lastRound else { return 1 }
        return round.vertexSyndromes[code.lattice.vertex(x: cell.x, y: cell.y)] ? -1 : 1
    }

    var inspectedPlaquetteValue: Int {
        guard let cell = inspectedCell, let round = lastRound else { return 1 }
        return round.faceSyndromes[code.lattice.face(x: cell.x, y: cell.y)] ? -1 : 1
    }

    func edgeStatus(_ edge: Int) -> EdgeStatus {
        guard let round = lastRound else { return .idle }
        if round.residualX[edge] || round.residualZ[edge] { return .residual }
        if round.correctionX[edge] || round.correctionZ[edge] { return .correction }
        let x = round.xErrors[edge]
        let z = round.zErrors[edge]
        if x && z { return .both }
        if x { return .xError }
        if z { return .zError }
        return .idle
    }

    func edgeName(_ edge: Int) -> String {
        let (x, y) = code.lattice.edgeCoordinates(edge)
        return (edge % 2 == 0 ? "h" : "v") + "\(x)\(y)"
    }

    // MARK: - Anyon braiding

    func startBraid() {
        guard !isBraiding else { return }
        let center = code.lattice.vertex(x: size / 2, y: size / 2)
        braid = BraidState(
            eVertex: center,
            mFace: code.lattice.face(x: size / 2, y: size / 2),
            step: 0,
            phase: 1,
            fused: false
        )
        braidMessage = "m sits on the face next to e."
    }

    func animateBraid() {
        guard braid != nil, !isBraiding else { return }
        isBraiding = true
        Task {
            for _ in 0..<8 {
                stepBraid()
                try? await Task.sleep(for: .milliseconds(260))
            }
            isBraiding = false
        }
    }

    func fuseAnyons() {
        guard var current = braid, !current.fused else { return }
        current.fused = true
        braid = current
        braidMessage = "e × m = ψ - the pair fused into one anyon."
    }

    func clearBraid() {
        guard !isBraiding else { return }
        braid = nil
        braidMessage = nil
    }

    private func stepBraid() {
        guard var current = braid, !current.fused else { return }
        current.step += 1
        let (vx, vy) = code.lattice.vertexCoordinates(current.eVertex)
        let ring = [
            (vx, vy), (vx + 1, vy), (vx + 1, vy + 1), (vx, vy + 1),
            (vx - 1, vy + 1), (vx - 1, vy), (vx - 1, vy - 1), (vx, vy - 1),
        ]
        let index = current.step % ring.count
        current.mFace = code.lattice.face(x: ring[index].0, y: ring[index].1)

        if current.step % ring.count == 0 {
            current.phase = -current.phase
            braidMessage = "Full loop: braiding phase \(current.phase > 0 ? "+1" : "−1") (mutual semions)."
        } else {
            braidMessage = "m at \(index + 1)/8 around e."
        }
        braid = current
    }

    // MARK: - Stabilizer playground (one Bloch vector per physical qubit)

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

    /// Scripted tour of the Qubits view: purity -> entanglement -> code state ->
    /// logical operator, with a caption at each step.
    func runDemo() {
        guard !isDemoRunning else { return }
        isDemoRunning = true
        resetPlayground()
        demoCaption = "Start: every qubit is pure - all arrows point up."

        Task {
            try? await Task.sleep(for: .milliseconds(1200))
            hadamardAll()
            demoCaption = "Hadamard: every arrow swings to the equator."

            try? await Task.sleep(for: .milliseconds(1200))
            cnotLayer()
            demoCaption = "CNOT layer: entanglement spreads and arrows start collapsing into dots."

            try? await Task.sleep(for: .milliseconds(1200))
            prepareCodeState()
            demoCaption = "Toric code ground state: every local arrow is gone - all qubits are maximally mixed."

            try? await Task.sleep(for: .milliseconds(1600))
            applyLogicalX(0)
            demoCaption = "Logical X̄_A: nothing changes locally, but ⟨Z̄_A⟩ flipped. Logical information lives in correlations."

            try? await Task.sleep(for: .milliseconds(1600))
            demoCaption = "Done. Try the gates yourself, or run the demo again."
            isDemoRunning = false
        }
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
        inspectedCell = nil
        braid = nil
        braidMessage = nil
        logicalState = QuantumState(qubitCount: 2)
        playground = StabilizerState(qubitCount: 2 * size * size)
        refreshPlayground()
    }
}
