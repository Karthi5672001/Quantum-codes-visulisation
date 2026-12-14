/// The unrotated toric code lattice on an L x L torus.
///
/// Qubits live on edges (`2L^2` of them), X-type stabilizers on vertices and
/// Z-type stabilizers on faces. Edge ids encode a cell and an orientation:
/// `edge = 2 * (y * L + x) + orientation`, where orientation `0` is horizontal
/// (from `(x, y)` to `(x+1, y)`) and `1` is vertical (from `(x, y)` to `(x, y+1)`).
public struct ToricLattice: Equatable, Sendable {
    public let size: Int

    public init(size: Int) {
        precondition(size >= 2, "Toric code needs at least a 2x2 lattice")
        self.size = size
    }

    public var qubitCount: Int { 2 * size * size }
    public var vertexCount: Int { size * size }
    public var faceCount: Int { size * size }

    public func wrap(_ value: Int) -> Int {
        let remainder = value % size
        return remainder < 0 ? remainder + size : remainder
    }

    // MARK: - Coordinates

    public func vertex(x: Int, y: Int) -> Int { wrap(y) * size + wrap(x) }
    public func face(x: Int, y: Int) -> Int { wrap(y) * size + wrap(x) }

    public func vertexCoordinates(_ vertex: Int) -> (x: Int, y: Int) {
        (vertex % size, vertex / size)
    }

    public func faceCoordinates(_ face: Int) -> (x: Int, y: Int) {
        (face % size, face / size)
    }

    public func horizontalEdge(x: Int, y: Int) -> Int { 2 * (wrap(y) * size + wrap(x)) }
    public func verticalEdge(x: Int, y: Int) -> Int { 2 * (wrap(y) * size + wrap(x)) + 1 }

    public func edgeCoordinates(_ edge: Int) -> (x: Int, y: Int) {
        let cell = edge / 2
        return (cell % size, cell / size)
    }

    public func isHorizontal(_ edge: Int) -> Bool { edge % 2 == 0 }

    // MARK: - Incidence

    public func edgeVertices(_ edge: Int) -> (Int, Int) {
        let (x, y) = edgeCoordinates(edge)
        if isHorizontal(edge) {
            return (vertex(x: x, y: y), vertex(x: x + 1, y: y))
        } else {
            return (vertex(x: x, y: y), vertex(x: x, y: y + 1))
        }
    }

    public func edgeFaces(_ edge: Int) -> (Int, Int) {
        let (x, y) = edgeCoordinates(edge)
        if isHorizontal(edge) {
            return (face(x: x, y: y - 1), face(x: x, y: y))
        } else {
            return (face(x: x - 1, y: y), face(x: x, y: y))
        }
    }

    public func vertexEdges(_ vertex: Int) -> [Int] {
        let (x, y) = vertexCoordinates(vertex)
        return [
            horizontalEdge(x: x, y: y),
            horizontalEdge(x: x - 1, y: y),
            verticalEdge(x: x, y: y),
            verticalEdge(x: x, y: y - 1),
        ]
    }

    public func faceEdges(_ face: Int) -> [Int] {
        let (x, y) = faceCoordinates(face)
        return [
            horizontalEdge(x: x, y: y),
            verticalEdge(x: x + 1, y: y),
            horizontalEdge(x: x, y: y + 1),
            verticalEdge(x: x, y: y),
        ]
    }

    // MARK: - Logical operators

    /// Edges carrying the Z logical operator `index` (0 = A, 1 = B).
    ///
    /// Z logicals are closed loops on the primal lattice, so they commute with
    /// the X-type vertex stabilizers.
    public func logicalZEdges(_ index: Int) -> [Int] {
        precondition(index == 0 || index == 1)
        if index == 0 {
            return (0..<size).map { horizontalEdge(x: $0, y: 0) }
        } else {
            return (0..<size).map { verticalEdge(x: 0, y: $0) }
        }
    }

    /// Edges carrying the X logical operator `index` (0 = A, 1 = B).
    ///
    /// X logicals are closed loops on the dual lattice, so they commute with
    /// the Z-type face stabilizers.
    public func logicalXEdges(_ index: Int) -> [Int] {
        precondition(index == 0 || index == 1)
        if index == 0 {
            return (0..<size).map { horizontalEdge(x: 0, y: $0) }
        } else {
            return (0..<size).map { verticalEdge(x: $0, y: 0) }
        }
    }
}
