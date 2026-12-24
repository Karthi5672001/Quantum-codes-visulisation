import AppKit
import SceneKit
import simd

/// Everything the torus view needs to draw one snapshot of the code.
struct TorusVisualization: Equatable {
    var size: Int
    var xErrorEdges: [Int]
    var zErrorEdges: [Int]
    var correctionXEdges: [Int]
    var correctionZEdges: [Int]
    var residualXEdges: [Int]
    var residualZEdges: [Int]
    var anyonVertices: [Int]
    var anyonFaces: [Int]
    var showLogicalX: Bool
    var showLogicalZ: Bool
    var braidEVertex: Int?
    var braidMFace: Int?
    var braidFused: Bool
}

/// Draws a toric code on a translucent torus: qubits on edges, anyons on
/// vertices/faces, and the logical operators as rings that wrap around it.
final class TorusScene {
    static let majorRadius: Double = 2.0
    static let minorRadius: Double = 0.75

    let scene = SCNScene()

    private let logicalOffset: Double = 0.06

    private var currentSize = 0
    private var qubitNodes: [SCNNode] = []
    private var logicalXNodes: [SCNNode] = []
    private var logicalZNodes: [SCNNode] = []
    private let dynamicNode = SCNNode()

    private var braidENode: SCNNode?
    private var braidMNode: SCNNode?
    private var braidPsiNode: SCNNode?

    // Cached last-applied state, so unchanged markers/anyons are not rewritten
    // (and their materials not re-uploaded) on every SwiftUI update.
    private var lastQubitCategories: [UInt8] = []
    private var lastAnyonVertices: [Int]?
    private var lastAnyonFaces: [Int]?

    func update(_ visualization: TorusVisualization) {
        if visualization.size != currentSize {
            rebuild(size: visualization.size)
        }
        updateQubitColors(visualization)
        updateLogicalVisibility(visualization)
        updateAnyons(visualization)
        updateBraid(visualization)
    }

    // MARK: - Geometry helpers

    private func point(u: Double, v: Double) -> SIMD3<Float> {
        let radius = Self.majorRadius + Self.minorRadius * cos(v)
        return SIMD3<Float>(
            Float(radius * cos(u)),
            Float(Self.minorRadius * sin(v)),
            Float(radius * sin(u))
        )
    }

    private func normal(u: Double, v: Double) -> SIMD3<Float> {
        SIMD3<Float>(
            Float(cos(v) * cos(u)),
            Float(sin(v)),
            Float(cos(v) * sin(u))
        )
    }

    private func vertexPosition(_ vertex: Int) -> SIMD3<Float> {
        let x = vertex % currentSize
        let y = vertex / currentSize
        let u = 2 * Double.pi * Double(x) / Double(currentSize)
        let v = 2 * Double.pi * Double(y) / Double(currentSize)
        return point(u: u, v: v) + normal(u: u, v: v) * 0.12
    }

    private func facePosition(_ face: Int) -> SIMD3<Float> {
        let x = face % currentSize
        let y = face / currentSize
        let u = 2 * Double.pi * (Double(x) + 0.5) / Double(currentSize)
        let v = 2 * Double.pi * (Double(y) + 0.5) / Double(currentSize)
        return point(u: u, v: v) + normal(u: u, v: v) * 0.12
    }

    // MARK: - Rebuild

    private func rebuild(size: Int) {
        for child in scene.rootNode.childNodes {
            child.removeFromParentNode()
        }
        for child in dynamicNode.childNodes {
            child.removeFromParentNode()
        }
        qubitNodes = []
        logicalXNodes = []
        logicalZNodes = []
        lastQubitCategories = []
        lastAnyonVertices = nil
        lastAnyonFaces = nil
        currentSize = size

        addTorusSurface()
        if size <= 12 {
            addLatticeLines(size: size)
        }
        addQubits(size: size)
        addLogicalLoops(size: size)
        addBraidAnyons()

        scene.rootNode.addChildNode(dynamicNode)

        SceneSupport.addDefaultCamera(to: scene, position: SCNVector3(4.2, 3.6, 4.2))
        SceneSupport.addDefaultLights(to: scene)
    }

    private func addTorusSurface() {
        let torus = SCNTorus(ringRadius: CGFloat(Self.majorRadius), pipeRadius: CGFloat(Self.minorRadius))
        torus.ringSegmentCount = 128
        torus.pipeSegmentCount = 64

        let material = SCNMaterial()
        material.diffuse.contents = NSColor(red: 0.2, green: 0.45, blue: 0.9, alpha: 1)
        material.lightingModel = .constant
        material.transparency = 0.07
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        torus.materials = [material]

        scene.rootNode.addChildNode(SCNNode(geometry: torus))
    }

