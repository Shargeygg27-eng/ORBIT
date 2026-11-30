import SwiftUI
import SceneKit
import UIKit

// The dashboard uses clear glass rather than opaque material or specular highlights.
// Expanded locations alone receive a very light backdrop for text legibility.
extension View {
    func orbitGravityGlass(_ radius: CGFloat, expanded: Bool = false) -> some View {
        modifier(OrbitDashboardGlass(radius: radius, expanded: expanded))
    }
}

private struct OrbitDashboardGlass: ViewModifier {
    @Environment(\.orbitAppearance) private var appearance
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let radius: CGFloat
    let expanded: Bool
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let opacity = expanded ? 0.36 + appearance.panelFill : 0.062 + appearance.panelFill
        content.background(Color.black.opacity(reduceTransparency ? max(0.7, opacity) : opacity), in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.24), lineWidth: appearance.borderWidth).allowsHitTesting(false) }
            .contentShape(shape)
    }
}

// One point mesh, three morph targets; no per-particle SwiftUI views, nodes, or video.
// SceneKit renders the existing NASA-textured globe and the transient point cloud.
// CADisplayLink updates a handful of weights; GPU handles point mesh rendering.
final class OrbitRebirth: NSObject {
    private var link: CADisplayLink?
    private var started: CFTimeInterval?
    private var particle: SCNNode?
    private weak var globe: SCNNode?
    private weak var cloud: SCNNode?
    private weak var rim: SCNNode?
    private weak var markers: SCNNode?
    private weak var camera: SCNCamera?
    private var savedScale: Double = 1.18
    private var savedRim: CGFloat = 1
    private var duration = 2.5
    private var finish: (() -> Void)?
    private var mesh: SCNNode?
    var running: Bool { link != nil }

    func start(root: SCNNode, globe: SCNNode, cloud: SCNNode, rim: SCNNode,
               markers: SCNNode, camera: SCNCamera?, rimOpacity: CGFloat, duration: Double = 2.5, fps: Int = 60,
               completion: @escaping () -> Void) {
        stop()
        self.globe = globe; self.cloud = cloud; self.rim = rim; self.markers = markers
        self.camera = camera; savedScale = camera?.orthographicScale ?? 1.18
        savedRim = rimOpacity; finish = completion
        self.duration = OrbitAppearance.bound(duration, 1...4, fallback: 2.5)
        let node: SCNNode
        if let mesh { node = mesh } else { node = Self.makeCloud(); mesh = node }
        node.transform = globe.presentation.transform
        node.opacity = 0
        node.morpher?.setWeight(0, forTargetAt: 0)
        node.morpher?.setWeight(0, forTargetAt: 1)
        node.morpher?.setWeight(0, forTargetAt: 2)
        root.addChildNode(node)
        particle = node
        markers.isHidden = true
        started = nil
        let display = CADisplayLink(target: self, selector: #selector(frame(_:)))
        display.preferredFramesPerSecond = fps
        link = display
        display.add(to: .main, forMode: .common)
    }

    private static func ease(_ x: Double) -> Double {
        let t = min(1, max(0, x))
        return t * t * (3 - 2 * t)
    }

    @objc private func frame(_ display: CADisplayLink) {
        if started == nil { started = display.timestamp }
        let t = (display.timestamp - (started ?? display.timestamp)) * 2.5 / duration
        if t >= 2.5 { stop(); return }
        guard let particle, let m = particle.morpher else { stop(); return }
        var burst = 0.0, swirl = 0.0, returnArc = 0.0
        var fade = 0.0, zoom = 0.0
        if t < 0.3 {
            fade = Self.ease(t / 0.3)
        } else if t < 0.8 {
            burst = Self.ease((t - 0.3) / 0.5)
            fade = 1; zoom = burst
        } else if t < 1.5 {
            let p = Self.ease((t - 0.8) / 0.7)
            burst = 1 - p; swirl = p; fade = 1; zoom = 1
        } else if t < 2.3 {
            let p = Self.ease((t - 1.5) / 0.8)
            if p < 0.5 {
                swirl = 1 - p * 2; returnArc = p * 2
            } else {
                returnArc = 2 - p * 2
            }
            fade = 1; zoom = 1 - p
        } else {
            fade = 1 - Self.ease((t - 2.3) / 0.2)
        }
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        m.setWeight(CGFloat(burst), forTargetAt: 0)
        m.setWeight(CGFloat(swirl), forTargetAt: 1)
        m.setWeight(CGFloat(returnArc), forTargetAt: 2)
        particle.opacity = CGFloat(fade)
        globe?.opacity = CGFloat(1 - fade)
        cloud?.opacity = CGFloat(1 - fade)
        rim?.opacity = savedRim * CGFloat(1 - fade)
        camera?.orthographicScale = savedScale * (1 + zoom * 0.23)
        SCNTransaction.commit()
    }

    func stop() {
        guard link != nil else { return }
        link?.invalidate(); link = nil; started = nil
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        particle?.removeFromParentNode(); particle = nil
        globe?.opacity = 1; cloud?.opacity = 1; rim?.opacity = savedRim
        markers?.isHidden = false; camera?.orthographicScale = savedScale
        SCNTransaction.commit()
        let callback = finish; finish = nil; callback?()
    }

    private static func texture(_ name: String) -> [UInt8]? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
              let image = UIImage(contentsOfFile: url.path)?.cgImage else { return nil }
        let width = 512, height = 256
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let valid = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return valid ? pixels : nil
    }

