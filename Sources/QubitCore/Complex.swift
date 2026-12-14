import Foundation

/// A complex number used throughout the quantum simulation core.
public struct Complex: Equatable, Hashable, Sendable {
    public var re: Double
    public var im: Double

    public init(_ re: Double, _ im: Double = 0) {
        self.re = re
        self.im = im
    }

    public static let zero = Complex(0)
    public static let one = Complex(1)
    public static let i = Complex(0, 1)

    public var conjugate: Complex { Complex(re, -im) }
    public var magnitudeSquared: Double { re * re + im * im }
    public var magnitude: Double { magnitudeSquared.squareRoot() }

    public static func exp(i theta: Double) -> Complex {
        Complex(cos(theta), sin(theta))
    }

    public static func + (lhs: Complex, rhs: Complex) -> Complex {
        Complex(lhs.re + rhs.re, lhs.im + rhs.im)
    }

    public static func - (lhs: Complex, rhs: Complex) -> Complex {
        Complex(lhs.re - rhs.re, lhs.im - rhs.im)
    }

    public static func * (lhs: Complex, rhs: Complex) -> Complex {
        Complex(lhs.re * rhs.re - lhs.im * rhs.im,
                lhs.re * rhs.im + lhs.im * rhs.re)
    }

    public static func / (lhs: Complex, rhs: Complex) -> Complex {
        let denominator = rhs.magnitudeSquared
        return Complex((lhs.re * rhs.re + lhs.im * rhs.im) / denominator,
                       (lhs.im * rhs.re - lhs.re * rhs.im) / denominator)
    }

    public static prefix func - (value: Complex) -> Complex {
        Complex(-value.re, -value.im)
    }
}
