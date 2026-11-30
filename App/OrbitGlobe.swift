import SwiftUI
import SceneKit
import UIKit

struct OrbitMapLocation: Identifiable, Hashable {
    let id: String
    let name: String
    let latitude: Double
    let longitude: Double
    static let catalog: [Self] = [
        .init(id: "DE", name: "Германия", latitude: 51.2, longitude: 10.4),
        .init(id: "NL", name: "Нидерланды", latitude: 52.3, longitude: 5.3),
        .init(id: "FI", name: "Финляндия", latitude: 62, longitude: 26),
        .init(id: "SE", name: "Швеция", latitude: 61, longitude: 15),
        .init(id: "GB", name: "Великобритания", latitude: 54, longitude: -2),
        .init(id: "FR", name: "Франция", latitude: 46.6, longitude: 2.5),
        .init(id: "PL", name: "Польша", latitude: 52, longitude: 19),
        .init(id: "CH", name: "Швейцария", latitude: 47, longitude: 8),
        .init(id: "AT", name: "Австрия", latitude: 47.6, longitude: 14),
        .init(id: "US", name: "США", latitude: 39, longitude: -98),
        .init(id: "CA", name: "Канада", latitude: 55, longitude: -106),
        .init(id: "JP", name: "Япония", latitude: 36.2, longitude: 138.3),
        .init(id: "SG", name: "Сингапур", latitude: 1.35, longitude: 103.8),
        .init(id: "TR", name: "Турция", latitude: 39, longitude: 35),
        .init(id: "RU", name: "Россия", latitude: 58, longitude: 65),
        .init(id: "AE", name: "ОАЭ", latitude: 24, longitude: 54),
        .init(id: "HK", name: "Гонконг", latitude: 22.3, longitude: 114.2)
    ]
    static func find(_ code: String?) -> Self? { catalog.first { $0.id == code } }
    // A flag in a provider-supplied name is a declared country, not IP geolocation.
    static func declared(_ name: String) -> Self? {
        let scalars = Array(name.unicodeScalars)
        guard scalars.count >= 2 else { return nil }
        for i in 0..<(scalars.count - 1) {
            let a = scalars[i].value, b = scalars[i+1].value
            if (127462...127487).contains(a), (127462...127487).contains(b),
               let x = UnicodeScalar(a - 127462 + 65), let y = UnicodeScalar(b - 127462 + 65) {
                return find(String(x) + String(y))
            }
        }
        return nil
    }
}
struct OrbitMapMarker: Hashable {
    let id: UUID
    let location: OrbitMapLocation
}

