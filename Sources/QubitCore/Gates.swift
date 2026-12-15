/// The single-qubit gates supported by the simulator.
public enum Gate: String, CaseIterable, Sendable, Codable {
    case x = "X"
    case y = "Y"
    case z = "Z"
    case h = "H"
    case s = "S"
    case t = "T"

    /// The 2x2 unitary matrix for this gate, in row-major order.
    public var matrix: [[Complex]] {
        let invSqrt2 = 1.0 / 2.0.squareRoot()
        switch self {
        case .x:
            return [[.zero, .one], [.one, .zero]]
        case .y:
            return [[.zero, Complex(0, -1)], [Complex(0, 1), .zero]]
        case .z:
            return [[.one, .zero], [.zero, Complex(-1, 0)]]
        case .h:
            return [[Complex(invSqrt2), Complex(invSqrt2)],
                    [Complex(invSqrt2), Complex(-invSqrt2)]]
        case .s:
            return [[.one, .zero], [.zero, .i]]
        case .t:
            return [[.one, .zero], [.zero, .exp(i: .pi / 4)]]
        }
    }
}
