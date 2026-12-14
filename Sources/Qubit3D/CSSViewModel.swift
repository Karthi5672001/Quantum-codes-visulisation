import Combine
import QubitCore

enum CodeFamily: String, CaseIterable, Identifiable {
    case surface = "Surface"
    case repetition = "Repetition"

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

    @Published private(set) var code: CSSCode
    @Published private(set) var lastRound: CSSRound?
    @Published private(set) var logicalX: [Bool]
    @Published private(set) var logicalZ: [Bool]
    @Published private(set) var logicalFailures = 0
    @Published private(set) var sampledLogicalErrorRate: Double?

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
        "[[\(code.qubitCount), \(code.logicalQubitCount), \(distance)]]"
    }

    var codeDescription: String {
        switch family {
        case .surface:
            "Rotated surface code: d² data qubits, distance d."
        case .repetition:
            "Repetition code: n qubits, protects against bit flips."
        }
    }

    func runRound() {
        lastRound = engine.runRound(rate: errorRate, using: &rng)
        logicalX = engine.logicalX
        logicalZ = engine.logicalZ
        logicalFailures = engine.logicalFailures
    }

    func sampleLogicalErrorRate(rounds: Int = 200) {
        sampledLogicalErrorRate = CSSErrorCorrection.logicalErrorRate(
            code: code,
            errorRate: errorRate,
            rounds: rounds,
            seed: 7
        )
    }

    func reset() {
        engine.reset()
        rng = SeededGenerator(seed: 0xDEC0DE)
        lastRound = nil
        logicalX = engine.logicalX
        logicalZ = engine.logicalZ
        logicalFailures = 0
        sampledLogicalErrorRate = nil
    }

    private func rebuild() {
        code = family == .surface ? .surface(distance: distance) : .repetition(size: distance)
        engine = CSSErrorCorrection(code: code)
        rng = SeededGenerator(seed: 0xDEC0DE)
        lastRound = nil
        logicalX = engine.logicalX
        logicalZ = engine.logicalZ
        logicalFailures = 0
        sampledLogicalErrorRate = nil
    }
}