    private func addLatticeLines(size: Int) {
        let material = SCNMaterial()
        material.diffuse.contents = NSColor(white: 0.7, alpha: 1)
        material.lightingModel = .constant
        material.transparency = 0.16

        for j in 0..<size {
            let v = 2 * Double.pi * Double(j) / Double(size)
            let torus = SCNTorus(
                ringRadius: CGFloat(Self.majorRadius + Self.minorRadius * cos(v)),
                pipeRadius: 0.004
            )
            torus.ringSegmentCount = 256
            torus.pipeSegmentCount = 6
            torus.materials = [material]
            let node = SCNNode(geometry: torus)
            node.position = SCNVector3(0, CGFloat(Self.minorRadius * sin(v)), 0)
            scene.rootNode.addChildNode(node)
        }

        for i in 0..<size {
            let u = 2 * Double.pi * Double(i) / Double(size)
            let torus = SCNTorus(ringRadius: CGFloat(Self.minorRadius), pipeRadius: 0.004)
            torus.ringSegmentCount = 128
            torus.pipeSegmentCount = 6
            torus.materials = [material]
            let node = SCNNode(geometry: torus)
            node.simdPosition = SIMD3<Float>(Float(Self.majorRadius * cos(u)), 0, Float(Self.majorRadius * sin(u)))
            node.simdOrientation = simd_quatf(
                from: SIMD3<Float>(0, 1, 0),
                to: SIMD3<Float>(Float(-sin(u)), 0, Float(cos(u)))
            )
            scene.rootNode.addChildNode(node)
        }
    }

    private func addQubits(size: Int) {
        qubitNodes = []
        let idleColor = TorusPalette.qubit
        let markerRadius: CGFloat = size <= 8 ? 0.04 : (size <= 14 ? 0.03 : 0.022)
        for edge in 0..<(2 * size * size) {
            let cell = edge / 2
            let x = cell % size
            let y = cell / size

            let u: Double
            let v: Double
            if edge % 2 == 0 {
                u = 2 * Double.pi * (Double(x) + 0.5) / Double(size)
                v = 2 * Double.pi * Double(y) / Double(size)
            } else {
                u = 2 * Double.pi * Double(x) / Double(size)
                v = 2 * Double.pi * (Double(y) + 0.5) / Double(size)
            }

            let sphere = SCNSphere(radius: markerRadius)
            sphere.segmentCount = 10

            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = idleColor
            material.emission.contents = idleColor
            sphere.materials = [material]

            let node = SCNNode(geometry: sphere)
            node.simdPosition = point(u: u, v: v) + normal(u: u, v: v) * 0.02
            scene.rootNode.addChildNode(node)
            qubitNodes.append(node)
        }
    }

    private func addLogicalLoops(size: Int) {
        logicalXNodes = []
        logicalZNodes = []
        let halfCell = Double.pi / Double(size)

        logicalZNodes.append(uLoop(v: 0, material: loopMaterial(TorusPalette.logicalZ)))
        logicalZNodes.append(vLoop(u: 0, material: loopMaterial(TorusPalette.logicalZ)))
        logicalXNodes.append(vLoop(u: halfCell, material: loopMaterial(TorusPalette.logicalX)))
        logicalXNodes.append(uLoop(v: halfCell, material: loopMaterial(TorusPalette.logicalX)))
    }

    private func uLoop(v: Double, material: SCNMaterial) -> SCNNode {
        let radius = Self.majorRadius + (Self.minorRadius + logicalOffset) * cos(v)
        let torus = SCNTorus(ringRadius: CGFloat(radius), pipeRadius: 0.028)
        torus.ringSegmentCount = 256
        torus.pipeSegmentCount = 8
        torus.materials = [material]

        let node = SCNNode(geometry: torus)
        node.position = SCNVector3(0, CGFloat((Self.minorRadius + logicalOffset) * sin(v)), 0)
        scene.rootNode.addChildNode(node)
        return node
    }

    private func vLoop(u: Double, material: SCNMaterial) -> SCNNode {
        let torus = SCNTorus(ringRadius: CGFloat(Self.minorRadius + logicalOffset), pipeRadius: 0.028)
        torus.ringSegmentCount = 128
        torus.pipeSegmentCount = 8
        torus.materials = [material]

        let node = SCNNode(geometry: torus)
        node.simdPosition = SIMD3<Float>(Float(Self.majorRadius * cos(u)), 0, Float(Self.majorRadius * sin(u)))
        node.simdOrientation = simd_quatf(
            from: SIMD3<Float>(0, 1, 0),
            to: SIMD3<Float>(Float(-sin(u)), 0, Float(cos(u)))
        )
        scene.rootNode.addChildNode(node)
        return node
    }

