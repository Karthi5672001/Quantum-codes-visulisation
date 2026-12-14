import Foundation

extension QuantumState {
    /// Probability that `qubit` would be measured in |1>.
    public func probabilityOfOne(of qubit: Int) -> Double {
        precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
        let mask = 1 << qubit
        var total = 0.0
        for index in 0..<dimension where index & mask != 0 {
            total += amplitudes[index].magnitudeSquared
        }
        return total
    }

    /// Depolarizing channel sampled as a quantum trajectory: with probability
    /// `probability`, one of X, Y or Z is applied uniformly at random.
    public mutating func applyDepolarizing(
        _ probability: Double,
        to qubit: Int,
        using rng: inout SeededGenerator
    ) {
        precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
        precondition((0...1).contains(probability), "Probability must be in 0...1")
        guard probability > 0 else { return }
        guard Double.random(in: 0..<1, using: &rng) < probability else { return }
        switch Int.random(in: 0..<3, using: &rng) {
        case 0: apply(.x, to: qubit)
        case 1: apply(.y, to: qubit)
        default: apply(.z, to: qubit)
        }
    }

    /// Amplitude damping (T1 relaxation) sampled as a quantum trajectory.
    ///
    /// With probability `gamma * P(1)` the qubit decays to |0>, otherwise the
    /// |1> component is suppressed coherently; the result is renormalized.
    public mutating func applyAmplitudeDamping(
        _ gamma: Double,
        to qubit: Int,
        using rng: inout SeededGenerator
    ) {
        precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
        precondition((0...1).contains(gamma), "Gamma must be in 0...1")
        guard gamma > 0 else { return }

        let oneProbability = probabilityOfOne(of: qubit)
        guard oneProbability > 0 else { return }

        let decayProbability = gamma * oneProbability
        let mask = 1 << qubit

        if Double.random(in: 0..<1, using: &rng) < decayProbability {
            // K1 branch: move the |1> population to |0> with amplitude sqrt(gamma).
            let decay = gamma.squareRoot()
            for index in 0..<dimension where index & mask != 0 {
                amplitudes[index ^ mask] = amplitudes[index] * Complex(decay)
                amplitudes[index] = .zero
            }
            renormalize(by: decayProbability.squareRoot())
        } else {
            // K0 branch: coherently suppress the |1> component.
            let survival = (1 - gamma).squareRoot()
            for index in 0..<dimension where index & mask != 0 {
                amplitudes[index] = amplitudes[index] * Complex(survival)
            }
            renormalize(by: (1 - decayProbability).squareRoot())
        }
    }

    /// Phase damping (T2 dephasing) sampled as a quantum trajectory.
    ///
    /// With probability `gamma * P(1)` the |0> component is lost, otherwise
    /// the |1> component is suppressed coherently; the result is renormalized.
    public mutating func applyPhaseDamping(
        _ gamma: Double,
        to qubit: Int,
        using rng: inout SeededGenerator
    ) {
        precondition((0..<qubitCount).contains(qubit), "Qubit index out of range")
        precondition((0...1).contains(gamma), "Gamma must be in 0...1")
        guard gamma > 0 else { return }

        let oneProbability = probabilityOfOne(of: qubit)
        guard oneProbability > 0 else { return }

        let dampingProbability = gamma * oneProbability
        let mask = 1 << qubit

        if Double.random(in: 0..<1, using: &rng) < dampingProbability {
            // K1 branch: keep only the |1> component, scaled by sqrt(gamma).
            let decay = gamma.squareRoot()
            for index in 0..<dimension {
                if index & mask == 0 {
                    amplitudes[index] = .zero
                } else {
                    amplitudes[index] = amplitudes[index] * Complex(decay)
                }
            }
            renormalize(by: dampingProbability.squareRoot())
        } else {
            // K0 branch: coherently suppress the |1> component.
            let survival = (1 - gamma).squareRoot()
            for index in 0..<dimension where index & mask != 0 {
                amplitudes[index] = amplitudes[index] * Complex(survival)
            }
            renormalize(by: (1 - dampingProbability).squareRoot())
        }
    }

    private mutating func renormalize(by norm: Double) {
        guard norm > 0 else { return }
        let divisor = Complex(norm)
        for index in amplitudes.indices {
            amplitudes[index] = amplitudes[index] / divisor
        }
    }
}
