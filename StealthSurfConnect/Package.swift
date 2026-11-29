// swift-tools-version: 5.9
import PackageDescription
let package = Package(name:"StealthSurfConnect", platforms:[.iOS(.v16)], products:[.library(name:"StealthSurfConnect",targets:["StealthSurfConnect"])], targets:[.target(name:"StealthSurfConnect"), .testTarget(name:"EditorTests", dependencies:["StealthSurfConnect"])])
