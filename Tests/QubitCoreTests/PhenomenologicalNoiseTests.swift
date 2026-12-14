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
}
