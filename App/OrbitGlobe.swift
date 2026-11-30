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
        .init(id: "EE", name: "Эстония", latitude: 58.6, longitude: 25.0),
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

// VoiceOver can activate the same action as tapping the globe.
private final class OrbitPowerSceneView: SCNView {
    var activatePower: (() -> Bool)?
    override func accessibilityActivate() -> Bool { activatePower?() ?? super.accessibilityActivate() }
}

struct OrbitGlobe: UIViewRepresentable {
    let connected: Bool
    var motion = true
    var celestial = false
    var theme: OrbitTheme = .gravity
    var economy = false
    var glow = 0.65
    var size = 1.0
    var spinRate = 1.0
    var frameRate = 60
    var rebirthDuration = 2.5
    var markers: [OrbitMapMarker] = []
    var selected: UUID? = nil
    var interactive = true
    var rebirthToken = 0
    var powerEnabled = true
    var powerLabel = "VPN"
    var powerValue = ""
    var powerHint = "Коснитесь Земли для переключения VPN. Удерживайте метку для выбора сервера."
    var onPower: (() -> Void)? = nil
    var onInteract: () -> Void = {}
    var onSelect: (UUID) -> Void = { _ in }
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let globe = SCNNode(), cloud = SCNNode(), points = SCNNode(), rim = SCNNode()
        let surface = SCNMaterial(), cloudMaterial = SCNMaterial(), rimMaterial = SCNMaterial()
        var markerSnapshot: [OrbitMapMarker] = []
        var markerNodes: [UUID: SCNNode] = [:]
        lazy var normalMarker: SCNSphere = makeMarker(radius: 0.016)
        lazy var selectedMarker: SCNSphere = makeMarker(radius: 0.024)
        private func makeMarker(radius: CGFloat) -> SCNSphere {
            let sphere = SCNSphere(radius: radius)
            let material = SCNMaterial(); material.lightingModel = .constant
            material.diffuse.contents = UIColor.systemRed; material.emission.contents = UIColor.systemRed
            sphere.materials = [material]; return sphere
        }
        var selection: UUID?
        var rotation = false
        var autoMotion = false
        var interactive = true
        var panActive = false
        var pinchActive = false
        var suspended = false
        var resumeWork: DispatchWorkItem?
        var powerEnabled = true
        var onPower: (() -> Void)?
        var onInteract: () -> Void = {}
        var onSelect: (UUID) -> Void = { _ in }
        weak var view: SCNView?
        let rebirth = OrbitRebirth()
        var lastRebirthToken = 0
        var rimBaseOpacity: CGFloat = 0.65
        var size = 1.0
        var spinRate = 1.0
        var frameRate = 60
        var rebirthDuration = 2.5
        var appliedTheme: OrbitTheme?
        func startRebirth() {
            guard let view, let root = view.scene?.rootNode else { return }
            resumeWork?.cancel(); resumeWork = nil
            let a = globe.presentation.eulerAngles, b = cloud.presentation.eulerAngles
            setSpin(false)
            globe.removeAction(forKey: "inertia"); cloud.removeAction(forKey: "inertia")
            globe.eulerAngles = a; cloud.eulerAngles = b
            suspended = true
            rebirth.start(root: root, globe: globe, cloud: cloud, rim: rim, markers: points, camera: view.pointOfView?.camera, rimOpacity: rimBaseOpacity, duration: rebirthDuration, fps: frameRate) { [weak self] in
                guard let self else { return }
                self.suspended = false
                self.view?.isUserInteractionEnabled = self.interactive
                self.view?.accessibilityTraits = self.powerEnabled ? [.button] : [.button, .notEnabled]
                self.setSpin(self.autoMotion)
            }
            view.isUserInteractionEnabled = !rebirth.running && interactive
            if rebirth.running { view.accessibilityTraits = [.button, .notEnabled] }
            view.isPlaying = true
        }
        @discardableResult
        func requestPower() -> Bool {
            guard interactive, powerEnabled, !rebirth.running, !panActive, !pinchActive, let onPower else { return false }
            onPower()
            return true
        }
        @objc func tap(_ gesture: UITapGestureRecognizer) {
            guard gesture.state == .ended, interactive, !rebirth.running, let view else { return }
            let point = gesture.location(in: view)
            if onPower != nil {
                // Orthographic projection gives a circular silhouette at every zoom.
                // Do not raycast through transparent clouds, the torus or individual triangles.
                let center = view.projectPoint(SCNVector3(0, 0, 0))
                let edgeX = view.projectPoint(SCNVector3(1.026, 0, 0))
                let edgeY = view.projectPoint(SCNVector3(0, 1.026, 0))
                let rx = max(1, CGFloat(abs(edgeX.x - center.x)))
                let ry = max(1, CGFloat(abs(edgeY.y - center.y)))
                let dx = (point.x - CGFloat(center.x)) / rx
                let dy = (point.y - CGFloat(center.y)) / ry
                if dx * dx + dy * dy <= 1.0 { requestPower() }
            } else {
                selectMarker(at: point, in: view)
            }
        }
        @objc func hold(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began, interactive, !rebirth.running, !panActive, !pinchActive, let view else { return }
            selectMarker(at: gesture.location(in: view), in: view)
        }
        private func selectMarker(at point: CGPoint, in view: SCNView) {
            let hits = view.hitTest(point, options: nil)
            guard let hit = hits.first(where: { $0.node === globe || $0.node.parent === points }),
                  hit.node.parent === points, let name = hit.node.name, let id = UUID(uuidString: name) else { return }
            onSelect(id)
        }
        func setSpin(_ enabled: Bool) {
            if rotation != enabled {
                let a = globe.presentation.eulerAngles, b = cloud.presentation.eulerAngles
                globe.removeAction(forKey: "spin"); cloud.removeAction(forKey: "spin")
                if rotation { globe.eulerAngles = a; cloud.eulerAngles = b }
                if enabled {
                    globe.runAction(.repeatForever(.rotateBy(x: 0,y: .pi*2,z: 0,duration: 110 / spinRate)), forKey: "spin")
                    cloud.runAction(.repeatForever(.rotateBy(x: 0,y: .pi*2,z: 0,duration: 96 / spinRate)), forKey: "spin")
                }
                rotation = enabled
            }
            view?.isPlaying = enabled || suspended || rebirth.running
            view?.setNeedsDisplay()
        }
        func interrupt() {
            resumeWork?.cancel(); resumeWork = nil
            let a = globe.presentation.eulerAngles, b = cloud.presentation.eulerAngles
            setSpin(false)
            globe.removeAction(forKey: "inertia"); cloud.removeAction(forKey: "inertia")
            globe.eulerAngles = a; cloud.eulerAngles = b
            suspended = true
            view?.isPlaying = true
            onInteract()
        }
        func resumeLater() {
            guard !panActive, !pinchActive else { return }
            resumeWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self, !self.panActive, !self.pinchActive else { return }
                self.suspended = false
                self.setSpin(self.autoMotion)
            }
            resumeWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: work)
        }
        @objc func pan(_ gesture: UIPanGestureRecognizer) {
            guard interactive, let view else { return }
            switch gesture.state {
            case .began:
                panActive = true; interrupt(); gesture.setTranslation(.zero, in: view)
            case .changed:
                let delta = gesture.translation(in: view)
                gesture.setTranslation(.zero, in: view)
                let factor = Float.pi / Float(max(160, min(view.bounds.width, view.bounds.height)))
                globe.eulerAngles.x += Float(delta.y) * factor
                globe.eulerAngles.y += Float(delta.x) * factor
                cloud.eulerAngles = globe.eulerAngles
                view.setNeedsDisplay()
            case .ended, .cancelled, .failed:
                panActive = false
                if gesture.state == .ended && autoMotion && !pinchActive {
                    let velocity = gesture.velocity(in: view)
                    let factor = CGFloat.pi / max(160, min(view.bounds.width, view.bounds.height))
                    let dx = max(-0.9, min(0.9, velocity.y * factor * 0.12))
                    let dy = max(-0.9, min(0.9, velocity.x * factor * 0.12))
                    let action = SCNAction.rotateBy(x: dx, y: dy, z: 0, duration: 0.55)
                    action.timingMode = .easeOut
                    globe.runAction(action, forKey: "inertia")
                    let cloudAction = SCNAction.rotateBy(x: dx, y: dy, z: 0, duration: 0.55)
                    cloudAction.timingMode = .easeOut
                    cloud.runAction(cloudAction, forKey: "inertia")
                }
                resumeLater()
            default: break
            }
        }
        @objc func pinch(_ gesture: UIPinchGestureRecognizer) {
            guard interactive, let camera = view?.pointOfView?.camera else { return }
            switch gesture.state {
            case .began:
                pinchActive = true; interrupt(); gesture.scale = 1
            case .changed:
                camera.orthographicScale = min(1.95, max(1.05, camera.orthographicScale / Double(max(0.01, gesture.scale))))
                gesture.scale = 1
                view?.setNeedsDisplay()
            case .ended, .cancelled, .failed:
                pinchActive = false; resumeLater()
            default: break
            }
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            (gestureRecognizer is UIPanGestureRecognizer && otherGestureRecognizer is UIPinchGestureRecognizer) ||
            (gestureRecognizer is UIPinchGestureRecognizer && otherGestureRecognizer is UIPanGestureRecognizer)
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
        let c = context.coordinator, view = OrbitPowerSceneView(), scene = SCNScene()
        view.activatePower = { [weak c] in c?.requestPower() ?? false }
        // A recreated dashboard must not replay an old connection animation.
        c.lastRebirthToken = rebirthToken
        c.view = view; view.scene = scene; view.backgroundColor = .clear
        view.isOpaque = false; view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        view.rendersContinuously = false
        let camera = SCNNode(); camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        c.size = size
        camera.camera?.orthographicScale = 1.18 / size
        camera.position = SCNVector3(0,0,5)
        scene.rootNode.addChildNode(camera); view.pointOfView = camera
        let ambient = SCNNode(); ambient.light = SCNLight(); ambient.light?.type = .ambient
        ambient.light?.color = UIColor(red: 0.62, green: 0.68, blue: 0.78, alpha: 1)
        ambient.light?.intensity = 230; scene.rootNode.addChildNode(ambient)
        let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional
        sun.light?.color = UIColor(red: 0.94, green: 0.96, blue: 1, alpha: 1)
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
        let pan = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 1; pan.delegate = c
        let pinch = UIPinchGestureRecognizer(target: c, action: #selector(Coordinator.pinch(_:)))
        pinch.delegate = c
        let hold = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.hold(_:)))
        hold.minimumPressDuration = 0.45; hold.allowableMovement = 8; hold.delegate = c
        tap.require(toFail: pan); tap.require(toFail: pinch); tap.require(toFail: hold)
        view.addGestureRecognizer(pan); view.addGestureRecognizer(pinch); view.addGestureRecognizer(hold); view.addGestureRecognizer(tap)
        return view
    }
    func updateUIView(_ view: SCNView, context: Context) {
        let c = context.coordinator; c.onSelect = onSelect; c.onInteract = onInteract; c.interactive = interactive
        c.onPower = onPower; c.powerEnabled = powerEnabled
        view.isUserInteractionEnabled = interactive && !c.rebirth.running
        view.isAccessibilityElement = onPower != nil && interactive
        view.accessibilityLabel = powerLabel
        view.accessibilityValue = powerValue
        view.accessibilityHint = powerHint
        view.accessibilityTraits = powerEnabled && !c.rebirth.running ? [.button] : [.button, .notEnabled]
        let nextRate = OrbitAppearance.bound(spinRate, 0.25...3, fallback: 1)
        if c.spinRate != nextRate { c.setSpin(false); c.spinRate = nextRate }
        if !c.rebirth.running && c.size != size {
            c.size = size
            view.pointOfView?.camera?.orthographicScale = 1.18 / size
        }
        let constrained = economy || ProcessInfo.processInfo.isLowPowerModeEnabled || [.serious, .critical].contains(ProcessInfo.processInfo.thermalState)
        c.frameRate = constrained ? 30 : min([30,60,120].contains(frameRate) ? frameRate : 60, UIScreen.main.maximumFramesPerSecond)
        let antialias: SCNAntialiasingMode = constrained ? .none : .multisampling2X
        if view.antialiasingMode != antialias { view.antialiasingMode = antialias }
        if c.appliedTheme != theme {
            let mono: [SCNShaderModifierEntryPoint: String]? = theme == .obsidian ? [.fragment: "#pragma body\nfloat gray = dot(_output.color.rgb, float3(0.2126, 0.7152, 0.0722));\n_output.color.rgb = float3(gray, gray, gray);"] : nil
            c.surface.shaderModifiers = mono
            c.cloudMaterial.shaderModifiers = mono
            c.appliedTheme = theme
        }
        c.rebirthDuration = OrbitAppearance.bound(rebirthDuration, 1...4, fallback: 2.5)
        let strength = max(0,min(1,glow))
        c.surface.diffuse.intensity = celestial ? (connected ? 0.85 : 0.56) : (connected ? 0.65 : 0.43)
        c.surface.emission.intensity = celestial ? (connected ? 0.85 : 0.60) : 0.35
        c.cloudMaterial.transparency = celestial ? 0.56 : 0.28
        c.rimMaterial.diffuse.contents = UIColor(theme.edge).withAlphaComponent(CGFloat(strength * (connected ? 0.58 : 0.38)))
        c.rimBaseOpacity = CGFloat(strength)
        if !c.rebirth.running { c.rim.opacity = c.rimBaseOpacity }
        if c.markerSnapshot != markers || c.selection != selected {
            let retained = Set(markers.map(\.id))
            for id in Array(c.markerNodes.keys) where !retained.contains(id) { c.markerNodes.removeValue(forKey: id)?.removeFromParentNode() }
            for marker in markers {
                let dot: SCNNode
                if let existing = c.markerNodes[marker.id] { dot = existing }
                else { dot = SCNNode(); dot.name = marker.id.uuidString; c.markerNodes[marker.id] = dot; c.points.addChildNode(dot) }
                let geometry = marker.id == selected ? c.selectedMarker : c.normalMarker
                if dot.geometry !== geometry { dot.geometry = geometry }
                dot.position = point(marker.location.longitude, marker.location.latitude, 1.033)
            }
            if c.selection != selected, let target = markers.first(where: { $0.id == selected }) {
                c.resumeWork?.cancel(); c.resumeWork = nil; c.suspended = false
                c.setSpin(false)
                c.globe.removeAction(forKey: "inertia"); c.cloud.removeAction(forKey: "inertia")
                SCNTransaction.begin(); SCNTransaction.animationDuration = motion ? 0.85 : 0
                c.globe.eulerAngles.y = -Float(target.location.longitude * .pi/180)
                c.globe.eulerAngles.x = Float(target.location.latitude * .pi/180)
                c.cloud.eulerAngles = c.globe.eulerAngles
                SCNTransaction.commit()
            }
            c.markerSnapshot = markers; c.selection = selected
        }
        c.autoMotion = motion && !ProcessInfo.processInfo.isLowPowerModeEnabled && selected == nil
        if (!motion || constrained) && c.rebirth.running { c.rebirth.stop() }
        if !motion && c.suspended && !c.panActive && !c.pinchActive {
            c.resumeWork?.cancel(); c.resumeWork = nil; c.suspended = false
            c.globe.removeAction(forKey: "inertia"); c.cloud.removeAction(forKey: "inertia")
        }
        if c.lastRebirthToken != rebirthToken {
            c.lastRebirthToken = rebirthToken
            if rebirthToken != 0 && motion && interactive && !constrained { c.startRebirth() }
        }
        c.setSpin(c.autoMotion && !c.suspended && !c.rebirth.running)
        view.preferredFramesPerSecond = c.frameRate
        view.setNeedsDisplay()
    }
    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        coordinator.resumeWork?.cancel(); coordinator.resumeWork = nil
        coordinator.rebirth.stop()
        view.isPlaying = false; view.scene = nil
    }
}
