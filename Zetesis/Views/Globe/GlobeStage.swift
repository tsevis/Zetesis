import SceneKit
import SwiftUI

/// The globe in a window. It is drawn again only when something of it changes; clicks and drags go to what lies over it.
struct GlobeStage: NSViewRepresentable {
    let scene: GlobeScene
    let camera: GlobeCamera

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = scene.scene
        view.pointOfView = scene.eye
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = false
        view.setAccessibilityElement(false)
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) { scene.look(from: camera) }
}
