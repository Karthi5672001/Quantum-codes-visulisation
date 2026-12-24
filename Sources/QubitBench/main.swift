import Foundation
import QubitCore

// Scale benchmarks.
//
//   swift run -c release QubitBench <n>        dense statevector, n qubits
//   swift run -c release QubitBench stab <L>   stabilizer playground, L x L toric lattice
//   swift run -c release QubitBench circuit <L> <p> <trials>
//                                              circuit-level toric logical error
//                                              rate, independent matching vs belief matching

let arguments = CommandLine.arguments.dropFirst()
let numbers = arguments.compactMap { Int($0) }
let clock = ContinuousClock()

func seconds(_ elapsed: Duration) -> Double {
    Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
}

func report(_ label: String, _ elapsed: Duration) {
    print(String(format: "  %-30@ %8.3f s", label as NSString, seconds(elapsed)))
}

if arguments.contains("circuit") {
    let positional = arguments
        .flatMap { $0.split(separator: " ").map(String.init) }
        .filter { $0 != "circuit" }
    let size = positional.first.flatMap { Int($0) } ?? 5
    let rate = positional.first(where: { $0.contains(".") }).flatMap { Double($0) } ?? 0.002
    let trials = positional.count >= 3 ? Int(positional[2]) ?? 100 : 100
    let rounds = max(size, 3)

    print("Circuit-level benchmark: L = \(size), p = \(rate), rounds = \(rounds), trials = \(trials)")

    let lattice = ToricLattice(size: size)
    for zSector in [false, true] {
        let model = ToricCode.mechanismDetectorErrorModel(
            lattice: lattice, rounds: rounds, errorRate: rate, zSector: zSector
        )
        let hyperedges = model.mechanisms.filter { $0.detectors.count != 2 }.count
        print("  \(zSector ? "Z" : "X") sector: \(model.mechanisms.count) mechanisms "
            + "(\(hyperedges) hyperedges), \(model.edges.count) decomposed edges, "
            + "\(model.detectorCount) detectors")
    }

    var start = clock.now
    let independent = ToricCode.circuitLevelLogicalErrorRate(
        size: size, gateErrorRate: rate, rounds: rounds, trials: trials,
        seed: 7, decoder: .independentMatching
    )
    report("independent matching:", start.duration(to: clock.now))
    print("  independent logical error rate: \(independent)")

    start = clock.now
    let belief = ToricCode.circuitLevelLogicalErrorRate(
        size: size, gateErrorRate: rate, rounds: rounds, trials: trials,
        seed: 7, decoder: .beliefMatching(maxIterations: 20)
    )
    report("belief matching:", start.duration(to: clock.now))
    print("  belief-matching logical error rate: \(belief)")
} else if arguments.contains("stab") {
    let size = numbers.first ?? 22
    let qubitCount = 2 * size * size
    print("Stabilizer benchmark: L = \(size), n = \(qubitCount)")

    var state = StabilizerState(qubitCount: qubitCount)
    report("initial blochVectors:", clock.measure { _ = state.blochVectors() })

    for qubit in 0..<qubitCount { state.applyH(qubit) }
    report("after H all:", clock.measure { _ = state.blochVectors() })

    var rng = SeededGenerator(seed: 1)
    for _ in 0..<300 {
        let qubit = Int.random(in: 0..<qubitCount, using: &rng)
        switch Int.random(in: 0..<3, using: &rng) {
        case 0: state.applyH(qubit)
        case 1: state.applyS(qubit)
        default: state.applyCNOT(control: qubit, target: (qubit + 1) % qubitCount)
        }
    }
    report("after 300 Clifford gates:", clock.measure { _ = state.blochVectors() })

    let lattice = ToricLattice(size: size)
    var generators: [PauliTerm] = []
    for vertex in 1..<lattice.vertexCount {
        generators.append(PauliTerm(xEdges: lattice.vertexEdges(vertex)))
    }
    for face in 1..<lattice.faceCount {
        generators.append(PauliTerm(zEdges: lattice.faceEdges(face)))
    }
    generators.append(PauliTerm(zEdges: lattice.logicalZEdges(0)))
    generators.append(PauliTerm(zEdges: lattice.logicalZEdges(1)))
    let codeState = StabilizerState(qubitCount: qubitCount, generators: generators)
    report("code state:", clock.measure { _ = codeState.blochVectors() })
} else {
    let qubitCount = max(1, numbers.first ?? 20)
    let amplitudeCount = 1 << qubitCount
    let gibibytes = Double(amplitudeCount) * 16 / 1_073_741_824

    print("Statevector benchmark")
    print("  qubits:        \(qubitCount)")
    print("  amplitudes:    \(amplitudeCount)")
    print(String(format: "  state memory:  %.2f GiB", gibibytes))
    print("")

    var state = QuantumState(qubitCount: qubitCount)
    report("H on q0:", clock.measure { state.apply(.h, to: 0) })
    report("CNOT q0->q1:", clock.measure { state.applyControlled(.x, control: 0, target: 1) })
    report("S on q\(qubitCount - 1):", clock.measure { state.apply(.s, to: qubitCount - 1) })
    report("X on q\(qubitCount / 2):", clock.measure { state.apply(.x, to: qubitCount / 2) })

    print("")
    print(String(format: "  norm after gates: %.12f", state.totalProbability))
}
