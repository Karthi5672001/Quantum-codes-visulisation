# Qubit3D Guide

Qubit3D is a native macOS simulator for quantum states and quantum error-correcting codes. It has two simulation engines - a dense statevector engine for small systems and a stabilizer/Pauli engine for large ones - and three interactive labs built on top of them.

## Quick start

```sh
cd ~/Qubit3D
make run          # build and open the app
make test         # run the test suite
```

The app opens one window with three labs in the top bar: **Qubit Lab**, **Toric Code** and **CSS Codes**.

## Repository layout

```
Sources/QubitCore    Simulation engine (no UI dependencies)
Sources/Qubit3D      SwiftUI + SceneKit macOS app
Sources/QubitBench   Command-line scale benchmark
Tests/QubitCoreTests Unit tests
Packaging            Info.plist, app icon and its generator
scripts              make_app.sh (builds the .app bundle, zip and DMG)
Docs                 This guide
```

---

# 1. QubitCore - the simulation engine

## 1.1 Dense quantum states

| File | Functionality |
|---|---|
| `Complex.swift` | Complex-number arithmetic: add, multiply, divide, conjugate, magnitude, Euler form. |
| `Gates.swift` | The six single-qubit gates `X Y Z H S T` and their 2x2 unitary matrices. Codable, so circuits can be saved. |
| `QuantumState.swift` | A dense statevector of `2^n` complex amplitudes. Applies single-qubit and controlled gates, applies an arbitrary unitary to any qubit list, computes measurement probabilities, samples measurement outcomes, and returns reduced Bloch vectors for any qubit (via the partial trace). |
| `MultiQubitGate.swift` | Three-qubit gates - Toffoli (CCX), Fredkin (CSWAP), CCZ, Margolus, majority (MAJ), Deutsch `D(θ)` and `CCRz(θ)` - as explicit 8x8 matrices, plus single-qubit `RotationAxis` (X/Y/Z) rotations. Used by the Qubit Lab at 3 qubits. |
| `Entanglement.swift` | Schmidt coefficients and von Neumann entanglement entropy (in bits) across a bipartition, via the Gram matrix of the reshaped statevector. Supports splits whose smaller side is a single qubit (always true for 1-3 qubit registers); also a density-matrix `entanglementEntropy(of:)` from the reduced Bloch vector. |
| `QSphere.swift` | Projects a state onto Q-sphere entries (amplitude, probability, phase, Hamming weight) and formats MSB-first bit strings. |
| `DensityMatrix.swift` | Mixed states as dense density matrices: unitary gates, exact noise channels (depolarizing, T1, T2), reduced Bloch vectors and measurement sampling. Used for the Qubit Lab's ensemble view. |
| `NoiseChannels.swift` | Quantum-trajectory noise: depolarizing, amplitude damping (T1) and phase damping (T2). Each trajectory stays normalized. |

This engine is limited by memory: `2^n` amplitudes at 16 bytes each. It is used for the Qubit Lab's full-state views and for the small-system tests.

## 1.2 Stabilizer simulation

| File | Functionality |
|---|---|
| `StabilizerState.swift` | Pure stabilizer states on `n` qubits, described by `n` commuting Pauli generators packed into `UInt64` words. Supports H, S, X, Z, CNOT; construction from an arbitrary generator list; Pauli expectation values; and exact reduced Bloch vectors. |

This is what makes 1000+ qubits tractable: the state is `O(n^2)` bits instead of `2^n` amplitudes. The same engine powers the Toric Code tab's "Qubits" playground.

## 1.3 The toric code

