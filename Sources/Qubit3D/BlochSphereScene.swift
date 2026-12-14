import SceneKit

/// SceneKit scene for a single-qubit Bloch sphere.
final class BlochSphereScene {
    let scene = SCNScene()
    private let sphere = BlochSphereNode()

    init() {
        scene.rootNode.addChildNode(sphere.node)
        SceneSupport.addDefaultCamera(to: scene, position: SCNVector3(2.3, 1.7, 3.2))
        SceneSupport.addDefaultLights(to: scene)
    }

    func update(vector: SIMD3<Double>, animated: Bool) {
        sphere.update(vector: vector, animated: animated)
    }
}
