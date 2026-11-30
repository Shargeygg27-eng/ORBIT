import AppKit
import CoreGraphics
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size)
image.lockFocus()
NSColor(red: 0.025, green: 0.018, blue: 0.042, alpha: 1).setFill()
NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()
let center = NSPoint(x:512,y:512)
for i in stride(from: 100, through: 1, by: -1) {
    let r = CGFloat(350 + i)
    NSColor(red:0.36,green:0.22,blue:0.58,alpha:0.008).setFill()
    NSBezierPath(ovalIn:NSRect(x:center.x-r,y:center.y-r,width:2*r,height:2*r)).fill()
}
let ring = NSBezierPath(ovalIn:NSRect(x:192,y:192,width:640,height:640))
ring.lineWidth = 12
NSColor(red:0.86,green:0.79,blue:1,alpha:1).setStroke(); ring.stroke()
NSColor.systemRed.setFill()
NSBezierPath(ovalIn:NSRect(x:722,y:695,width:52,height:52)).fill()
image.unlockFocus()
guard let tiff=image.tiffRepresentation,let rep=NSBitmapImageRep(data:tiff),let png=rep.representation(using:.png,properties:[:]) else { fatalError("Icon encoding failed") }
try png.write(to:url)
