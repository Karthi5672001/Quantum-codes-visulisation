# Qubit3D

A native macOS simulator that visualizes qubit states in 3D.

See [Docs/GUIDE.md](Docs/GUIDE.md) for a tour of every component.

## Status

Three interactive labs in one macOS app:

- **Qubit Lab** - full-state views for 1-3 qubits: Bloch register, Q-sphere,
  step-through circuit timeline, presets, JSON import/export, quantum-trajectory
  noise and an exact density-matrix ensemble view, and a 1000-shot measurement
  histogram.
- **Toric Code Lab** - the toric code on a 3D torus up to L=22 (968 physical
  qubits): anyons, matching decoding, logical loops and frame, anyon braiding
  and fusion, a stabilizer inspector, threshold sweeps under code-capacity,
  phenomenological and circuit-level noise, and a ~1000-qubit stabilizer
  playground.
- **CSS Codes Lab** - repetition, rotated surface, Steane and Shor codes as 2D
  lattice diagrams, decoded by matching or BP+OSD, with space-time decoding
  under measurement errors.

Core highlights: dense statevector engine, packed stabilizer simulator,
detector error models, weighted Union-Find with exact matching for small defect
sets, and GF(2) validation of every CSS code. 87 tests.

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

