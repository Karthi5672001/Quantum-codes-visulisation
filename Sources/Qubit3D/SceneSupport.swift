import AppKit
import SceneKit

/// Shared SceneKit setup used by the Bloch sphere, register and Q-sphere views.
enum SceneSupport {
    @MainActor
    static func makeView(scene: SCNScene) -> SCNView {
        let view = SCNView()
        view.scene = scene
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling4X
        view.backgroundColor = NSColor(red: 0.035, green: 0.045, blue: 0.07, alpha: 1)
        view.rendersContinuously = false
        view.preferredFramesPerSecond = 60
        return view
    }

    @discardableResult
    static func addDefaultCamera(
        to scene: SCNScene,
        position: SCNVector3,
        target: SCNVector3 = SCNVector3Zero
    ) -> SCNNode {
        let camera = SCNCamera()
        camera.fieldOfView = 38
        camera.zNear = 0.05
        camera.zFar = 200

        let node = SCNNode()
        node.camera = camera
        node.position = position
        node.look(at: target, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        scene.rootNode.addChildNode(node)
        return node
    }

    static func addDefaultLights(to scene: SCNScene) {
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

    static func textNode(
        _ string: String,
        at position: SCNVector3,
        color: NSColor,
        scale: CGFloat = 0.16
    ) -> SCNNode {
        let text = SCNText(string: string, extrusionDepth: 0.002)
        text.font = NSFont.systemFont(ofSize: 1, weight: .medium)
        text.flatness = 0.08

        let material = SCNMaterial()
        material.diffuse.contents = color
        material.lightingModel = .constant
        text.materials = [material]

        let node = SCNNode(geometry: text)
        node.scale = SCNVector3(scale, scale, scale)
        node.position = position

        let billboard = SCNBillboardConstraint()
        billboard.freeAxes = .all
        node.constraints = [billboard]

        let (minBound, maxBound) = node.boundingBox
        node.pivot = SCNMatrix4MakeTranslation((minBound.x + maxBound.x) / 2,
                                              (minBound.y + maxBound.y) / 2, 0)
        return node
    }
}
