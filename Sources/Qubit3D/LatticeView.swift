import AppKit
import QubitCore
import SwiftUI

/// A 2D lattice diagram of a CSS code: data qubits as dots, stabilizers as
/// squares with spokes, and the last round's errors/corrections as colors.
struct LatticeView: View {
    var code: CSSCode
    var family: CodeFamily
    var distance: Int
    var round: CSSRound?
    var showLogicalX: Bool
    var showLogicalZ: Bool

    var body: some View {
        Canvas { context, size in
            switch family {
            case .surface:
                drawSurface(context: context, size: size)
            case .repetition:
                drawRepetition(context: context, size: size)
            case .steane:
                drawSteane(context: context, size: size)
            case .shor:
                drawShor(context: context, size: size)
            case .hamming:
                drawTanner(context: context, size: size)
            case .hypergraph:
                drawTanner(context: context, size: size)
            }
        }
    }

    // MARK: - Surface code

    private func drawSurface(context: GraphicsContext, size: CGSize) {
        let d = distance
        let padding: CGFloat = 64
        let cell = min(size.width - 2 * padding, size.height - 2 * padding) / CGFloat(max(d - 1, 1))
        let originX = (size.width - cell * CGFloat(d - 1)) / 2
        let originY = (size.height - cell * CGFloat(d - 1)) / 2

        // Cap sizes so boundary checks never run into the panel edges.
        let checkCell = min(cell, 84)
        let logicalOffset = min(cell * 0.22, 28)
        let markerRadius = min(cell * 0.13, 11)

        func position(_ qubit: Int) -> CGPoint {
            let a = qubit % d
            let b = qubit / d
            return CGPoint(x: originX + CGFloat(a) * cell, y: originY + CGFloat(d - 1 - b) * cell)
        }

        for (index, check) in code.xChecks.enumerated() {
            drawCheck(
                context: context,
                points: check.map(position),
                violated: round?.xCheckSyndromes[index] ?? false,
                color: TorusPalette.xError,
                letter: "X",
                cell: checkCell
            )
        }

        for (index, check) in code.zChecks.enumerated() {
            drawCheck(
                context: context,
                points: check.map(position),
                violated: round?.zCheckSyndromes[index] ?? false,
                color: TorusPalette.zError,
                letter: "Z",
                cell: checkCell
            )
        }

        if showLogicalZ, let logical = code.logicalZ.first {
            drawLogical(
                context: context,
                points: logical.sorted().map(position),
                color: TorusPalette.logicalZ,
                offset: CGVector(dx: 0, dy: -logicalOffset)
            )
        }

        if showLogicalX, let logical = code.logicalX.first {
            drawLogical(
                context: context,
                points: logical.sorted().map(position),
                color: TorusPalette.logicalX,
                offset: CGVector(dx: -logicalOffset, dy: 0)
            )
        }

        for qubit in 0..<code.qubitCount {
            drawQubit(context: context, at: position(qubit), qubit: qubit, radius: markerRadius)
        }
    }

    // MARK: - Repetition code

    private func drawRepetition(context: GraphicsContext, size: CGSize) {
        let n = code.qubitCount
        let padding: CGFloat = 72
        let spacing = (size.width - 2 * padding) / CGFloat(max(n - 1, 1))
        let y = size.height / 2

        func position(_ qubit: Int) -> CGPoint {
            CGPoint(x: padding + CGFloat(qubit) * spacing, y: y)
        }

        for (index, check) in code.zChecks.enumerated() {
            drawCheck(
                context: context,
                points: check.map(position),
                violated: round?.zCheckSyndromes[index] ?? false,
                color: TorusPalette.zError,
                letter: "Z",
                cell: spacing * 0.55
            )
        }

        if showLogicalX, let logical = code.logicalX.first {
            drawLogical(
                context: context,
                points: logical.sorted().map(position),
                color: TorusPalette.logicalX,
                offset: CGVector(dx: 0, dy: -spacing * 0.45)
            )
        }

        if showLogicalZ, let logical = code.logicalZ.first, let qubit = logical.first {
            let point = position(qubit)
            let radius = spacing * 0.18
            let circle = Path(ellipseIn: CGRect(
                x: point.x - radius,
                y: point.y - radius,
                width: radius * 2,
                height: radius * 2
            ))
            context.stroke(
                circle,
                with: .color(Color(nsColor: TorusPalette.logicalZ).opacity(0.8)),
                style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
            )
        }

        for qubit in 0..<code.qubitCount {
            drawQubit(context: context, at: position(qubit), qubit: qubit, radius: min(spacing * 0.16, 12))
        }
    }

    // MARK: - Steane color code

    private func drawSteane(context: GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) * 0.26
        let angles: [Int: Double] = [1: 90, 2: 210, 4: 330, 3: 30, 5: 150, 6: 270]

