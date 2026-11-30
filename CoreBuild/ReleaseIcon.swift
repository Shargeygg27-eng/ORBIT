import AppKit
import CoreGraphics
import Foundation
import CoreText
import ImageIO
import UniformTypeIdentifiers

// Recreate the approved #13 concept using the same offline NASA texture as ORBIT.
// iOS supplies the rounded mask; the asset itself is square and opaque.
guard CommandLine.arguments.count == 3 else { fatalError("usage: ReleaseIcon output.png earth.jpg") }
let output = URL(fileURLWithPath: CommandLine.arguments[1])
guard let texture = NSImage(contentsOfFile: CommandLine.arguments[2]),
      let source = texture.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fatalError("Earth artwork unavailable")
}
let w = 1536, h = 768, size = 1024
let space = CGColorSpaceCreateDeviceRGB()
let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
guard let textureContext = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
    bytesPerRow: w * 4, space: space, bitmapInfo: flags) else { fatalError("Texture allocation") }
textureContext.draw(source, in: CGRect(x: 0, y: 0, width: w, height: h))
guard let base = textureContext.data else { fatalError("Texture pixels unavailable") }
let tex = base.assumingMemoryBound(to: UInt8.self)
var pixels = [UInt8](repeating: 255, count: size * size * 4)
func clamp(_ x: Double) -> UInt8 { UInt8(max(0, min(255, x))) }
let radius = 545.0, cx = 512.0, cy = 1040.0
let lat0 = 0.55, lon0 = 0.30
for y in 0..<size {
    for x in 0..<size {
        let i = (y * size + x) * 4
        let dx = (Double(x) - cx) / radius
        let dy = (cy - Double(y)) / radius
        let rr = sqrt(dx * dx + dy * dy)
        let edge = abs(rr - 1) * radius
        let glow = exp(-edge / 21)
        let vignette = max(0, 1 - abs(Double(x) - 512) / 700)
        var r = 5.0 + 29 * glow * vignette
        var g = 5.0 + 5 * glow
        var b = 8.0 + 11 * glow
        if rr <= 1 {
            let z = sqrt(max(0, 1 - rr * rr))
            let latitude = asin(max(-1, min(1, dy * cos(lat0) + z * sin(lat0))))
            let longitude = lon0 + atan2(dx, z * cos(lat0) - dy * sin(lat0))
            let u = (longitude + Double.pi) / (2 * Double.pi)
            let v = 0.5 - latitude / Double.pi
            let tx = min(w - 1, max(0, Int((u - floor(u)) * Double(w))))
            let ty = min(h - 1, max(0, Int(v * Double(h))))
            let t = (ty * w + tx) * 4
            let light = max(0.12, min(1, 0.43 + 0.48 * dy - 0.18 * dx + 0.28 * z))
            let rim = exp(-edge / 5)
            r = Double(tex[t]) * light + 180 * rim
            g = Double(tex[t+1]) * light + 30 * rim
            b = Double(tex[t+2]) * light + 50 * rim
        } else {
            let rim = exp(-edge / 3.5)
            r += 205 * rim; g += 25 * rim; b += 48 * rim
        }
        pixels[i] = clamp(r); pixels[i+1] = clamp(g); pixels[i+2] = clamp(b)
    }
}
// Draw directly into a supported 32-bit CoreGraphics bitmap; no AppKit bitmap
// allocation or graphics context is required on a headless CI runner.
guard let provider = CGDataProvider(data: Data(pixels) as CFData),
      let globe = CGImage(width:size,height:size,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:size*4,
        space:space,bitmapInfo:CGBitmapInfo(rawValue:flags),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent),
      let context = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:size*4,
        space:space,bitmapInfo:CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue)
else { fatalError("CoreGraphics icon buffer unavailable") }
context.draw(globe,in:CGRect(x:0,y:0,width:size,height:size))
context.textMatrix = .identity
let font = CTFontCreateWithName("HelveticaNeue-Light" as CFString, 105, nil)
let attributes: [NSAttributedString.Key: Any] = [
    NSAttributedString.Key(kCTFontAttributeName as String): font,
    NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray:1,alpha:1),
    NSAttributedString.Key(kCTKernAttributeName as String): CGFloat(28)
]
let line = CTLineCreateWithAttributedString(NSAttributedString(string:"ORBIT",attributes:attributes))
let width = CTLineGetTypographicBounds(line,nil,nil,nil)
context.textPosition = CGPoint(x:(1024-width)/2,y:790)
CTLineDraw(line,context)
guard let image = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString,1,nil)
else { fatalError("PNG destination unavailable") }
CGImageDestinationAddImage(destination,image,nil)
guard CGImageDestinationFinalize(destination) else { fatalError("PNG encoding failed") }