    private func loopMaterial(_ color: NSColor) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.emission.contents = color
        material.lightingModel = .constant
        return material
    }

    // MARK: - Per-frame updates

    private func updateQubitColors(_ visualization: TorusVisualization) {
        let residual = Set(visualization.residualXEdges).union(visualization.residualZEdges)
        let correction = Set(visualization.correctionXEdges).union(visualization.correctionZEdges)
        let xErrors = Set(visualization.xErrorEdges)
        let zErrors = Set(visualization.zErrorEdges)

        // Palette colors are computed properties (fresh NSColor per access),
        // so hoist them once per update instead of once per qubit.
        // Categories: 0 idle, 1 X, 2 Z, 3 both, 4 correction, 5 residual.
        let palette: [NSColor] = [
            TorusPalette.qubit, TorusPalette.xError, TorusPalette.zError,
            TorusPalette.both, TorusPalette.correction, TorusPalette.residual,
        ]

        if lastQubitCategories.count != qubitNodes.count {
            lastQubitCategories = [UInt8](repeating: 255, count: qubitNodes.count)
        }

        for (edge, node) in qubitNodes.enumerated() {
            let category: UInt8
            if residual.contains(edge) {
                category = 5
            } else if correction.contains(edge) {
                category = 4
            } else if xErrors.contains(edge) && zErrors.contains(edge) {
                category = 3
            } else if xErrors.contains(edge) {
                category = 1
            } else if zErrors.contains(edge) {
                category = 2
            } else {
                category = 0
            }
            guard category != lastQubitCategories[edge] else { continue }
            lastQubitCategories[edge] = category
            let color = palette[Int(category)]
            node.geometry?.firstMaterial?.diffuse.contents = color
            node.geometry?.firstMaterial?.emission.contents = color
        }
    }

    private func updateLogicalVisibility(_ visualization: TorusVisualization) {
        for node in logicalXNodes { node.isHidden = !visualization.showLogicalX }
        for node in logicalZNodes { node.isHidden = !visualization.showLogicalZ }
    }

    private func updateAnyons(_ visualization: TorusVisualization) {
        guard visualization.anyonVertices != lastAnyonVertices
            || visualization.anyonFaces != lastAnyonFaces else { return }
        lastAnyonVertices = visualization.anyonVertices
        lastAnyonFaces = visualization.anyonFaces

        for child in dynamicNode.childNodes {
            child.removeFromParentNode()
        }

        guard visualization.size > 0 else { return }

        for vertex in visualization.anyonVertices {
            dynamicNode.addChildNode(
                anyonNode(at: vertexPosition(vertex), color: TorusPalette.eAnyon, radius: 0.09)
            )
        }

        for face in visualization.anyonFaces {
            dynamicNode.addChildNode(
                anyonNode(at: facePosition(face), color: TorusPalette.mAnyon, radius: 0.09)
            )
        }
    }

    // MARK: - Braiding

    private func addBraidAnyons() {
        braidENode = anyonNode(at: .zero, color: TorusPalette.eAnyon, radius: 0.12)
        braidMNode = anyonNode(at: .zero, color: TorusPalette.mAnyon, radius: 0.12)
        braidPsiNode = anyonNode(at: .zero, color: TorusPalette.both, radius: 0.13)
        for node in [braidENode, braidMNode, braidPsiNode].compactMap({ $0 }) {
            node.isHidden = true
            scene.rootNode.addChildNode(node)
        }
    }

    private func updateBraid(_ visualization: TorusVisualization) {
        guard let eNode = braidENode, let mNode = braidMNode, let psiNode = braidPsiNode else {
            return
        }
        guard let vertex = visualization.braidEVertex else {
            eNode.isHidden = true
            mNode.isHidden = true
            psiNode.isHidden = true
            return
        }

        let ePosition = vertexPosition(vertex)

        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.25

        eNode.simdPosition = ePosition
        eNode.isHidden = visualization.braidFused
        psiNode.simdPosition = ePosition
        psiNode.isHidden = !visualization.braidFused

        if let face = visualization.braidMFace, !visualization.braidFused {
            mNode.simdPosition = facePosition(face)
            mNode.isHidden = false
        } else {
            mNode.isHidden = true
        }

        SCNTransaction.commit()
    }

    private func anyonNode(at position: SIMD3<Float>, color: NSColor, radius: CGFloat) -> SCNNode {
        let container = SCNNode()
        container.simdPosition = position

        // White core: anyons never read as a qubit-error dot.
        let core = SCNSphere(radius: radius * 0.5)
        core.segmentCount = 16
        let coreMaterial = SCNMaterial()
        coreMaterial.diffuse.contents = NSColor.white
        coreMaterial.emission.contents = NSColor.white
        coreMaterial.lightingModel = .constant
        core.materials = [coreMaterial]
        container.addChildNode(SCNNode(geometry: core))

        // Colored ring keeps the anyon-type color but adds a distinct shape.
        let ring = SCNTorus(ringRadius: radius * 1.05, pipeRadius: radius * 0.2)
        ring.ringSegmentCount = 32
        ring.pipeSegmentCount = 8
        let ringMaterial = SCNMaterial()
        ringMaterial.diffuse.contents = color
        ringMaterial.emission.contents = color
        ringMaterial.lightingModel = .constant
        ring.materials = [ringMaterial]
        let ringNode = SCNNode(geometry: ring)
        let billboard = SCNBillboardConstraint()
        billboard.freeAxes = .all
        ringNode.constraints = [billboard]
        container.addChildNode(ringNode)

        return container
    }
}
