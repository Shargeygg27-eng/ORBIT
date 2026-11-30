import SwiftUI
import SceneKit
import UIKit

struct OrbitGlobe: UIViewRepresentable {
    let connected: Bool
    var motion: Bool = true
    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        let scene = SCNScene()
        view.scene = scene
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.isOpaque = false
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 1.15
        camera.position = SCNVector3(0,0,5)
        scene.rootNode.addChildNode(camera)
        view.pointOfView = camera
        let globe = SCNNode()
        scene.rootNode.addChildNode(globe)
        let depthSphere = SCNSphere(radius: 0.995)
        depthSphere.segmentCount = 128
        let depthMaterial = SCNMaterial()
        depthMaterial.colorBufferWriteMask = []
        depthMaterial.writesToDepthBuffer = true
        depthSphere.materials = [depthMaterial]
        let depthNode = SCNNode(geometry: depthSphere)
        depthNode.renderingOrder = -10
        scene.rootNode.addChildNode(depthNode)
        func point(_ lon: Double, _ lat: Double, _ radius: Double = 1.0) -> SCNVector3 {
            let a = lat * Double.pi / 180, b = lon * Double.pi / 180
            return SCNVector3(Float(radius*cos(a)*sin(b)),Float(radius*sin(a)),Float(radius*cos(a)*cos(b)))
        }
        func lines(_ paths: [[SCNVector3]], alpha: CGFloat) {
            var vertices = [SCNVector3]()
            var indices = [Int32]()
            for path in paths where path.count > 1 {
                let start = Int32(vertices.count)
                vertices.append(contentsOf: path)
                for i in 1..<path.count { indices.append(start + Int32(i-1)); indices.append(start + Int32(i)) }
            }
            guard !indices.isEmpty else { return }
            let data = indices.withUnsafeBufferPointer { Data(buffer: $0) }
            let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices)], elements: [SCNGeometryElement(data: data, primitiveType: .line, primitiveCount: indices.count/2, bytesPerIndex: 4)])
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            mat.diffuse.contents = UIColor.white.withAlphaComponent(alpha)
            mat.writesToDepthBuffer = false
            geometry.materials = [mat]
            globe.addChildNode(SCNNode(geometry: geometry))
        }
        if let url = Bundle.main.url(forResource: "Borders", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let paths = try? JSONDecoder().decode([[[Double]]].self, from: data) {
            lines(paths.map { $0.filter { $0.count >= 2 }.map { point($0[0], $0[1], 1.002) } }, alpha: 0.72)
        }
        var grid = [[SCNVector3]]()
        for lat in stride(from: -60, through: 60, by: 30) {
            grid.append((-180...180).map { point(Double($0), Double(lat)) })
        }
        for lon in stride(from: -180, to: 180, by: 45) {
            grid.append((-90...90).map { point(Double(lon), Double($0)) })
        }
        lines(grid, alpha: 0.045)
        let rim = SCNTorus(ringRadius: 1, pipeRadius: 0.003)
        rim.ringSegmentCount = 256
        rim.firstMaterial?.lightingModel = .constant
        rim.firstMaterial?.diffuse.contents = UIColor.white.withAlphaComponent(0.85)
        rim.firstMaterial?.emission.contents = UIColor.white.withAlphaComponent(0.35)
        let rimNode = SCNNode(geometry: rim)
        rimNode.eulerAngles.x = Float.pi/2
        scene.rootNode.addChildNode(rimNode)
        for (lat,lon) in [(52.2,21.0),(50.1,8.7),(51.5,-0.1),(40.7,-74.0),(35.7,139.7),(1.3,103.8)] {
            let dot = SCNNode(geometry: SCNSphere(radius: 0.012))
            dot.geometry?.firstMaterial?.lightingModel = .constant
            dot.geometry?.firstMaterial?.diffuse.contents = UIColor.systemRed
            dot.position = point(lon,lat,1.012)
            globe.addChildNode(dot)
            let halo = SCNNode(geometry: SCNSphere(radius: 0.027))
            halo.geometry?.firstMaterial?.lightingModel = .constant
            halo.geometry?.firstMaterial?.diffuse.contents = UIColor.red.withAlphaComponent(0.17)
            halo.geometry?.firstMaterial?.writesToDepthBuffer = false
            dot.addChildNode(halo)
            halo.runAction(.repeatForever(.sequence([.fadeOpacity(to: 0.35, duration: 1.5), .fadeOpacity(to: 1, duration: 1.5)])))
        }
        globe.eulerAngles.y = -0.25
        globe.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 100)))
        view.isPlaying = motion
        view.scene?.isPaused = !motion
        return view
    }
    func updateUIView(_ view: SCNView, context: Context) {
        view.isPlaying = motion
        view.scene?.isPaused = !motion
    }
}
