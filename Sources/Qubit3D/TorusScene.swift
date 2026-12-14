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
}

/// Draws a toric code on a translucent torus: qubits on edges, anyons on
/// vertices/faces, and the logical operators as rings that wrap around it.
final class TorusScene {
    let scene = SCNScene()

    private let majorRadius: Double = 2.0
    private let minorRadius: Double = 0.75
    private let logicalOffset: Double = 0.06

    private var currentSize = 0
    private var qubitNodes: [SCNNode] = []
    private var logicalXNodes: [SCNNode] = []
    private var logicalZNodes: [SCNNode] = []
    private let dynamicNode = SCNNode()

    func update(_ visualization: TorusVisualization) {
        if visualization.size != currentSize {
            rebuild(size: visualization.size)
        }
        updateQubitColors(visualization)
        updateLogicalVisibility(visualization)
        updateAnyons(visualization)
    }

    // MARK: - Geometry helpers

    private func point(u: Double, v: Double) -> SIMD3<Float> {
        let radius = majorRadius + minorRadius * cos(v)
        return SIMD3<Float>(
            Float(radius * cos(u)),
            Float(minorRadius * sin(v)),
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
        currentSize = size

        addTorusSurface()
        if size <= 12 {
            addLatticeLines(size: size)
        }
        addQubits(size: size)
        addLogicalLoops(size: size)

        scene.rootNode.addChildNode(dynamicNode)

        SceneSupport.addDefaultCamera(to: scene, position: SCNVector3(4.2, 3.6, 4.2))
        SceneSupport.addDefaultLights(to: scene)
    }

    private func addTorusSurface() {
        let torus = SCNTorus(ringRadius: CGFloat(majorRadius), pipeRadius: CGFloat(minorRadius))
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
            let torus = SCNTorus(ringRadius: CGFloat(majorRadius + minorRadius * cos(v)), pipeRadius: 0.004)
            torus.ringSegmentCount = 256
            torus.pipeSegmentCount = 6
            torus.materials = [material]
            let node = SCNNode(geometry: torus)
            node.position = SCNVector3(0, CGFloat(minorRadius * sin(v)), 0)
            scene.rootNode.addChildNode(node)
        }

        for i in 0..<size {
            let u = 2 * Double.pi * Double(i) / Double(size)
            let torus = SCNTorus(ringRadius: CGFloat(minorRadius), pipeRadius: 0.004)
            torus.ringSegmentCount = 128
            torus.pipeSegmentCount = 6
            torus.materials = [material]
            let node = SCNNode(geometry: torus)
            node.simdPosition = SIMD3<Float>(Float(majorRadius * cos(u)), 0, Float(majorRadius * sin(u)))
            node.simdOrientation = simd_quatf(
                from: SIMD3<Float>(0, 1, 0),
                to: SIMD3<Float>(Float(-sin(u)), 0, Float(cos(u)))
            )
            scene.rootNode.addChildNode(node)
        }
    }

    private func addQubits(size: Int) {
        qubitNodes = []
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
            material.diffuse.contents = TorusPalette.qubit
            material.emission.contents = TorusPalette.qubit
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
        let radius = majorRadius + (minorRadius + logicalOffset) * cos(v)
        let torus = SCNTorus(ringRadius: CGFloat(radius), pipeRadius: 0.028)
        torus.ringSegmentCount = 256
        torus.pipeSegmentCount = 8
        torus.materials = [material]

        let node = SCNNode(geometry: torus)
        node.position = SCNVector3(0, CGFloat((minorRadius + logicalOffset) * sin(v)), 0)
        scene.rootNode.addChildNode(node)
        return node
    }

    private func vLoop(u: Double, material: SCNMaterial) -> SCNNode {
        let torus = SCNTorus(ringRadius: CGFloat(minorRadius + logicalOffset), pipeRadius: 0.028)
        torus.ringSegmentCount = 128
        torus.pipeSegmentCount = 8
        torus.materials = [material]

        let node = SCNNode(geometry: torus)
        node.simdPosition = SIMD3<Float>(Float(majorRadius * cos(u)), 0, Float(majorRadius * sin(u)))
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

        for (edge, node) in qubitNodes.enumerated() {
            let color: NSColor
            if residual.contains(edge) {
                color = TorusPalette.residual
            } else if correction.contains(edge) {
                color = TorusPalette.correction
            } else if xErrors.contains(edge) && zErrors.contains(edge) {
                color = TorusPalette.both
            } else if xErrors.contains(edge) {
                color = TorusPalette.xError
            } else if zErrors.contains(edge) {
                color = TorusPalette.zError
            } else {
                color = TorusPalette.qubit
            }
            node.geometry?.firstMaterial?.diffuse.contents = color
            node.geometry?.firstMaterial?.emission.contents = color
        }
    }

    private func updateLogicalVisibility(_ visualization: TorusVisualization) {
        for node in logicalXNodes { node.isHidden = !visualization.showLogicalX }
        for node in logicalZNodes { node.isHidden = !visualization.showLogicalZ }
    }

    private func updateAnyons(_ visualization: TorusVisualization) {
        for child in dynamicNode.childNodes {
            child.removeFromParentNode()
        }

        let size = visualization.size
        guard size > 0 else { return }

        for vertex in visualization.anyonVertices {
            let x = vertex % size
            let y = vertex / size
            let u = 2 * Double.pi * Double(x) / Double(size)
            let v = 2 * Double.pi * Double(y) / Double(size)
            dynamicNode.addChildNode(
                anyonNode(at: point(u: u, v: v) + normal(u: u, v: v) * 0.12,
                          color: TorusPalette.eAnyon)
            )
        }

        for face in visualization.anyonFaces {
            let x = face % size
            let y = face / size
            let u = 2 * Double.pi * (Double(x) + 0.5) / Double(size)
            let v = 2 * Double.pi * (Double(y) + 0.5) / Double(size)
            dynamicNode.addChildNode(
                anyonNode(at: point(u: u, v: v) + normal(u: u, v: v) * 0.12,
                          color: TorusPalette.mAnyon)
            )
        }
    }

    private func anyonNode(at position: SIMD3<Float>, color: NSColor) -> SCNNode {
        let sphere = SCNSphere(radius: 0.09)
        sphere.segmentCount = 16

        let material = SCNMaterial()
        material.diffuse.contents = color
        material.emission.contents = color
        material.lightingModel = .constant
        sphere.materials = [material]

        let node = SCNNode(geometry: sphere)
        node.simdPosition = position
        return node
    }
}
