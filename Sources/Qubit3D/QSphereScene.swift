import AppKit
import QuartzCore
import SceneKit
import QubitCore
import simd

/// SceneKit scene that lays out a quantum state on a Q-sphere.
///
/// Each basis state sits on a latitude ring determined by its Hamming weight.
/// Distance from the center is the amplitude magnitude, node color is the
/// relative phase, and node size grows with probability.
final class QSphereScene {
    let scene = SCNScene()

    private struct StateNode {
        let node: SCNNode
        let material: SCNMaterial
        let label: SCNNode
    }

    private var nodes: [Int: StateNode] = [:]
    private var qubitCount = 0

    init() {
        buildCage()
        SceneSupport.addDefaultCamera(to: scene, position: SCNVector3(2.2, 1.5, 3.0))
        SceneSupport.addDefaultLights(to: scene)
    }

    func update(entries: [QSphereEntry], qubitCount: Int, animated: Bool) {
        if qubitCount != self.qubitCount {
            for stateNode in nodes.values {
                stateNode.node.removeFromParentNode()
                stateNode.label.removeFromParentNode()
            }
            nodes.removeAll()
            self.qubitCount = qubitCount
        }

        let positions = layout(for: entries, qubitCount: qubitCount)
        var entryByIndex: [Int: QSphereEntry] = [:]
        for entry in entries {
            entryByIndex[entry.basisIndex] = entry
        }

        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 0.35 : 0
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

        for (basisIndex, position) in positions {
            guard let entry = entryByIndex[basisIndex] else { continue }
            let stateNode = nodes[basisIndex] ?? makeNode(for: basisIndex)
            stateNode.node.isHidden = false
            stateNode.label.isHidden = entry.probability < 0.01

            let color = PhasePalette.nsColor(for: entry.phase)
            stateNode.material.diffuse.contents = color
            stateNode.material.emission.contents = color

            stateNode.node.simdPosition = position
            let radius = Float(0.022 + 0.035 * entry.probability)
            stateNode.node.simdScale = SIMD3<Float>(repeating: radius)

            let length = simd_length(position)
            if length > 1e-6 {
                stateNode.label.simdPosition = position + position / length * 0.12
            } else {
                stateNode.label.simdPosition = position
            }
        }

        for (basisIndex, stateNode) in nodes where positions[basisIndex] == nil {
            stateNode.node.isHidden = true
            stateNode.label.isHidden = true
        }

        SCNTransaction.commit()
    }

    // MARK: - Layout

    private func layout(for entries: [QSphereEntry], qubitCount: Int) -> [Int: SIMD3<Float>] {
        var positions: [Int: SIMD3<Float>] = [:]
        let grouped = Dictionary(grouping: entries, by: \.hammingWeight)

        for (weight, group) in grouped {
            let sorted = group.sorted { $0.basisIndex < $1.basisIndex }
            let theta = Double.pi * Double(weight) / Double(max(qubitCount, 1))
            let ringRotation = Double(weight) * 0.5
            for (indexInRing, entry) in sorted.enumerated() {
                let phi = 2 * Double.pi * Double(indexInRing) / Double(sorted.count) + ringRotation
                let direction = SIMD3<Double>(
                    sin(theta) * cos(phi),
                    cos(theta),
                    sin(theta) * sin(phi)
                )
                let position = direction * entry.magnitude
                positions[entry.basisIndex] = SIMD3<Float>(
                    Float(position.x),
                    Float(position.y),
                    Float(position.z)
                )
            }
        }
        return positions
    }

    // MARK: - Scene construction

    private func makeNode(for basisIndex: Int) -> StateNode {
        let geometry = SCNSphere(radius: 1)
        geometry.segmentCount = 24

        let material = SCNMaterial()
        material.lightingModel = .constant
        geometry.materials = [material]

        let node = SCNNode(geometry: geometry)
        scene.rootNode.addChildNode(node)

        let label = SceneSupport.textNode(
            "|\(bitString(basisIndex))⟩",
            at: SCNVector3Zero,
            color: NSColor(white: 0.85, alpha: 1),
            scale: 0.11
        )
        scene.rootNode.addChildNode(label)

        let stateNode = StateNode(node: node, material: material, label: label)
        nodes[basisIndex] = stateNode
        return stateNode
    }

    private func buildCage() {
        let ringMaterial = SCNMaterial()
        ringMaterial.diffuse.contents = NSColor(white: 0.6, alpha: 1)
        ringMaterial.lightingModel = .constant
        ringMaterial.transparency = 0.15

        let rotations: [SCNVector4] = [
            SCNVector4(1, 0, 0, 0),
            SCNVector4(1, 0, 0, Float.pi / 2),
            SCNVector4(0, 0, 1, Float.pi / 2),
        ]

        for rotation in rotations {
            let torus = SCNTorus(ringRadius: 1, pipeRadius: 0.003)
            torus.ringSegmentCount = 128
            torus.pipeSegmentCount = 8
            torus.materials = [ringMaterial]
            let ringNode = SCNNode(geometry: torus)
            ringNode.rotation = rotation
            scene.rootNode.addChildNode(ringNode)
        }
    }

    private func bitString(_ index: Int) -> String {
        var bits = ""
        for qubit in stride(from: qubitCount - 1, through: 0, by: -1) {
            bits.append((index >> qubit) & 1 == 1 ? "1" : "0")
        }
        return bits
    }
}
