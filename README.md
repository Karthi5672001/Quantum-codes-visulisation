# Qubit3D

A native macOS simulator that visualizes qubit states in 3D.

See [Docs/GUIDE.md](Docs/GUIDE.md) for a tour of every component.

## Status

Milestone 3 - Toric Code Lab with a stabilizer playground:

- Toric code on an L x L torus (L = 3...22, up to 968 physical qubits): 2L²
  physical qubits, 2 logical qubits
- 3D torus view: qubits on edges, anyons on vertices/faces, logical loops,
  error/correction/residual coloring
- Matching decoder, accumulated logical frame, Monte Carlo logical error rate
- Threshold sweep view (Swift Charts): logical error rate vs. physical error
  rate for L = 3, 5, 7, computed off the main thread
- 98-qubit stabilizer playground ("Qubits" view): exact reduced Bloch vectors
  for every physical qubit, Clifford gates, CNOT layer, toric code ground-state
  preparation, and logical X/Z operators with live logical expectations

**CSS code framework** (`QubitCore`)

- `CSSCode` with validated commutation conditions and logical operator pairs
- Generic matching decoder and error-correction engine for graphlike codes
- Repetition, toric, and rotated surface codes behind the same interface
  (surface code verified at exact distance 3 and 5)

Planned: color code, an app UI for choosing codes, noise models,
circuit-level simulation.

## Requirements

- macOS 14+
- Swift 6 toolchain (Command Line Tools are sufficient)

## Run

```sh
make run        # or: swift run Qubit3D
```

## Test

```sh
make test       # or: swift test (see toolchain note below)
```

### Toolchain note

This project is developed against Command Line Tools only (no full Xcode).
In that setup SwiftPM does not pass the Swift Testing macro plugin to the
compiler, so `make test` loads it explicitly. With a full Xcode install,
plain `swift test` works. SwiftUI's newer macros (`@State`, `@Observable`) are
also unavailable under CLT, so the app uses the classic
`ObservableObject`/`@StateObject` wrappers instead.

## Layout

```
Sources/QubitCore   Pure-Swift physics core (no UI dependencies)
Sources/Qubit3D     SwiftUI + SceneKit macOS app
Sources/QubitBench  Dense statevector scale benchmark
Tests/QubitCoreTests
```

## Benchmark

```sh
swift run -c release QubitBench <qubit-count>
```