| File | Functionality |
|---|---|
| `ToricLattice.swift` | The `L x L` torus combinatorics: `2L^2` qubits on edges, X-type checks on vertices, Z-type checks on faces, plus the four logical operators (two X/Z pairs). |
| `ToricCode.swift` | Error-correction rounds on the toric code: injects X/Z errors, computes syndromes, decodes, tracks the accumulated logical Pauli frame, and runs Monte Carlo error-rate sweeps. |
| `UnionFindDecoder.swift` | The matching decoder, in three tiers: exact bitmask DP (<= 12 defects), bounded branch-and-bound search (up to 40 defects), then weighted Union-Find as the fallback. |
| `DetectorErrorModel.swift` | Builds detector error models from the syndrome-extraction circuit: enumerates every gate/measurement/reset fault, propagates it as a Pauli frame, and records which detectors flip and what data error remains. Produces both the decomposed per-edge DEM and the mechanism-level DEM (hyperedges with graphlike decompositions) used by belief matching. |
| `BeliefMatching.swift` | Belief-matching decoder (Higgott & Gidney, PRX 2023): sum-product BP over the mechanism-detector factor graph; if the BP hard decision satisfies the syndrome it is used directly, otherwise a matching graph is built with edge probabilities summed from BP marginals and decoded by matching. |
| `SpaceTimeNoise.swift` | Runs repeated noisy rounds and decodes them in space-time (syndromes over time, with data and measurement edges). Provides the phenomenological and circuit-level noise models, including the extraction circuit and its fault simulation. Circuit-level decoding defaults to belief matching (`CircuitLevelDecoder.beliefMatching`); `.independentMatching` selects the older per-edge matching for comparison. |

## 1.4 CSS codes

| File | Functionality |
|---|---|
| `CSSCode.swift` | A validated CSS code: X/Z checks as qubit sets, logical operator pairs, and constructors for the repetition, toric, rotated surface, Steane `[[7,1,3]]`, Shor `[[9,1,3]]` and quantum Hamming `[[15,7,3]]` codes, plus a hypergraph-product constructor (Hamming⊗Hamming gives `[[58,16,3]]`). Logical operators are synthesized generically by a GF(2) quotient basis. The initializer enforces all commutation conditions. |
| `CSSDecoder.swift` | Matching decoder for graphlike codes, the `CSSErrorCorrection` engine that runs rounds and tracks the logical frame, and automatic decoder selection. |
| `CSSSpaceTime.swift` | Repeated noisy rounds for any graphlike CSS code, decoded over space and time (data and measurement errors). |
| `BPOSDDecoder.swift` | Belief propagation (min-sum) plus OSD post-processing. Works for any CSS code, including color codes where a qubit touches three checks. Small solution spaces are searched exhaustively. |

## 1.5 Support

| File | Functionality |
|---|---|
| `SeededGenerator.swift` | SplitMix64 deterministic RNG, so every experiment is reproducible from a seed. |

---

# 2. Qubit3D - the macOS app

`main.swift` is an AppKit shell hosting SwiftUI and SceneKit. `ContentView.swift` owns the three lab view models and the top-bar switcher.

## 2.1 Qubit Lab

For 1-3 qubits, showing the *full* quantum state.

| File | Functionality |
|---|---|
| `QubitLabView.swift` | Three-column layout: left rail (inputs) holds register size, active qubit, the 1-, 2- and 3-qubit gate palettes with the θ slider, circuit presets/import/export and noise controls; the center holds the Bloch register (with the circuit timeline strip) and the Q-sphere; the right rail (outputs) holds the 1000-shot measurement histogram, amplitudes/populations, local purity, entanglement entropy per qubit and reset. |
| `QubitViewModel.swift` | The circuit model: an ordered list of operations with a cursor. The state is recomputed by replaying the circuit prefix, so you can step backward and forward. Also applies noise per operation and samples measurements. |
| `BlochSphereView.swift`, `BlochSphereScene.swift`, `BlochSphereNode.swift` | One Bloch sphere in SceneKit: axes, labels, rings and an animated state arrow. |
| `RegisterView.swift`, `RegisterScene.swift` | A row of Bloch spheres, one per qubit. |
| `QSphereView.swift`, `QSphereScene.swift` | The Q-sphere: one node per basis state, latitude by Hamming weight, radius by amplitude, size by probability, color by phase. |
| `BlochGrid.swift` | A 2D lattice grid of mini Bloch vectors, used for the ~1000-qubit stabilizer playground in the Toric Code tab. |
| `PhasePalette.swift` | Maps a phase in radians to a color (used in 3D and in the legend). |
| `SceneSupport.swift` | Shared SceneKit setup: camera, lights, text nodes and the SCNView configuration. |

