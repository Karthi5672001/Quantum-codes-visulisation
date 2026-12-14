import SceneKit
import SwiftUI

/// A SwiftUI wrapper around the toric-code torus scene.
struct TorusView: NSViewRepresentable {
    var visualization: TorusVisualization

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> SCNView {
        SceneSupport.makeView(scene: context.coordinator.scene)
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        context.coordinator.update(visualization)
    }

    final class Coordinator {
        private let sceneBuilder = TorusScene()
        var scene: SCNScene { sceneBuilder.scene }

        func update(_ visualization: TorusVisualization) {
            sceneBuilder.update(visualization)
        }
    }
}
