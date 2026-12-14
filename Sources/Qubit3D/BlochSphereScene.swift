import AppKit
import QuartzCore
import SceneKit
import simd

/// Builds and animates the SceneKit scene for a single-qubit Bloch sphere.
///
/// Bloch coordinates are mapped to the scene as `(x, y, z) -> (x, z, y)` so the
/// computational axis (`z`) points up, matching the usual textbook picture.
final class BlochSphereScene {
    let scene = SCNScene()

    private let shaftNode = SCNNode()
    private let headNode = SCNNode()
    private let shaftGeometry = SCNCylinder(radius: 0.012, height: 1)
    private let headGeometry = SCNCone(topRadius: 0, bottomRadius: 0.05, height: 0.14)

    init() {
        buildSphere()
        buildRings()
        buildAxes()
        buildLabels()
        buildArrow()
        buildCameraAndLights()
    }

    // MARK: - State updates

    func update(vector: SIMD3<Double>, animated: Bool) {
        let sceneVector = SIMD3<Float>(Float(vector.x), Float(vector.z), Float(vector.y))
        let length = simd_length(sceneVector)

        let shouldHide = length < 0.02
        shaftNode.isHidden = shouldHide
        headNode.isHidden = shouldHide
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

        scene.rootNode.addChildNode(SCNNode(geometry: sphere))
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
            let node = SCNNode(geometry: torus)
            node.rotation = rotation
            scene.rootNode.addChildNode(node)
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

            let node = SCNNode(geometry: cylinder)
            let dir = simd_normalize(SIMD3<Float>(Float(direction.x), Float(direction.y), Float(direction.z)))
            node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: dir)
            scene.rootNode.addChildNode(node)
        }
    }

    private func buildLabels() {
        let labels: [(String, SCNVector3, NSColor)] = [
            ("|0⟩", SCNVector3(0, 1.32, 0), NSColor(red: 0.35, green: 0.85, blue: 1.0, alpha: 1)),
            ("|1⟩", SCNVector3(0, -1.32, 0), NSColor(red: 0.35, green: 0.85, blue: 1.0, alpha: 1)),
            ("|+⟩", SCNVector3(1.32, 0, 0), NSColor(white: 0.85, alpha: 1)),
            ("|−⟩", SCNVector3(-1.32, 0, 0), NSColor(white: 0.85, alpha: 1)),
            ("|+i⟩", SCNVector3(0, 0, 1.32), NSColor(white: 0.85, alpha: 1)),
            ("|−i⟩", SCNVector3(0, 0, -1.32), NSColor(white: 0.85, alpha: 1)),
        ]

        for (text, position, color) in labels {
            scene.rootNode.addChildNode(textNode(text, at: position, color: color))
        }
    }

    private func textNode(_ string: String, at position: SCNVector3, color: NSColor) -> SCNNode {
        let text = SCNText(string: string, extrusionDepth: 0.002)
        text.font = NSFont.systemFont(ofSize: 1, weight: .medium)
        text.flatness = 0.08

        let material = SCNMaterial()
        material.diffuse.contents = color
        material.lightingModel = .constant
        text.materials = [material]

        let node = SCNNode(geometry: text)
        node.scale = SCNVector3(0.16, 0.16, 0.16)
        node.position = position

        let billboard = SCNBillboardConstraint()
        billboard.freeAxes = .all
        node.constraints = [billboard]

        let (minBound, maxBound) = node.boundingBox
        node.pivot = SCNMatrix4MakeTranslation((minBound.x + maxBound.x) / 2,
                                              (minBound.y + maxBound.y) / 2, 0)
        return node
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
        scene.rootNode.addChildNode(shaftNode)
        scene.rootNode.addChildNode(headNode)
    }

    private func buildCameraAndLights() {
        let camera = SCNCamera()
        camera.fieldOfView = 38
        camera.zNear = 0.05
        camera.zFar = 200

        let cameraNode = SCNNode()
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(2.3, 1.7, 3.2)
        cameraNode.look(at: SCNVector3(0, 0, 0), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        scene.rootNode.addChildNode(cameraNode)

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 500
        ambient.color = NSColor(white: 0.8, alpha: 1)
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        let key = SCNLight()
        key.type = .omni
        key.intensity = 800
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.position = SCNVector3(3, 4, 3)
        scene.rootNode.addChildNode(keyNode)
    }
}
