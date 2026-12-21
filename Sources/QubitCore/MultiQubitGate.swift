import Foundation

/// Rotation axes for `Rx`, `Ry` and `Rz`.
public enum RotationAxis: String, CaseIterable, Sendable, Codable {
    case x
    case y
    case z
}

extension RotationAxis {
    /// The 2x2 unitary `exp(-i angle/2 * axis)`.
    public func matrix(angle: Double) -> [[Complex]] {
        let cosine = cos(angle / 2)
        let sine = sin(angle / 2)
        switch self {
        case .x:
            return [
                [Complex(cosine), Complex(0, -sine)],
                [Complex(0, -sine), Complex(cosine)],
            ]
        case .y:
            return [
                [Complex(cosine), Complex(-sine)],
                [Complex(sine), Complex(cosine)],
            ]
        case .z:
            return [
                [Complex(cos(angle / 2), -sin(angle / 2)), .zero],
                [.zero, Complex(cos(angle / 2), sin(angle / 2))],
            ]
        }
    }
}

extension QuantumState {
    /// Applies the rotation `exp(-i angle/2 * axis)` to one qubit.
    public mutating func applyRotation(_ axis: RotationAxis, angle: Double, to qubit: Int) {
        apply(axis.matrix(angle: angle), to: [qubit])
    }
}

/// Three-qubit gates available in the labs.
///
/// Matrices act on qubits in the order `[first, second, third]`, where matrix
/// index bit `p` corresponds to qubit `p`.
public enum MultiQubitGate: String, CaseIterable, Sendable, Codable {
    case toffoli = "CCX"
    case fredkin = "CSWAP"
    case ccz = "CCZ"
    case margolus = "Margolus"
    case majority = "MAJ"
    case deutsch = "D(θ)"
    case ccrz = "CCRz(θ)"

    /// Whether the gate takes an angle parameter.
    public var usesParameter: Bool {
        self == .deutsch || self == .ccrz
    }

    /// The 8x8 unitary for this gate.
    ///
    /// Role conventions:
    /// - `toffoli`, `margolus`, `deutsch`, `ccrz`: `[control, control, target]`
    /// - `fredkin`: `[control, swapA, swapB]`
    /// - `ccz`, `majority`: symmetric in all three qubits
    public func matrix(parameter: Double = .pi / 2) -> [[Complex]] {
        let size = 8
        var matrix = (0..<size).map { row in
            (0..<size).map { column in row == column ? Complex.one : Complex.zero }
        }

        switch self {
        case .toffoli:
            matrix.swapAt(3, 7)
        case .fredkin:
            matrix.swapAt(3, 5)
        case .ccz:
            matrix[7][7] = Complex(-1)
        case .margolus:
            // Relative-phase Toffoli: same permutation, extra i on the
            // doubly-controlled block.
            matrix[3][3] = .zero
            matrix[7][7] = .zero
            matrix[7][3] = Complex(0, 1)
            matrix[3][7] = Complex(0, 1)
        case .majority:
            // |a,b,c> -> |a XOR c, b XOR c, majority(a,b,c)>
            // Reversible: c = z XOR x*y and a = x XOR c, b = y XOR c.
            var permutation = (0..<size).map { _ in
                (0..<size).map { _ in Complex.zero }
            }
            for input in 0..<size {
                let a = input & 1
                let b = (input >> 1) & 1
                let c = (input >> 2) & 1
                let majority = (a & b) | (a & c) | (b & c)
                let output = (a ^ c) | ((b ^ c) << 1) | (majority << 2)
                permutation[output][input] = .one
            }
            matrix = permutation
        case .deutsch:
            let cosine = cos(parameter)
            let sine = sin(parameter)
            matrix[3][3] = Complex(0, cosine)
            matrix[7][7] = Complex(0, cosine)
            matrix[3][7] = Complex(sine)
            matrix[7][3] = Complex(sine)
        case .ccrz:
            matrix[3][3] = Complex(cos(parameter / 2), -sin(parameter / 2))
            matrix[7][7] = Complex(cos(parameter / 2), sin(parameter / 2))
        }

        return matrix
    }
}
