import Foundation
import QubitCore

// Dense statevector scale benchmark: measures real gate costs at a given
// qubit count. Run with `swift run -c release QubitBench <n>`.

let arguments = CommandLine.arguments.dropFirst()
let qubitCount = max(1, Int(arguments.first ?? "20") ?? 20)
let amplitudeCount = 1 << qubitCount
let gibibytes = Double(amplitudeCount) * 16 / 1_073_741_824

print("QubitBench")
print("  qubits:        \(qubitCount)")
print("  amplitudes:    \(amplitudeCount)")
print(String(format: "  state memory:  %.2f GiB", gibibytes))
print("")

let clock = ContinuousClock()

var state = QuantumState(qubitCount: qubitCount)

func report(_ label: String, _ elapsed: Duration) {
    let seconds = Double(elapsed.components.attoseconds) / 1e18
        + Double(elapsed.components.seconds)
    print(String(format: "  %-18@ %8.3f s", label as NSString, seconds))
}

report("H on q0:", clock.measure { state.apply(.h, to: 0) })
report("CNOT q0→q1:", clock.measure { state.applyControlled(.x, control: 0, target: 1) })
report("S on q\(qubitCount - 1):", clock.measure { state.apply(.s, to: qubitCount - 1) })
report("X on q\(qubitCount / 2):", clock.measure { state.apply(.x, to: qubitCount / 2) })

print("")
print(String(format: "  norm after gates: %.12f", state.totalProbability))
