import Combine
import QubitCore

enum CodeFamily: String, CaseIterable, Identifiable {
    case surface = "Surface"
    case repetition = "Repetition"
    case steane = "Steane"
    case shor = "Shor"
    case hamming = "Hamming"
    case hypergraph = "HGP"

    var id: String { rawValue }
}

@MainActor
final class CSSViewModel: ObservableObject {
    @Published var family: CodeFamily = .surface {
        didSet {
            guard family != oldValue else { return }
            rebuild()
        }
    }

    @Published var distance = 3 {
        didSet {
            guard distance != oldValue else { return }
            rebuild()
        }
    }

    @Published var errorRate = 0.05
    @Published var showLogicalX = true
    @Published var showLogicalZ = true
    @Published var rounds = 3
    @Published var measurementErrorRate = 0.01
    @Published private(set) var spaceTimeSample: Double?
    @Published private(set) var isSampling = false

    @Published private(set) var code: CSSCode
    @Published private(set) var lastRound: CSSRound?
    @Published private(set) var logicalX: [Bool]
    @Published private(set) var logicalZ: [Bool]
    @Published private(set) var logicalFailures = 0
    @Published private(set) var sampledLogicalErrorRate: Double?
    @Published private(set) var isSamplingLogicalRate = false
    @Published private(set) var isDemoRunning = false
    @Published private(set) var demoCaption: String?

    private var engine: CSSErrorCorrection
    private var rng = SeededGenerator(seed: 0xDEC0DE)

    init() {
        let code = CSSCode.surface(distance: 3)
        self.code = code
        engine = CSSErrorCorrection(code: code)
        logicalX = engine.logicalX
        logicalZ = engine.logicalZ
    }

    var codeParameters: String {
        "[[\(code.qubitCount), \(code.logicalQubitCount), \(codeDistance)]]"
    }

    var codeDistance: Int {
        switch family {
        case .surface, .repetition: distance
        case .steane, .shor, .hamming, .hypergraph: 3
        }
    }

    var codeTitle: String {
        switch family {
        case .surface: "Surface code"
        case .repetition: "Repetition code"
        case .steane: "Steane code"
        case .shor: "Shor code"
        case .hamming: "Quantum Hamming code"
        case .hypergraph: "Hypergraph product"
        }
    }

    var codeDescription: String {
        switch family {
        case .surface:
            "Rotated surface code: d² data qubits, distance d."
        case .repetition:
            "Repetition code: n qubits, protects against bit flips."
        case .steane:
            "7-qubit color code: the smallest triangular 6.6.6 code."
        case .shor:
            "9-qubit concatenated code: bit flips inside blocks, phase flips across them."
        case .hamming:
            "[[15, 7, 3]] self-dual CSS code: seven logical qubits from fifteen."
        case .hypergraph:
            "[[58, 16, 3]] hypergraph product of two Hamming codes: a qLDPC family."
        }
    }

    func runRound() {
        lastRound = engine.runRound(rate: errorRate, using: &rng)
        logicalX = engine.logicalX
        logicalZ = engine.logicalZ
        logicalFailures = engine.logicalFailures
    }

    func sampleLogicalErrorRate(rounds: Int = 200) {
        guard !isSamplingLogicalRate else { return }
        isSamplingLogicalRate = true
        let code = self.code
        let rate = errorRate
        Task {
            let sampled = await Task.detached(priority: .userInitiated) {
                CSSErrorCorrection.logicalErrorRate(
                    code: code,
                    errorRate: rate,
                    rounds: rounds,
                    seed: 7
                )
            }.value
            sampledLogicalErrorRate = sampled
            isSamplingLogicalRate = false
        }
    }

    /// Scripted tour: one physical error, then a full logical loop, with a
    /// caption at each step.
    func runDemo() {
        guard !isDemoRunning else { return }
        isDemoRunning = true
        reset()
        demoCaption = "Reset: no errors, every logical frame is I."

        Task {
            try? await Task.sleep(for: .milliseconds(1200))

            var single = [Bool](repeating: false, count: code.qubitCount)
            single[0] = true
            applyDemoRound(
                xErrors: single,
                zErrors: [Bool](repeating: false, count: code.qubitCount)
            )
            demoCaption = "One X error on q0 (cyan): the Z checks containing it light up, and the decoder proposes a correction."

            try? await Task.sleep(for: .milliseconds(1800))

            var loop = [Bool](repeating: false, count: code.qubitCount)
            for qubit in code.logicalX[0] {
                loop[qubit] = true
            }
            applyDemoRound(
                xErrors: loop,
                zErrors: [Bool](repeating: false, count: code.qubitCount)
            )
            demoCaption = "A full logical X̄ loop: no check is violated at all, yet the frame card flipped X̄ - a logical error is invisible to every stabilizer."

            try? await Task.sleep(for: .milliseconds(1800))
            demoCaption = "Done. Use the error slider and Run error-correction round for random noise."
            isDemoRunning = false
        }
    }

    private func applyDemoRound(xErrors: [Bool], zErrors: [Bool]) {
        lastRound = engine.process(xErrors: xErrors, zErrors: zErrors)
        logicalX = engine.logicalX
        logicalZ = engine.logicalZ
        logicalFailures = engine.logicalFailures
    }

    func reset() {
        engine.reset()
        rng = SeededGenerator(seed: 0xDEC0DE)
        lastRound = nil
        logicalX = engine.logicalX
        logicalZ = engine.logicalZ
        logicalFailures = 0
        sampledLogicalErrorRate = nil
        spaceTimeSample = nil
    }

    var supportsSpaceTime: Bool { CSSErrorCorrection.isGraphlike(code) }

    func sampleSpaceTime(trials: Int = 100) {
        guard !isSampling, supportsSpaceTime else { return }
        isSampling = true
        let code = self.code
        let dataRate = errorRate
        let measurementRate = measurementErrorRate
        let rounds = self.rounds
        Task {
            let rate = await Task.detached(priority: .userInitiated) {
                code.spaceTimeLogicalErrorRate(
                    dataErrorRate: dataRate,
                    measurementErrorRate: measurementRate,
                    rounds: rounds,
                    trials: trials,
                    seed: 7
                )
            }.value
            spaceTimeSample = rate
            isSampling = false
        }
    }

    private func rebuild() {
        switch family {
        case .surface:
            code = .surface(distance: distance)
        case .repetition:
            code = .repetition(size: distance)
        case .steane:
            code = .steane()
        case .shor:
            code = .shor()
        case .hamming:
            code = .quantumHamming()
        case .hypergraph:
            code = .hypergraphProduct(.hamming(parityChecks: 3), .hamming(parityChecks: 3))
        }
        engine = CSSErrorCorrection(code: code)
        rng = SeededGenerator(seed: 0xDEC0DE)
        lastRound = nil
        logicalX = engine.logicalX
        logicalZ = engine.logicalZ
        logicalFailures = 0
        sampledLogicalErrorRate = nil
        spaceTimeSample = nil
    }
}