    private static func makeCloud() -> SCNNode {
        let count = 12000
        let day = texture("OrbitEarthDay"), night = texture("OrbitEarthNight")
        var base = [SCNVector3](), burst = [SCNVector3](), spiral = [SCNVector3](), arc = [SCNVector3]()
        var colors = [Float]()
        base.reserveCapacity(count); burst.reserveCapacity(count); spiral.reserveCapacity(count)
        arc.reserveCapacity(count); colors.reserveCapacity(count * 4)
        let golden = Double.pi * (3 - sqrt(5.0))
        for i in 0..<count {
            let y = 1 - 2 * (Double(i) + 0.5) / Double(count)
            let radial = sqrt(max(0, 1 - y * y))
            let longitude = Double(i) * golden
            let x = radial * sin(longitude), z = radial * cos(longitude)
            let phase = Double((i * 73) % 997) / 997.0
            let scatter = 1.06 + phase * 0.36
            func p(_ x: Double, _ y: Double, _ z: Double) -> SCNVector3 { SCNVector3(Float(x), Float(y), Float(z)) }
            base.append(p(x, y, z))
            burst.append(p(x * scatter, y * scatter, z * scatter))
            let angle = longitude + 1.65 + y * 0.70
            let radius = radial * (1.04 + phase * 0.24)
            spiral.append(p(radius * sin(angle), y * 1.18, radius * cos(angle)))
            let back = longitude + 0.6 + y * 0.22
            arc.append(p(radial * 1.05 * sin(back), y * 1.04, radial * 1.05 * cos(back)))
            let u = (atan2(x, z) / (2 * Double.pi) + 0.5)
            let v = 0.5 - asin(y) / Double.pi
            let offset = (min(255, max(0, Int(v * 256))) * 512 + min(511, max(0, Int(u * 512)))) * 4
            for channel in 0..<3 {
                let d = day.map { Float($0[offset + channel]) / 255 } ?? [0.20, 0.34, 0.49][channel]
                let n = night.map { Float($0[offset + channel]) / 255 } ?? 0
                let color = min(1, 0.17 + d * 0.70 + n * 0.65)
                colors.append(color)
            }
            colors.append(1)
        }
        let colorData = colors.withUnsafeBufferPointer { Data(buffer: $0) }
        let colorSource = SCNGeometrySource(data: colorData, semantic: .color, vectorCount: count,
            usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        let indices = (0..<count).map { Int32($0) }
        let indexData = indices.withUnsafeBufferPointer { Data(buffer: $0) }
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = UIColor.white
        func geometry(_ positions: [SCNVector3]) -> SCNGeometry {
            let element = SCNGeometryElement(data: indexData, primitiveType: .point, primitiveCount: count, bytesPerIndex: 4)
            element.pointSize = 0.010
            element.minimumPointScreenSpaceRadius = 0.45
            element.maximumPointScreenSpaceRadius = 1.35
            let geo = SCNGeometry(sources: [SCNGeometrySource(vertices: positions), colorSource], elements: [element])
            geo.materials = [material]
            return geo
        }
        let node = SCNNode(geometry: geometry(base))
        let morpher = SCNMorpher()
        morpher.calculationMode = .normalized
        morpher.targets = [geometry(burst), geometry(spiral), geometry(arc)]
        node.morpher = morpher
        return node
    }
}
