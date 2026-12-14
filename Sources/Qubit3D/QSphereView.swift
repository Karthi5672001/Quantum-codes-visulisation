import QubitCore
import SceneKit
import SwiftUI

/// A SwiftUI wrapper around the Q-sphere scene.
struct QSphereView: NSViewRepresentable {
    var entries: [QSphereEntry]
    var qubitCount: Int

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> SCNView {
        SceneSupport.makeView(scene: context.coordinator.scene)
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        context.coordinator.update(entries: entries, qubitCount: qubitCount)
    }

    final class Coordinator {
        private let sceneBuilder = QSphereScene()
        var scene: SCNScene { sceneBuilder.scene }

        func update(entries: [QSphereEntry], qubitCount: Int) {
            sceneBuilder.update(entries: entries, qubitCount: qubitCount, animated: true)
        }
    }
}
