import SwiftUI

/// A lattice-aligned grid of mini Bloch-sphere projections, one per physical
/// qubit. Clicking an occupied cell reports the corresponding edge index.
struct BlochGrid: View {
    var vectors: [SIMD3<Double>]
    var size: Int
    var onTap: (Int) -> Void

    var body: some View {
        GeometryReader { proxy in
            let columns = 2 * size
            let rows = 2 * size
            let cellWidth = proxy.size.width / CGFloat(columns)
            let cellHeight = proxy.size.height / CGFloat(rows)

            Canvas { context, _ in
                for edge in 0..<(2 * size * size) where edge < vectors.count {
                    let (gridX, gridY) = gridPosition(of: edge)
                    let center = CGPoint(
                        x: (CGFloat(gridX) + 0.5) * cellWidth,
                        y: (CGFloat(gridY) + 0.5) * cellHeight
                    )
                    draw(
                        qubit: vectors[edge],
                        in: context,
                        at: center,
                        radius: min(cellWidth, cellHeight) * 0.4
                    )
                }
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture()
                    .onEnded { value in
                        let column = Int(value.location.x / cellWidth)
                        let row = Int(value.location.y / cellHeight)
                        if let edge = edgeIndex(gridX: column, gridY: row) {
                            onTap(edge)
                        }
                    }
            )
        }
    }

    // MARK: - Lattice layout

    /// Horizontal edges sit at (2x+1, 2y); vertical edges at (2x, 2y+1).
    private func gridPosition(of edge: Int) -> (Int, Int) {
        let cell = edge / 2
        let x = cell % size
        let y = cell / size
        if edge % 2 == 0 {
            return (2 * x + 1, 2 * y)
        } else {
            return (2 * x, 2 * y + 1)
        }
    }

    private func edgeIndex(gridX: Int, gridY: Int) -> Int? {
        guard (0..<(2 * size)).contains(gridX), (0..<(2 * size)).contains(gridY) else {
            return nil
        }
        if gridX % 2 == 1 && gridY % 2 == 0 {
            return 2 * ((gridY / 2) * size + gridX / 2)
        }
        if gridX % 2 == 0 && gridY % 2 == 1 {
            return 2 * ((gridY / 2) * size + gridX / 2) + 1
        }
        return nil
    }

    // MARK: - Drawing

    private func draw(qubit vector: SIMD3<Double>, in context: GraphicsContext, at center: CGPoint, radius: CGFloat) {
        let sphere = Path(ellipseIn: CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        ))
        context.stroke(sphere, with: .color(Color.white.opacity(0.16)), lineWidth: 0.5)

        let length = (vector.x * vector.x + vector.y * vector.y + vector.z * vector.z).squareRoot()
        guard length > 0.5 else {
            let dot = CGRect(x: center.x - 1.5, y: center.y - 1.5, width: 3, height: 3)
            context.fill(Path(ellipseIn: dot), with: .color(Color.white.opacity(0.4)))
            return
        }

        let projected = project(vector)
        let end = CGPoint(
            x: center.x + projected.x * radius,
            y: center.y - projected.y * radius
        )

        var line = Path()
        line.move(to: center)
        line.addLine(to: end)
        context.stroke(line, with: .color(Color.cyan.opacity(0.9)), lineWidth: 1.1)
        context.fill(
            Path(ellipseIn: CGRect(x: end.x - 1.7, y: end.y - 1.7, width: 3.4, height: 3.4)),
            with: .color(Color.cyan)
        )
    }

    /// Projects a Bloch vector the same way the 3D Bloch views are oriented:
    /// quantum (x, y, z) maps to scene (x, z, y), then onto the camera plane.
    private func project(_ vector: SIMD3<Double>) -> CGPoint {
        let sx = vector.x
        let sy = vector.z
        let sz = vector.y
        return CGPoint(
            x: 0.812 * sx - 0.583 * sz,
            y: -0.231 * sx + 0.918 * sy - 0.322 * sz
        )
    }
}
