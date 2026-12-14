import SceneKit
import SwiftUI

/// A SwiftUI wrapper around the multi-qubit Bloch register scene.
struct RegisterView: NSViewRepresentable {
    var vectors: [SIMD3<Double>]

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> SCNView {
        SceneSupport.makeView(scene: context.coordinator.scene)
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        context.coordinator.update(vectors: vectors)
    }

    final class Coordinator {
        private let sceneBuilder = RegisterScene()
        var scene: SCNScene { sceneBuilder.scene }

        func update(vectors: [SIMD3<Double>]) {
            sceneBuilder.update(vectors: vectors)
        }
    }
}
