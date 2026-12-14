import AppKit
import SceneKit

/// SceneKit scene showing one Bloch sphere per qubit in a horizontal row.
final class RegisterScene {
    let scene = SCNScene()

    private let spacing: CGFloat = 2.9
    private var spheres: [BlochSphereNode] = []
    private var labels: [SCNNode] = []
    private var cameraNode: SCNNode?
    private var currentCount = 0

    init() {
        SceneSupport.addDefaultLights(to: scene)
    }

    func update(vectors: [SIMD3<Double>]) {
        if vectors.count != currentCount {
            rebuild(count: vectors.count)
        }
        for (index, vector) in vectors.enumerated() where index < spheres.count {
            spheres[index].update(vector: vector, animated: true)
        }
    }

    private func rebuild(count: Int) {
        for sphere in spheres {
            sphere.node.removeFromParentNode()
        }
        for label in labels {
            label.removeFromParentNode()
        }
        cameraNode?.removeFromParentNode()
        spheres = []
        labels = []
        currentCount = count

        for index in 0..<count {
            let sphere = BlochSphereNode(showsEquatorLabels: false)
            let x = (CGFloat(index) - CGFloat(count - 1) / 2) * spacing
            sphere.node.position = SCNVector3(x, 0, 0)
            scene.rootNode.addChildNode(sphere.node)
            spheres.append(sphere)

            let label = SceneSupport.textNode(
                "q\(index)",
                at: SCNVector3(x, 1.4, 0),
                color: NSColor(white: 0.85, alpha: 1),
                scale: 0.18
            )
            scene.rootNode.addChildNode(label)
            labels.append(label)
        }

        let distance = 3.6 + 2.0 * CGFloat(max(count - 1, 0))
        cameraNode = SceneSupport.addDefaultCamera(
            to: scene,
            position: SCNVector3(0, 1.1, distance)
        )
    }
}