**How to use it:** pick a gate to append it to the circuit on the active qubit; the transport controls step or play through the circuit. Presets load well-known circuits. At 3 qubits, the multi-qubit gates (CCX/CSWAP/CCZ/Margolus/MAJ/Deutsch/CCRz) appear with the selected qubit as target (or CSWAP control), and the θ slider sets the parameterized gates' angle. Noise sliders apply a quantum-trajectory channel after each gate; enabling **Density matrix (ensemble)** applies the channels exactly instead, so the Bloch arrows show smooth decoherence (the table then shows populations). "Sample 1000 shots" draws a measurement histogram from the current state. The **Entanglement** readout shows `S(q|rest)` in bits per qubit (1 bit = maximally entangled with the rest, 0 = separable).

## 2.2 Toric Code Lab

| File | Functionality |
|---|---|
| `ToricCodeView.swift` | Sidebar (lattice size, error rate, round controls, logical frame, anyon braiding, stabilizer inspector) and the main panel with three display modes. |
| `ToricViewModel.swift` | Drives the toric code, the stabilizer playground, the braid demo, the inspector and the threshold sweeps. |
| `TorusView.swift` | Hosts the torus scene and turns clicks on the surface back into lattice cell coordinates for the inspector. |
| `TorusScene.swift` | Builds the 3D torus: translucent surface, lattice lines, one marker per qubit, logical-operator rings, anyons, and the braiding anyons. |
| `TorusPalette.swift` | Shared colors for errors, corrections, residuals, anyons and logical loops. |

**Display modes:**
- **Torus** - the code on a 3D torus. Run a round to inject errors: qubits color by X/Z error, correction and residual; anyons appear on violated stars/plaquettes; logical loops can be toggled. Click the surface to inspect a star and plaquette. The anyon panel braids m around e and fuses them into psi.
- **Qubits** - the stabilizer playground: a lattice grid of mini Bloch vectors for every physical qubit. Apply Clifford gates, a CNOT layer, or prepare the toric code ground state, then apply logical X/Z operators and watch the logical expectations change while no local arrow does. **Run demo** plays the whole sequence automatically with a caption per step: purity → Hadamards → CNOT entanglement → code state (every qubit maximally mixed) → logical `X̄_A` flip.
- **Threshold** - Monte Carlo sweeps of logical error rate against physical error rate, under code-capacity, phenomenological or circuit-level noise. Below the crossing, larger codes are better; above it they are worse. The CSV can be exported.

## 2.3 CSS Codes

| File | Functionality |
|---|---|
| `CSSLabView.swift` | Sidebar and lattice panel for the planar CSS codes. |
| `CSSViewModel.swift` | Holds the selected code family, runs rounds and tracks the logical frame. |
| `LatticeView.swift` | Draws each code as a 2D lattice diagram: data qubits as dots, X/Z checks as squares with spokes, violated checks highlighted, errors/corrections/residuals colored, logical operators dashed. |

Families: **Surface** (rotated, distance 3/5/7), **Repetition**, **Steane** (`[[7,1,3]]` color code), **Shor** (`[[9,1,3]]`), **Hamming** (quantum Hamming `[[15,7,3]]`, k=7) and **HGP** (hypergraph product of Hamming codes, `[[58,16,3]]`). Run a round to see the decoder's work; the logical frame cards show accumulated X/Z flips. **Run demo** injects a single X error (checks light up, decoder corrects) and then a full logical `X̄` loop (no check violated, yet the frame flips). The **Space-time** panel runs repeated noisy rounds with measurement errors for graphlike codes (rounds, measurement-error slider, sampled logical rate).

---

# 3. QubitBench - scale benchmark

```sh
swift run -c release QubitBench 28        # dense statevector, 28 qubits
swift run -c release QubitBench stab 22   # stabilizer playground, L = 22 (968 qubits)
swift run -c release QubitBench circuit 5 0.002 200   # circuit-level logical rates: independent vs belief matching
```

