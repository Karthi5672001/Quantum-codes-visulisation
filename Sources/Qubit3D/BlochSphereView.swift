import SceneKit
import SwiftUI

/// A SwiftUI wrapper around a SceneKit view showing the Bloch sphere.
struct BlochSphereView: NSViewRepresentable {
    var vector: SIMD3<Double>

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling4X
        view.backgroundColor = NSColor(red: 0.035, green: 0.045, blue: 0.07, alpha: 1)
        view.rendersContinuously = false
        view.preferredFramesPerSecond = 60
        return view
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