        func position(_ qubit: Int) -> CGPoint {
            guard let degrees = angles[qubit] else { return center }
            let radians = degrees * .pi / 180
            return CGPoint(x: center.x + radius * cos(radians), y: center.y + radius * sin(radians))
        }

        let cell = min(size.width, size.height) * 0.12

        for (index, check) in code.xChecks.enumerated() {
            drawCheck(
                context: context,
                points: check.map(position),
                violated: round?.xCheckSyndromes[index] ?? false,
                color: TorusPalette.xError,
                letter: "X",
                cell: cell,
                offset: CGPoint(x: -cell * 0.05, y: -cell * 0.05)
            )
        }

        for (index, check) in code.zChecks.enumerated() {
            drawCheck(
                context: context,
                points: check.map(position),
                violated: round?.zCheckSyndromes[index] ?? false,
                color: TorusPalette.zError,
                letter: "Z",
                cell: cell * 0.72,
                offset: CGPoint(x: cell * 0.08, y: cell * 0.08)
            )
        }

        if showLogicalX {
            drawDashedCircle(context: context, center: center, radius: radius + 26, color: TorusPalette.logicalX)
        }
        if showLogicalZ {
            drawDashedCircle(context: context, center: center, radius: radius + 44, color: TorusPalette.logicalZ)
        }