Dense mode reports memory and gate times; `stab` mode reports Bloch-vector computation times.

---

# 4. Tests

`make test` runs 108 tests in 15 suites:

- `ComplexTests`, `QuantumStateTests`, `QSphereTests` - dense engine, gates, Bloch vectors, sampling
- `MultiQubitGateTests` - Toffoli/Fredkin/CCZ/Margolus/MAJ/Deutsch/CCRz unitarity and action, rotations
- `EntanglementTests` - Schmidt coefficients and entropy for Bell/GHZ/W states
- `DensityMatrixTests` - exact channels, gate equivalence with the statevector engine, measurement
- `NoiseChannelTests` - channel normalization and statistical behavior
- `StabilizerStateTests` - stabilizer engine, toric ground state, cross-check against the dense engine
- `ToricCodeTests` - lattice incidence, logical algebra, decoder, Monte Carlo
- `CSSCodeTests` - CSS framework, surface-code exact distance (d=3,5), Steane/Shor/Hamming/HGP parameters, decoder validity, Union-Find
- `BPOSDDecoderTests` - color-code correction, decoder selection, space-time decoding
- `PhenomenologicalNoiseTests` - noise models and threshold sampling
- `BeliefMatchingTests` - BP hyperedge recovery, DEM decomposition property, belief-vs-independent circuit-level comparison

---

# 5. Conventions and limits

- Qubit `0` is the least-significant bit of the basis-state index.
- Bloch `(x, y, z)` maps to SceneKit `(x, z, y)`, so the computational axis points up.
- Pauli operators carry an explicit phase: `i^p * X^x * Z^z`.
- A logical qubit `i` is the pair `(X_i, Z_i)`; a flip is detected by odd overlap of the residual error with the *other* logical operator.

| Representation | Practical limit |
|---|---|
| Dense statevector | ~25-30 qubits (16 GiB at 30) |
| Q-sphere visual | ~10-12 qubits |
| Stabilizer state | 1000+ qubits (interactive) |
| Toric code / decoder | tens of thousands of physical qubits |
| 3D torus visual | ~2000-3000 markers (L <= 22 in the UI) |

Known limits:

- The matching decoder is exact bitmask DP for ≤12 defects and bounded branch-and-bound up to 40 defects, with weighted Union-Find as the fallback; there is no full Blossom MWPM implementation.
- Circuit-level decoding uses belief matching over the single-fault mechanism DEM (`QubitBench circuit <L> <p> <trials>` races it against independent-edge matching; at L=5, p=0.4% it cuts the logical rate from 7.7% to 5.7%). Remaining conservatism: the DEM is built from single faults only, and the X/Z sectors are decoded independently, so cross-sector correlations (e.g. from Y faults) are not modeled.
- CSS families are limited to those listed in §2.3. General triangular color-code patches beyond the Steane code, a color-code restriction decoder, and heavy-hex (subsystem/gauge) codes are not implemented.

# 6. Toolchain notes

- Developed against Command Line Tools only; SwiftPM builds the app as a plain executable.
- Under CLT, SwiftPM does not pass the Swift Testing macro plugin, so `make test` loads it explicitly. With full Xcode, plain `swift test` works.
- SwiftUI's newer macros (`@State`, `@Observable`) are unavailable under CLT, so the app uses `ObservableObject`/`@StateObject` instead.
- The `ld: warning: search path ... not found` lines during builds are harmless CLT linker notices.
- **Packaging:** `make app` runs `scripts/make_app.sh`: builds the release executable, assembles `dist/Qubit3D.app` from `Packaging/Info.plist` + `Packaging/Icon.icns` (regenerable with `Packaging/make_icon.swift`), ad-hoc signs it (`codesign --sign -`; not notarized, so first launch needs right-click → Open), and writes `Qubit3D-<version>-macOS.zip` and `.dmg` into `dist/`. The version string is the latest reachable git tag without the `v` prefix, or `$VERSION` if set.