struct OrbitGlobe: UIViewRepresentable {
    let connected: Bool
    var motion = true
    var celestial = false
    var glow = 0.65
    var markers: [OrbitMapMarker] = []
    var selected: UUID? = nil
    var onSelect: (UUID) -> Void = { _ in }
    final class Coordinator: NSObject {
        let globe = SCNNode(), cloud = SCNNode(), points = SCNNode(), rim = SCNNode()
        let surface = SCNMaterial(), cloudMaterial = SCNMaterial(), rimMaterial = SCNMaterial()
        var markerSnapshot: [OrbitMapMarker] = []
        var selection: UUID?
        var rotation = false
        var onSelect: (UUID) -> Void = { _ in }
        weak var view: SCNView?
        @objc func tap(_ gesture: UITapGestureRecognizer) {
            guard let view else { return }
            // Only choose frontmost visible red marker, not a marker behind the planet.
            guard let hit = view.hitTest(gesture.location(in: view), options: nil).first,
                  let name = hit.node.name, let id = UUID(uuidString: name) else { return }
            onSelect(id)
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    private func image(_ name: String, ext: String = "jpg") -> UIImage? {
        Bundle.main.url(forResource: name, withExtension: ext).flatMap { UIImage(contentsOfFile: $0.path) }
    }
    private func point(_ longitude: Double, _ latitude: Double, _ radius: Float = 1) -> SCNVector3 {
        let a = latitude * .pi / 180, b = longitude * .pi / 180
        return SCNVector3(radius * Float(cos(a)*sin(b)), radius * Float(sin(a)), radius * Float(cos(a)*cos(b)))
    }
    // Explicit geographic UVs keep pin longitude and satellite imagery aligned.
    private func sphere(_ radius: Float) -> SCNGeometry {
        let nx = 128, ny = 64
        var vertices: [SCNVector3] = [], normals: [SCNVector3] = []
        var uv: [CGPoint] = [], indices: [Int32] = []
        for j in 0...ny {
            for i in 0...nx {
                let u = Double(i)/Double(nx), v = Double(j)/Double(ny)
                let n = point(u*360-180, 90-v*180)
                normals.append(n)
                vertices.append(SCNVector3(n.x*radius,n.y*radius,n.z*radius))
                uv.append(CGPoint(x: u, y: v))
            }
        }
        for j in 0..<ny {
            for i in 0..<nx {
                let a = Int32(j*(nx+1)+i), b = a+1, c = a+Int32(nx+1), d = c+1
                indices += [a,c,b,b,c,d]
            }
        }
        let bytes = indices.withUnsafeBufferPointer { Data(buffer: $0) }
        return SCNGeometry(sources: [.init(vertices: vertices), .init(normals: normals), .init(textureCoordinates: uv)],
            elements: [.init(data: bytes, primitiveType: .triangles, primitiveCount: indices.count/3, bytesPerIndex: 4)])
    }
    func makeUIView(context: Context) -> SCNView {
        let c = context.coordinator, view = SCNView(), scene = SCNScene()
        c.view = view; view.scene = scene; view.backgroundColor = .clear
        view.isOpaque = false; view.antialiasingMode = .multisampling4X
        view.rendersContinuously = false
        let camera = SCNNode(); camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 1.18
        camera.position = SCNVector3(0,0,5)
        scene.rootNode.addChildNode(camera); view.pointOfView = camera
        let ambient = SCNNode(); ambient.light = SCNLight(); ambient.light?.type = .ambient
        ambient.light?.color = UIColor(red: 0.52, green: 0.45, blue: 0.75, alpha: 1)
        ambient.light?.intensity = 230; scene.rootNode.addChildNode(ambient)
        let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional
        sun.light?.color = UIColor(red: 0.86, green: 0.81, blue: 1, alpha: 1)
        sun.light?.intensity = 780; sun.eulerAngles = SCNVector3(-0.4,-0.65,0)
        scene.rootNode.addChildNode(sun)
        c.surface.lightingModel = .blinn
        c.surface.diffuse.contents = image("OrbitEarthDay") ?? UIColor(white: 0.14, alpha: 1)
        c.surface.emission.contents = image("OrbitEarthNight") ?? UIColor.black
        c.surface.specular.contents = UIColor(white: 0.12, alpha: 1)
        c.surface.shininess = 28
        c.surface.isDoubleSided = true
        c.globe.geometry = sphere(1); c.globe.geometry?.materials = [c.surface]
        scene.rootNode.addChildNode(c.globe); c.globe.addChildNode(c.points)
        c.cloud.geometry = sphere(1.012)
        c.cloudMaterial.diffuse.contents = UIColor(white: 0.87, alpha: 1)
        c.cloudMaterial.transparent.contents = image("OrbitCloudAlpha", ext: "png") ?? UIColor.clear
        c.cloudMaterial.transparencyMode = .aOne
        c.cloudMaterial.lightingModel = .lambert
        c.cloudMaterial.writesToDepthBuffer = false
        c.cloud.geometry?.materials = [c.cloudMaterial]
        c.cloud.renderingOrder = 2
        scene.rootNode.addChildNode(c.cloud)
        let ring = SCNTorus(ringRadius: 1.022, pipeRadius: 0.004)
        ring.ringSegmentCount = 192
        c.rimMaterial.lightingModel = .constant; c.rimMaterial.writesToDepthBuffer = false
        ring.materials = [c.rimMaterial]; c.rim.geometry = ring
        c.rim.eulerAngles.x = .pi/2; scene.rootNode.addChildNode(c.rim)
        c.globe.eulerAngles.y = -0.2; c.cloud.eulerAngles.y = -0.2
        let tap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap(_:)))
        view.addGestureRecognizer(tap)
        return view
    }
    func updateUIView(_ view: SCNView, context: Context) {
        let c = context.coordinator; c.onSelect = onSelect
        let strength = max(0,min(1,glow))
        c.surface.diffuse.intensity = celestial ? (connected ? 0.85 : 0.56) : (connected ? 0.65 : 0.43)
        c.surface.emission.intensity = celestial ? (connected ? 0.85 : 0.60) : 0.35
        c.cloudMaterial.transparency = celestial ? 0.56 : 0.28
        c.rimMaterial.diffuse.contents = UIColor(red: 0.73, green: 0.60, blue: 1, alpha: CGFloat(strength * (connected ? 0.92 : 0.55)))
        c.rim.opacity = CGFloat(strength)
        if c.markerSnapshot != markers || c.selection != selected {
            c.points.childNodes.forEach { $0.removeFromParentNode() }
            for marker in markers {
                let dot = SCNNode(geometry: SCNSphere(radius: marker.id == selected ? 0.024 : 0.016))
                let mat = SCNMaterial(); mat.lightingModel = .constant
                mat.diffuse.contents = UIColor.systemRed; mat.emission.contents = UIColor.systemRed
                dot.geometry?.materials = [mat]; dot.name = marker.id.uuidString
                dot.position = point(marker.location.longitude, marker.location.latitude, 1.033)
                c.points.addChildNode(dot)
            }
            if c.selection != selected, let target = markers.first(where: { $0.id == selected }) {
                c.globe.removeAction(forKey: "spin"); c.cloud.removeAction(forKey: "spin")
                c.rotation = false
                SCNTransaction.begin(); SCNTransaction.animationDuration = motion ? 0.85 : 0
                c.globe.eulerAngles.y = -Float(target.location.longitude * .pi/180)
                c.globe.eulerAngles.x = Float(target.location.latitude * .pi/180)
                c.cloud.eulerAngles = c.globe.eulerAngles
                SCNTransaction.commit()
            }
            c.markerSnapshot = markers; c.selection = selected
        }
        let animate = motion && !ProcessInfo.processInfo.isLowPowerModeEnabled && selected == nil
        if animate != c.rotation {
            c.globe.removeAction(forKey: "spin"); c.cloud.removeAction(forKey: "spin")
            if animate {
                c.globe.runAction(.repeatForever(.rotateBy(x: 0,y: .pi*2,z: 0,duration: 110)), forKey: "spin")
                c.cloud.runAction(.repeatForever(.rotateBy(x: 0,y: .pi*2,z: 0,duration: 96)), forKey: "spin")
            }
            c.rotation = animate
        }
        view.preferredFramesPerSecond = celestial ? 30 : 24
        view.isPlaying = animate
        view.setNeedsDisplay()
    }
    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        view.isPlaying = false; view.scene = nil
    }
}
