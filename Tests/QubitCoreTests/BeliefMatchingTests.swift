import Foundation
import Testing
import QubitCore

@Suite("Belief matching")
struct BeliefMatchingTests {
    /// Two graphlike mechanisms and one hyperedge covering all three
    /// detectors; the hyperedge has the highest prior.
    private func handcraftedModel() -> MechanismDetectorErrorModel {
        func bits(_ values: [Bool]) -> [Bool] { values }
        let mechanisms = [
            DetectorMechanism(
                detectors: [0, 1], probability: 0.01, dataError: bits([true, false]),
                decomposition: [MechanismEdge(detectors: [0, 1], dataError: bits([true, false]))]
            ),
            DetectorMechanism(
                detectors: [1, 2], probability: 0.01, dataError: bits([false, true]),
                decomposition: [MechanismEdge(detectors: [1, 2], dataError: bits([false, true]))]
            ),
            DetectorMechanism(
                detectors: [0, 1, 2], probability: 0.10, dataError: bits([true, true]),
                decomposition: [
                    MechanismEdge(detectors: [0, 1], dataError: bits([true, false])),
                    MechanismEdge(detectors: [2], dataError: bits([false, true])),
                ]
            ),
        ]
        return MechanismDetectorErrorModel(detectorCount: 3, qubitCount: 2, mechanisms: mechanisms)
    }

    @Test("BP recovers a single hyperedge fault")
    func hyperedgeRecovery() {
        let model = handcraftedModel()
        let syndrome = [true, true, true]
        let result = model.beliefPropagation(for: syndrome)
        #expect(result.converged)
        #expect(result.decision == [false, false, true])
        #expect(result.marginals[2] > 0.5)
        #expect(model.correction(for: syndrome) == [true, true])
    }

    @Test("BP recovers a single graphlike fault")
    func graphlikeRecovery() {
        let model = handcraftedModel()
        #expect(model.correction(for: [true, true, false]) == [true, false])
        #expect(model.correction(for: [false, false, false]) == [false, false])
    }

    @Test("Mechanism decompositions XOR to the mechanism detector pattern")
    func decompositionProperty() {
        let lattice = ToricLattice(size: 3)
        let model = ToricCode.mechanismDetectorErrorModel(
            lattice: lattice, rounds: 3, errorRate: 0.001, zSector: false
        )
        #expect(model.mechanisms.contains { $0.detectors.count > 2 })
        for mechanism in model.mechanisms {
            var parity = [Bool](repeating: false, count: model.detectorCount)
            var componentDetectors: [Int] = []
            for component in mechanism.decomposition {
                #expect(component.detectors.count == 1 || component.detectors.count == 2)
                componentDetectors.append(contentsOf: component.detectors)
                for detector in component.detectors {
                    parity[detector].toggle()
                }
            }
            #expect(Set(mechanism.detectors) == Set(parity.indices.filter { parity[$0] }))
            #expect(componentDetectors.count == Set(componentDetectors).count)
        }
    }

    @Test("Belief matching beats independent matching at L=3, p=0.5%")
    func circuitLevelImprovement() {
        let independent = ToricCode.circuitLevelLogicalErrorRate(
            size: 3, gateErrorRate: 0.005, rounds: 3, trials: 200,
            seed: 7, decoder: .independentMatching
        )
        let belief = ToricCode.circuitLevelLogicalErrorRate(
            size: 3, gateErrorRate: 0.005, rounds: 3, trials: 200,
            seed: 7, decoder: .beliefMatching(maxIterations: 20)
        )
        #expect(belief < independent)
        #expect(belief <= 0.075)
    }
}
