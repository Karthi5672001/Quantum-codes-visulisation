import Combine
import Foundation
import QubitCore

final class QubitViewModel: ObservableObject {
    @Published private(set) var state = QuantumState(qubitCount: 1)

    var blochVector: SIMD3<Double> { state.blochVector(of: 0) }
    var amplitude0: Complex { state.amplitudes[0] }
    var amplitude1: Complex { state.amplitudes[1] }
    var probability0: Double { amplitude0.magnitudeSquared }
    var probability1: Double { amplitude1.magnitudeSquared }

    func apply(_ gate: Gate) {
        state.apply(gate, to: 0)
    }

    func reset() {
        state = QuantumState(qubitCount: 1)
    }
}
