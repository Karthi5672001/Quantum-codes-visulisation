# Qubit3D

A native macOS simulator that visualizes qubit states in 3D.

See [Docs/GUIDE.md](Docs/GUIDE.md) for a tour of every component.

## Status

Three interactive labs in one macOS app:

- **Qubit Lab** - full-state views for 1-3 qubits in a three-column layout
  (controls / visualization / results): Bloch register, Q-sphere, step-through
  circuit timeline, 1-, 2- and 3-qubit gates (CCX, CSWAP, CCZ, Margolus, MAJ,
  Deutsch, CCRz), presets, JSON import/export, quantum-trajectory noise and an
  exact density-matrix ensemble view, entanglement-entropy readout, and a
  1000-shot measurement histogram.
- **Toric Code Lab** - the toric code on a 3D torus up to L=22 (968 physical
  qubits): anyons, matching decoding, logical loops and frame, anyon braiding
  and fusion, a stabilizer inspector, threshold sweeps under code-capacity,
  phenomenological and circuit-level noise, and a ~1000-qubit stabilizer
  playground with a guided demo.
- **CSS Codes Lab** - repetition, rotated surface, Steane `[[7,1,3]]`, Shor
  `[[9,1,3]]`, quantum Hamming `[[15,7,3]]` and hypergraph-product
  Hamming⊗Hamming `[[58,16,3]]` codes as 2D lattice diagrams, decoded by
  matching or BP+OSD, with space-time decoding under measurement errors and a
  scripted error-correction demo.

Core highlights: dense statevector engine, packed stabilizer simulator,
detector error models, belief matching for correlated circuit-level faults,
exact/branch-and-bound matching with weighted Union-Find fallback, BP+OSD
decoding, and GF(2) validation of every CSS code. 108 tests.

## Requirements

- macOS 14+
- Swift 6 toolchain (Command Line Tools are sufficient)

## Run

```sh
make run        # or: swift run Qubit3D
```

## Download / build the app

Releases ship a ready-to-run bundle: download the `.zip` or `.dmg` for your
version from the GitHub Releases page, unzip, and move `Qubit3D.app` to
Applications. The build is ad-hoc signed (not notarized), so on first launch
right-click the app and choose **Open** to get past Gatekeeper.

To build it yourself from source:

```sh
make app        # release build -> dist/Qubit3D.app + Qubit3D-<version>.zip/.dmg
```

The artifact version suffix comes from the latest reachable git tag
(override with `VERSION=x.y.z ./scripts/make_app.sh`).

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

