import SwiftUI
import SceneKit
import UIKit

struct OrbitGlobe: UIViewRepresentable {
    let connected: Bool
    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        let scene = SCNScene()
        view.scene = scene
        view.backgroundColor = .clear
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling4X
        let camera = SCNNode(); camera.camera = SCNCamera(); camera.position = SCNVector3(0,0,6.8); scene.rootNode.addChildNode(camera); view.pointOfView = camera
        let globe = SCNNode(geometry: SCNSphere(radius: 1.15))
        let material = SCNMaterial(); material.diffuse.contents = UIColor(red: 0.035, green: 0.12, blue: 0.24, alpha: 1); material.specular.contents = UIColor.cyan; material.shininess = 0.45
        globe.geometry?.materials = [material]; scene.rootNode.addChildNode(globe)
        let grid = SCNNode(); globe.addChildNode(grid)
        func ring(_ radius: CGFloat, _ color: UIColor, _ thickness: CGFloat) -> SCNNode {
            let shape = SCNTorus(ringRadius: radius, pipeRadius: thickness); let m = SCNMaterial(); m.diffuse.contents = color; m.emission.contents = color; shape.materials = [m]; return SCNNode(geometry: shape)
        }
        for latitude in stride(from: -60, through: 60, by: 30) {
            let a = Double(latitude) * .pi / 180
            let line = ring(CGFloat(1.155 * cos(a)), UIColor.systemTeal.withAlphaComponent(0.55), 0.006)
            line.position.y = Float(1.155 * sin(a)); grid.addChildNode(line)
        }
        for longitude in stride(from: 0, to: 180, by: 30) {
            let line = ring(1.155, UIColor.systemTeal.withAlphaComponent(0.55), 0.006)
            line.eulerAngles = SCNVector3(Float.pi/2, Float(longitude) * Float.pi/180, 0); grid.addChildNode(line)
        }
        globe.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 36)))
        for (i, angle) in [Float(0.55), -0.75].enumerated() {
            let orbit = ring(1.58 + CGFloat(i)*0.12, i == 0 ? .systemBlue : .systemPurple, 0.012)
            orbit.eulerAngles = SCNVector3(0.8, 0, angle); orbit.name = "orbit\(i)"; scene.rootNode.addChildNode(orbit)
            let satellite = SCNNode(geometry: SCNSphere(radius: 0.045)); satellite.geometry?.firstMaterial?.emission.contents = UIColor.cyan; satellite.position.x = Float(1.58 + CGFloat(i)*0.12); orbit.addChildNode(satellite)
            orbit.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat.pi*2, z: 0, duration: Double(12+i*5))))
        }
        let ambient = SCNNode(); ambient.light = SCNLight(); ambient.light?.type = .ambient; ambient.light?.intensity = 350; scene.rootNode.addChildNode(ambient)
        let key = SCNNode(); key.light = SCNLight(); key.light?.type = .omni; key.light?.intensity = 950; key.position = SCNVector3(-3,4,5); scene.rootNode.addChildNode(key)
        view.isPlaying = true
        return view
    }
    func updateUIView(_ view: SCNView, context: Context) {
        for i in 0...1 {
            let color: UIColor = connected ? .systemTeal : (i == 0 ? .systemBlue : .systemPurple)
            if let material = view.scene?.rootNode.childNode(withName: "orbit\(i)", recursively: false)?.geometry?.firstMaterial {
                material.diffuse.contents = color; material.emission.contents = color
            }
        }
    }
}
