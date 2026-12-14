import Foundation
import SceneKit
import SwiftUI

/// A SwiftUI wrapper around the toric-code torus scene.
struct TorusView: NSViewRepresentable {
    var visualization: TorusVisualization
    var onInspect: @MainActor (Int, Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onInspect: onInspect)
    }

    func makeNSView(context: Context) -> SCNView {
        let view = SceneSupport.makeView(scene: context.coordinator.scene)
        let click = NSClickGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleClick(_:))
        )
        view.addGestureRecognizer(click)
        context.coordinator.view = view
        return view
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        context.coordinator.onInspect = onInspect
        context.coordinator.update(visualization)
    }

    @MainActor
    final class Coordinator: NSObject {
        private let sceneBuilder = TorusScene()
        var scene: SCNScene { sceneBuilder.scene }

        weak var view: SCNView?
        var onInspect: @MainActor (Int, Int) -> Void
        private var currentSize = 0

        init(onInspect: @escaping @MainActor (Int, Int) -> Void) {
            self.onInspect = onInspect
            super.init()
        }

        func update(_ visualization: TorusVisualization) {
            currentSize = visualization.size
            sceneBuilder.update(visualization)
        }

        /// Maps a click on the torus surface back to lattice cell coordinates.
        @objc func handleClick(_ recognizer: NSClickGestureRecognizer) {
            guard let view = recognizer.view as? SCNView, currentSize > 0 else { return }
            let location = recognizer.location(in: view)
            guard let hit = view.hitTest(location, options: nil).first else { return }

            let world = hit.worldCoordinates
            let x = Double(world.x)
            let y = Double(world.y)
            let z = Double(world.z)

            let radial = (x * x + z * z).squareRoot()
            var u = atan2(z, x)
            var v = atan2(y, radial - TorusScene.majorRadius)
            if u < 0 { u += 2 * .pi }
            if v < 0 { v += 2 * .pi }

            let cellX = Int(u / (2 * .pi) * Double(currentSize))
            let cellY = Int(v / (2 * .pi) * Double(currentSize))
            onInspect(cellX, cellY)
        }
    }
}
