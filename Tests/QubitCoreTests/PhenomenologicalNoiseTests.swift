import Testing
import QubitCore

@Suite("Phenomenological noise")
struct PhenomenologicalNoiseTests {
    @Test("No noise means no logical failures")
    func noNoise() {
        let rate = ToricCode.phenomenologicalLogicalErrorRate(
            size: 3,
            dataErrorRate: 0,
            measurementErrorRate: 0,
            rounds: 3,
            trials: 5,
            seed: 1
        )
        #expect(rate == 0)
    }

    @Test("Logical error rate grows with noise")
    func scaling() {
        let low = ToricCode.phenomenologicalLogicalErrorRate(
            size: 3,
            dataErrorRate: 0.005,
            measurementErrorRate: 0.005,
            rounds: 3,
            trials: 30,
            seed: 2
        )
        let high = ToricCode.phenomenologicalLogicalErrorRate(
            size: 3,
            dataErrorRate: 0.2,
            measurementErrorRate: 0.2,
            rounds: 3,
            trials: 30,
            seed: 2
        )
        #expect(low < 0.1)
        #expect(high > 0.3)
        #expect(low < high)
    }

    @Test("Results are reproducible for a fixed seed")
    func reproducibility() {
        func sample() -> Double {
            ToricCode.phenomenologicalLogicalErrorRate(
                size: 3,
                dataErrorRate: 0.06,
                measurementErrorRate: 0.06,
                rounds: 3,
                trials: 20,
                seed: 9
            )
        }
        #expect(sample() == sample())
    }

    @Test("Circuit-level noise with no faults has no logical failures")
    func circuitLevelNoFaults() {
        let rate = ToricCode.circuitLevelLogicalErrorRate(
            size: 3,
            gateErrorRate: 0,
            rounds: 3,
            trials: 5,
            seed: 1
        )
        #expect(rate == 0)
    }

    @Test("Circuit-level logical error rate grows with gate error rate")
    func circuitLevelScaling() {
        let low = ToricCode.circuitLevelLogicalErrorRate(
            size: 3,
            gateErrorRate: 0.001,
            rounds: 3,
            trials: 20,
            seed: 2
        )
        let high = ToricCode.circuitLevelLogicalErrorRate(
            size: 3,
            gateErrorRate: 0.2,
            rounds: 3,
            trials: 20,
            seed: 2
        )
        #expect(low < 0.2)
        #expect(high > 0.3)
        #expect(low < high)
    }

    @Test("Circuit-level threshold sweep returns one sample per point")
    func circuitLevelThresholdSweep() {
        let samples = ToricCode.circuitLevelThresholdSweep(
            sizes: [3],
            errorRates: [0.001, 0.05],
            trials: 5,
            seed: 1
        )
        #expect(samples.count == 2)
        #expect(samples.allSatisfy { (0...1).contains($0.logicalErrorRate) })
    }
}
