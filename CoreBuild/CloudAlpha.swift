import Foundation
import CoreImage
import CoreGraphics

let args = CommandLine.arguments
guard args.count == 3, let input = CIImage(contentsOf: URL(fileURLWithPath: args[1])) else { fatalError("Missing cloud image") }
let matrix = CIFilter(name: "CIColorMatrix")!
matrix.setValue(input, forKey: kCIInputImageKey)
matrix.setValue(CIVector(x: 0,y: 0,z: 0,w: 0), forKey: "inputRVector")
matrix.setValue(CIVector(x: 0,y: 0,z: 0,w: 0), forKey: "inputGVector")
matrix.setValue(CIVector(x: 0,y: 0,z: 0,w: 0), forKey: "inputBVector")
matrix.setValue(CIVector(x: 0.3333,y: 0.3333,z: 0.3334,w: 0), forKey: "inputAVector")
matrix.setValue(CIVector(x: 1,y: 1,z: 1,w: 0), forKey: "inputBiasVector")
guard let image = matrix.outputImage else { fatalError("Cloud conversion failed") }
try CIContext().writePNGRepresentation(of: image, to: URL(fileURLWithPath: args[2]), format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
