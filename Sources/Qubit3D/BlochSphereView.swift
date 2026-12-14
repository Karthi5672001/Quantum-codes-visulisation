import SceneKit
import SwiftUI

/// A SwiftUI wrapper around a SceneKit view showing the Bloch sphere.
struct BlochSphereView: NSViewRepresentable {
    var vector: SIMD3<Double>

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> SCNView {
        SceneSupport.makeView(scene: context.coordinator.scene)
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        context.coordinator.update(vector: vector)
    }

    final class Coordinator {
        private let sceneBuilder = BlochSphereScene()
        var scene: SCNScene { sceneBuilder.scene }

        func update(vector: SIMD3<Double>) {
            sceneBuilder.update(vector: vector, animated: true)
        }
    }
}
