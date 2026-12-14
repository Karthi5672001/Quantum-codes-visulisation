import AppKit
import QuartzCore
import SceneKit
import simd

/// A self-contained Bloch sphere node with axes, labels and an animated state arrow.
///
/// Bloch coordinates are mapped to the scene as `(x, y, z) -> (x, z, y)` so the
/// computational axis (`z`) points up, matching the usual textbook picture.
final class BlochSphereNode {
    let node = SCNNode()

    private let shaftNode = SCNNode()
    private let headNode = SCNNode()
    private let mixedNode = SCNNode()
    private let shaftGeometry = SCNCylinder(radius: 0.012, height: 1)
    private let headGeometry = SCNCone(topRadius: 0, bottomRadius: 0.05, height: 0.14)

    init(showsEquatorLabels: Bool = true) {
        buildSphere()
        buildRings()
        buildAxes()
        buildLabels(showsEquatorLabels: showsEquatorLabels)
        buildArrow()
        buildMixedMarker()
    }

    func update(vector: SIMD3<Double>, animated: Bool) {
        let sceneVector = SIMD3<Float>(Float(vector.x), Float(vector.z), Float(vector.y))
        let length = simd_length(sceneVector)

        let shouldHide = length < 0.02
        shaftNode.isHidden = shouldHide
        headNode.isHidden = shouldHide
        mixedNode.isHidden = !shouldHide
        guard !shouldHide else { return }

        let direction = simd_normalize(sceneVector)
        let orientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: direction)
        let headHeight = Float(headGeometry.height)
        let shaftLength = max(length - headHeight * 0.8, 0.02)

        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 0.35 : 0
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

        shaftNode.simdOrientation = orientation
        shaftNode.simdScale = SIMD3<Float>(1, shaftLength, 1)
        shaftNode.simdPosition = direction * (shaftLength / 2)

        headNode.simdOrientation = orientation
        headNode.simdPosition = direction * (shaftLength + headHeight / 2)

        SCNTransaction.commit()
    }

    // MARK: - Scene construction

    private func buildSphere() {
        let sphere = SCNSphere(radius: 1)
        sphere.segmentCount = 64

        let material = SCNMaterial()
        material.diffuse.contents = NSColor(red: 0.2, green: 0.5, blue: 1.0, alpha: 1)
        material.lightingModel = .constant
        material.transparency = 0.06
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        sphere.materials = [material]

        node.addChildNode(SCNNode(geometry: sphere))
    }

    private func buildRings() {
        let ringMaterial = SCNMaterial()
        ringMaterial.diffuse.contents = NSColor(white: 0.6, alpha: 1)
        ringMaterial.lightingModel = .constant
        ringMaterial.transparency = 0.22

        let rotations: [SCNVector4] = [
            SCNVector4(1, 0, 0, 0),                  // equator (x-z plane)
            SCNVector4(1, 0, 0, Float.pi / 2),        // x-y plane
            SCNVector4(0, 0, 1, Float.pi / 2),        // y-z plane
        ]

        for rotation in rotations {
            let torus = SCNTorus(ringRadius: 1, pipeRadius: 0.0035)
            torus.ringSegmentCount = 128
            torus.pipeSegmentCount = 8
            torus.materials = [ringMaterial]
            let ringNode = SCNNode(geometry: torus)
            ringNode.rotation = rotation
            node.addChildNode(ringNode)
        }
    }

    private func buildAxes() {
        let axes: [(SCNVector3, NSColor)] = [
            (SCNVector3(0, 1, 0), NSColor(red: 0.35, green: 0.85, blue: 1.0, alpha: 0.45)),  // Z
            (SCNVector3(1, 0, 0), NSColor(white: 0.7, alpha: 0.25)),                       // X
            (SCNVector3(0, 0, 1), NSColor(white: 0.7, alpha: 0.25)),                       // Y
        ]

        for (direction, color) in axes {
            let cylinder = SCNCylinder(radius: 0.003, height: 2.5)
            let material = SCNMaterial()
            material.diffuse.contents = color
            material.lightingModel = .constant
            cylinder.materials = [material]

            let axisNode = SCNNode(geometry: cylinder)
            let dir = simd_normalize(SIMD3<Float>(Float(direction.x), Float(direction.y), Float(direction.z)))
            axisNode.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: dir)
            node.addChildNode(axisNode)
        }
    }

    private func buildLabels(showsEquatorLabels: Bool) {
        let poleColor = NSColor(red: 0.35, green: 0.85, blue: 1.0, alpha: 1)
        let equatorColor = NSColor(white: 0.85, alpha: 1)

        var labels: [(String, SCNVector3, NSColor)] = [
            ("|0⟩", SCNVector3(0, 1.32, 0), poleColor),
            ("|1⟩", SCNVector3(0, -1.32, 0), poleColor),
        ]

        if showsEquatorLabels {
            labels += [
                ("|+⟩", SCNVector3(1.32, 0, 0), equatorColor),
                ("|−⟩", SCNVector3(-1.32, 0, 0), equatorColor),
                ("|+i⟩", SCNVector3(0, 0, 1.32), equatorColor),
                ("|−i⟩", SCNVector3(0, 0, -1.32), equatorColor),
            ]
        }

        for (text, position, color) in labels {
            node.addChildNode(SceneSupport.textNode(text, at: position, color: color))
        }
    }

    private func buildArrow() {
        let material = SCNMaterial()
        material.diffuse.contents = NSColor(red: 0.25, green: 0.85, blue: 1.0, alpha: 1)
        material.emission.contents = NSColor(red: 0.1, green: 0.45, blue: 0.6, alpha: 1)
        material.lightingModel = .constant

        shaftGeometry.materials = [material]
        headGeometry.materials = [material]

        shaftNode.geometry = shaftGeometry
        headNode.geometry = headGeometry
        node.addChildNode(shaftNode)
        node.addChildNode(headNode)
    }

    /// A neutral center dot shown when the reduced state is maximally mixed
    /// (an entangled qubit has no local Bloch vector to draw).
    private func buildMixedMarker() {
        let sphere = SCNSphere(radius: 0.04)
        sphere.segmentCount = 16

        let material = SCNMaterial()
        material.diffuse.contents = NSColor(white: 0.8, alpha: 1)
        material.emission.contents = NSColor(white: 0.35, alpha: 1)
        material.lightingModel = .constant
        sphere.materials = [material]

        mixedNode.geometry = sphere
        mixedNode.isHidden = true
        node.addChildNode(mixedNode)
    }
}
