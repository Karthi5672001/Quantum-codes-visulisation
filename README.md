# Qubit3D

A native macOS simulator that visualizes qubit states in 3D.

## Status

Milestone 2 - multi-qubit register and Q-sphere:

- 1-3 qubit register with one Bloch sphere per qubit (SceneKit)
- Q-sphere showing every basis state: latitude by Hamming weight, radius by
  amplitude, color by phase, size by probability
- Single-qubit gates on the active qubit, CNOT/CZ, and a Bell-state preset
- Live amplitudes, probabilities, phases and local purity readout

Planned: Toric Code Lab (anyons, decoding, logical operators, braiding,
threshold sweep).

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
Tests/QubitCoreTests
```