        for qubit in 0..<code.qubitCount {
            drawQubit(context: context, at: position(qubit), qubit: qubit, radius: 10)
        }
    }

    // MARK: - Shor code

    private func drawShor(context: GraphicsContext, size: CGSize) {
        let side = min(size.width, size.height) * 0.5
        let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)
        let spacing = side / 2

        func position(_ qubit: Int) -> CGPoint {
            let row = qubit / 3
            let column = qubit % 3
            return CGPoint(x: origin.x + CGFloat(column) * spacing, y: origin.y + CGFloat(row) * spacing)
        }

        let cell = spacing * 0.8

        for (index, check) in code.zChecks.enumerated() {
            drawCheck(
                context: context,
                points: check.map(position),
                violated: round?.zCheckSyndromes[index] ?? false,
                color: TorusPalette.zError,
                letter: "Z",
                cell: cell * 0.62
            )
        }

        for (index, check) in code.xChecks.enumerated() {
            drawCheck(
                context: context,
                points: check.map(position),
                violated: round?.xCheckSyndromes[index] ?? false,
                color: TorusPalette.xError,
                letter: "X",
                cell: cell
            )
        }

        if showLogicalX, let logical = code.logicalX.first {
            drawLogical(
                context: context,
                points: logical.sorted().map(position),
                color: TorusPalette.logicalX,
                offset: CGVector(dx: 0, dy: -spacing * 0.28)
            )
        }
        if showLogicalZ, let logical = code.logicalZ.first {
            drawLogical(
                context: context,
                points: logical.sorted().map(position),
                color: TorusPalette.logicalZ,
                offset: CGVector(dx: -spacing * 0.28, dy: 0)
            )
        }

        for qubit in 0..<code.qubitCount {
            drawQubit(context: context, at: position(qubit), qubit: qubit, radius: spacing * 0.12)
        }
    }

    // MARK: - Tanner graph

    /// Bipartite check/qubit layout for codes without a planar geometry.
    private func drawTanner(context: GraphicsContext, size: CGSize) {
        let qubitCount = code.qubitCount
        let padding: CGFloat = 60
        let qubitY = size.height * 0.58
        let xCheckY = size.height * 0.28
        let zCheckY = size.height * 0.84

        func qubitPosition(_ qubit: Int) -> CGPoint {
            CGPoint(
                x: padding + CGFloat(qubit) * (size.width - 2 * padding) / CGFloat(max(qubitCount - 1, 1)),
                y: qubitY
            )
        }
        func checkPosition(_ index: Int, count: Int, y: CGFloat) -> CGPoint {
            CGPoint(
                x: padding + (CGFloat(index) + 0.5) * (size.width - 2 * padding) / CGFloat(max(count, 1)),
                y: y
            )
        }

        for (index, check) in code.xChecks.enumerated() {
            let center = checkPosition(index, count: code.xChecks.count, y: xCheckY)
            var path = Path()
            for qubit in check {
                path.move(to: center)
                path.addLine(to: qubitPosition(qubit))
            }
            context.stroke(path, with: .color(Color(nsColor: TorusPalette.xError).opacity(0.12)), lineWidth: 0.8)
        }

        for (index, check) in code.zChecks.enumerated() {
            let center = checkPosition(index, count: code.zChecks.count, y: zCheckY)
            var path = Path()
            for qubit in check {
                path.move(to: center)
                path.addLine(to: qubitPosition(qubit))
            }
            context.stroke(path, with: .color(Color(nsColor: TorusPalette.zError).opacity(0.12)), lineWidth: 0.8)
        }

        for (index, _) in code.xChecks.enumerated() {
            drawCheckMarker(
                context: context,
                at: checkPosition(index, count: code.xChecks.count, y: xCheckY),
                violated: round?.xCheckSyndromes[index] ?? false,
                color: TorusPalette.xError,
                letter: "X",
                side: 22
            )
        }

        for (index, _) in code.zChecks.enumerated() {
            drawCheckMarker(
                context: context,
                at: checkPosition(index, count: code.zChecks.count, y: zCheckY),
                violated: round?.zCheckSyndromes[index] ?? false,
                color: TorusPalette.zError,
                letter: "Z",
                side: 22
            )
        }

        for qubit in 0..<qubitCount {
            let spacing = (size.width - 2 * padding) / CGFloat(max(qubitCount - 1, 1))
            drawQubit(
                context: context,
                at: qubitPosition(qubit),
                qubit: qubit,
                radius: min(8, spacing * 0.35)
            )
        }
    }

    private func drawCheckMarker(
        context: GraphicsContext,
        at center: CGPoint,
        violated: Bool,
        color: NSColor,
        letter: String,
        side: CGFloat
    ) {
        let rect = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
        let square = Path(roundedRect: rect, cornerRadius: side * 0.2)
        context.fill(square, with: .color(Color(nsColor: color).opacity(violated ? 0.6 : 0.1)))
        context.stroke(
            square,
            with: .color(Color(nsColor: color).opacity(violated ? 1 : 0.4)),
            lineWidth: violated ? 2 : 1
        )
        let text = Text(letter).font(.system(size: side * 0.5, weight: .bold, design: .monospaced))
        context.draw(context.resolve(text), at: center)
    }

    // MARK: - Shared drawing

    private func drawCheck(
        context: GraphicsContext,
        points: [CGPoint],
        violated: Bool,
        color: NSColor,
        letter: String,
        cell: CGFloat,
        offset: CGPoint = .zero
    ) {
        guard !points.isEmpty else { return }

        var sum = CGPoint.zero
        for point in points { sum = CGPoint(x: sum.x + point.x, y: sum.y + point.y) }
        let center = CGPoint(
            x: sum.x / CGFloat(points.count) + offset.x,
            y: sum.y / CGFloat(points.count) + offset.y
        )

        var spokes = Path()
        for point in points {
            spokes.move(to: center)
            spokes.addLine(to: point)
        }
        context.stroke(
            spokes,
            with: .color(Color(nsColor: color).opacity(0.16)),
            lineWidth: 1
        )

        let side = cell * 0.5
        let rect = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
        let square = Path(roundedRect: rect, cornerRadius: side * 0.18)
        context.fill(square, with: .color(Color(nsColor: color).opacity(violated ? 0.55 : 0.07)))
        context.stroke(
            square,
            with: .color(Color(nsColor: color).opacity(violated ? 1 : 0.28)),
            lineWidth: violated ? 2 : 1
        )

        if side > 16 {
            let text = Text(letter)
                .font(.system(size: side * 0.42, weight: .bold, design: .monospaced))
            context.draw(context.resolve(text), at: center)
        }
    }

    private func drawQubit(context: GraphicsContext, at point: CGPoint, qubit: Int, radius: CGFloat) {
        let color = Color(nsColor: statusColor(qubit))
        let rect = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: rect), with: .color(color))
    }

    private func drawLogical(
        context: GraphicsContext,
        points: [CGPoint],
        color: NSColor,
        offset: CGVector
    ) {
        guard points.count > 1 else { return }
        var path = Path()
        path.move(to: CGPoint(x: points[0].x + offset.dx, y: points[0].y + offset.dy))
        for point in points.dropFirst() {
            path.addLine(to: CGPoint(x: point.x + offset.dx, y: point.y + offset.dy))
        }
        context.stroke(
            path,
            with: .color(Color(nsColor: color).opacity(0.75)),
            style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
        )
    }

    private func drawDashedCircle(
        context: GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        color: NSColor
    ) {
        let circle = Path(ellipseIn: CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        ))
        context.stroke(
            circle,
            with: .color(Color(nsColor: color).opacity(0.65)),
            style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
        )
    }

    private func statusColor(_ qubit: Int) -> NSColor {
        guard let round else { return TorusPalette.qubit }
        if round.residualX[qubit] || round.residualZ[qubit] { return TorusPalette.residual }
        if round.correctionX[qubit] || round.correctionZ[qubit] { return TorusPalette.correction }
        let x = round.xErrors[qubit]
        let z = round.zErrors[qubit]
        if x && z { return TorusPalette.both }
        if x { return TorusPalette.xError }
        if z { return TorusPalette.zError }
        return TorusPalette.qubit
    }
}
