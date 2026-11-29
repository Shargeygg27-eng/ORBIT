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
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = true
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 35
        camera.position = SCNVector3(0,0,4.6)
        scene.rootNode.addChildNode(camera)
        view.pointOfView = camera
        let sphere = SCNSphere(radius: 1.15)
        sphere.segmentCount = 128
        let material = SCNMaterial()
        material.diffuse.contents = UIImage(named: "EarthDay") ?? Self.fallback()
        material.emission.contents = UIImage(named: "EarthNight") ?? UIColor.black
        material.emission.intensity = 0.75
        material.specular.contents = UIColor(white: 0.2, alpha: 1)
        sphere.materials = [material]
        let globe = SCNNode(geometry: sphere)
        globe.eulerAngles.x = 0.15
        scene.rootNode.addChildNode(globe)
        globe.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 100)))
        let atmosphere = SCNSphere(radius: 1.168)
        atmosphere.segmentCount = 96
        let air = SCNMaterial()
        air.lightingModel = .constant
        air.diffuse.contents = UIColor.white
        air.blendMode = .add
        air.writesToDepthBuffer = false
        air.shaderModifiers = [.fragment: """
        float rim = pow(1.0 - abs(dot(normalize(_surface.normal), normalize(_surface.view))), 4.0);
        _output.color = float4(0.35, 0.55, 0.85, rim * 0.42);
        """]
        atmosphere.materials = [air]
        scene.rootNode.addChildNode(SCNNode(geometry: atmosphere))
        let ring = SCNTorus(ringRadius: 1.42, pipeRadius: 0.0025)
        let rm = SCNMaterial()
        rm.lightingModel = .constant
        rm.diffuse.contents = UIColor(white: 0.65, alpha: 0.45)
        ring.materials = [rm]
        let orbit = SCNNode(geometry: ring)
        orbit.eulerAngles = SCNVector3(1.1, 0.1, -0.3)
        scene.rootNode.addChildNode(orbit)
        for (lat, lon) in [(52.2,21.0),(50.1,8.7),(51.5,-0.1),(40.7,-74.0),(35.7,139.7),(1.3,103.8)] {
            let a = lat * Double.pi / 180, b = lon * Double.pi / 180
            let dot = SCNNode(geometry: SCNSphere(radius: 0.018))
            dot.geometry?.firstMaterial?.lightingModel = .constant
            dot.geometry?.firstMaterial?.diffuse.contents = UIColor.systemRed
            dot.position = SCNVector3(Float(1.16*cos(a)*sin(b)),Float(1.16*sin(a)),Float(1.16*cos(a)*cos(b)))
            globe.addChildNode(dot)
            let halo = SCNNode(geometry: SCNSphere(radius: 0.037))
            halo.geometry?.firstMaterial?.lightingModel = .constant
            halo.geometry?.firstMaterial?.diffuse.contents = UIColor.red.withAlphaComponent(0.18)
            halo.geometry?.firstMaterial?.writesToDepthBuffer = false
            dot.addChildNode(halo)
        }
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 160
        scene.rootNode.addChildNode(ambient)
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 650
        key.eulerAngles = SCNVector3(-0.7, -0.8, 0)
        scene.rootNode.addChildNode(key)
        view.isPlaying = true
        return view
    }
    func updateUIView(_ view: SCNView, context: Context) {}
    static func fallback() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 1024, height: 512)).image { ctx in
            UIColor(red: 0.025, green: 0.045, blue: 0.075, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0,y: 0,width: 1024,height: 512))
        }
    }
}
