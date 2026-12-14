import Testing
import QubitCore

@Suite("Complex arithmetic")
struct ComplexTests {
    @Test("Addition combines real and imaginary parts")
    func addition() {
        #expect(Complex(1, 2) + Complex(3, -5) == Complex(4, -3))
    }

    @Test("Multiplication follows i^2 = -1")
    func multiplication() {
        #expect(Complex.i * Complex.i == Complex(-1, 0))
        #expect(Complex(2, 3) * Complex(-1, 4) == Complex(-14, 5))
    }

    @Test("Division inverts multiplication")
    func division() {
        let a = Complex(1.5, -0.5)
        let b = Complex(2, 3)
        let quotient = a / b
        #expect((quotient * b - a).magnitude < 1e-12)
    }

    @Test("Conjugate and magnitude")
    func conjugateAndMagnitude() {
        let z = Complex(3, -4)
        #expect(z.conjugate == Complex(3, 4))
        #expect(z.magnitude == 5)
        #expect(z.magnitudeSquared == 25)
    }

    @Test("Euler's formula produces unit magnitude")
    func euler() {
        let z = Complex.exp(i: .pi / 3)
        #expect(abs(z.magnitude - 1) < 1e-12)
        #expect(abs(z.re - 0.5) < 1e-12)
    }
}
