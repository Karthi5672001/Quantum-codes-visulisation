import Testing
import QubitCore

@Suite("Noise channels")
struct NoiseChannelTests {
    @Test("Amplitude damping with gamma 1 relaxes |1> to |0>")
    func fullRelaxation() {
        var state = QuantumState(qubitCount: 1)
        state.apply(.x, to: 0)
        var rng = SeededGenerator(seed: 1)
        state.applyAmplitudeDamping(1, to: 0, using: &rng)
        #expect(abs(state.amplitudes[0].re - 1) < 1e-12)
        #expect(state.amplitudes[1].magnitudeSquared < 1e-12)
    }

    @Test("Channels keep the state normalized")
    func normalization() {
        var rng = SeededGenerator(seed: 2)
        var state = QuantumState(qubitCount: 2)
        state.apply(.h, to: 0)
        state.apply(.t, to: 1)
        for _ in 0..<20 {
            state.applyDepolarizing(0.3, to: 0, using: &rng)
            state.applyAmplitudeDamping(0.3, to: 1, using: &rng)
            state.applyPhaseDamping(0.3, to: 0, using: &rng)
            #expect(abs(state.totalProbability - 1) < 1e-9)
        }
    }

    @Test("Zero-strength channels change nothing")
    func zeroStrength() {
        var state = QuantumState(qubitCount: 1)
        state.apply(.h, to: 0)
        let before = state.amplitudes
        var rng = SeededGenerator(seed: 3)
        state.applyDepolarizing(0, to: 0, using: &rng)
        state.applyAmplitudeDamping(0, to: 0, using: &rng)
        state.applyPhaseDamping(0, to: 0, using: &rng)
        #expect(state.amplitudes == before)
    }

    @Test("Amplitude damping pushes the Bloch vector toward |0> on average")
    func amplitudeDampingTrend() {
        var total = 0.0
        let trials = 100
        for seed in 0..<trials {
            var state = QuantumState(qubitCount: 1)
            state.apply(.h, to: 0)
            var rng = SeededGenerator(seed: UInt64(seed))
            for _ in 0..<4 {
                state.applyAmplitudeDamping(0.3, to: 0, using: &rng)
            }
            total += state.blochVector(of: 0).z
        }
        #expect(total / Double(trials) > 0.5)
    }

    @Test("Phase damping suppresses coherence on average")
    func phaseDampingTrend() {
        var total = 0.0
        let trials = 100
        for seed in 0..<trials {
            var state = QuantumState(qubitCount: 1)
            state.apply(.h, to: 0)
            var rng = SeededGenerator(seed: UInt64(seed))
            state.applyPhaseDamping(0.5, to: 0, using: &rng)
            total += state.blochVector(of: 0).x
        }
        // One branch keeps some coherence (x ~ 0.94), the other loses it (x = 0).
        let average = total / Double(trials)
        #expect(average > 0.5)
        #expect(average < 0.85)
    }

    @Test("Depolarizing with probability 1 applies a Pauli")
    func fullDepolarizing() {
        var state = QuantumState(qubitCount: 1)
        var rng = SeededGenerator(seed: 4)
        state.applyDepolarizing(1, to: 0, using: &rng)
        let vector = state.blochVector(of: 0)
        #expect(abs(abs(vector.z) - 1) < 1e-12 || abs(abs(vector.x) - 1) < 1e-12)
    }
}
