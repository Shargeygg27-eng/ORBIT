#if os(iOS) && canImport(SwiftUI)
import SwiftUI

// Shared preference keys with the host app; this package remains independent.
struct OrbitConnectPalette {
 static func fill(_ value: Double) -> Double { value.isFinite ? min(0.12, max(0, value)) : 0.018 }
 static func width(_ value: Double) -> CGFloat { CGFloat(value.isFinite ? min(1.5, max(0.25, value)) : 0.5) }
 static func accent(_ value: String) -> Color {
  switch value { case "white": return .white; case "blue": return Color(red:0.42,green:0.70,blue:1); case "violet": return Color(red:0.72,green:0.59,blue:0.95); default: return Color(red:0.93,green:0.23,blue:0.28) }
 }
}
struct OrbitBackdrop: View {
 @AppStorage("orbit.studio.theme") private var theme = "darkViolet"
 @AppStorage("orbit.studio.glow") private var glow = 0.65
 @AppStorage("orbit.studio.stars") private var stars = true
 @AppStorage("orbit.studio.oled") private var oled = false
 var body: some View {
  ZStack {
   Color.black
   if !oled {
    RadialGradient(colors: [Color.white.opacity(0.032), .clear], center: .topTrailing, startRadius: 0, endRadius: 340)
   }
   if false && stars {
    Canvas { context,size in
     var seed: UInt64 = 82729
     func next() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 40)/Double(1 << 24) }
     for _ in 0..<180 { let x = next()*size.width, y = next()*size.height; context.fill(Path(ellipseIn: CGRect(x:x,y:y,width:0.8,height:0.8)), with:.color(.white.opacity(next()*0.32))) }
    }
   }
  }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
 }
}
struct OrbitGlass: ViewModifier {
 @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
 @AppStorage("orbit.studio.panelOpacity") private var panelOpacity = 0.018
 @AppStorage("orbit.studio.outlineWidth") private var outlineWidth = 0.5
 func body(content: Content) -> some View {
  let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
  return content.background(Color.white.opacity(reduceTransparency ? max(0.10, OrbitConnectPalette.fill(panelOpacity)) : OrbitConnectPalette.fill(panelOpacity)), in: shape)
   .overlay(shape.strokeBorder(Color.white.opacity(0.20),lineWidth:OrbitConnectPalette.width(outlineWidth)).allowsHitTesting(false))
   .contentShape(shape)
 }
}
struct OrbitConnectTap: ButtonStyle {
 func makeBody(configuration: Configuration) -> some View { configuration.label.contentShape(Rectangle()).opacity(configuration.isPressed ? 0.65 : 1) }
}
struct OrbitConnectSwitch: ToggleStyle {
 @AppStorage("orbit.studio.accent") private var accentName = "red"
 func makeBody(configuration: Configuration) -> some View {
  Button { configuration.isOn.toggle() } label: {
   HStack(spacing: 12) {
    configuration.label; Spacer(minLength: 8)
    Capsule().fill(configuration.isOn ? OrbitConnectPalette.accent(accentName).opacity(0.85) : Color.white.opacity(0.025))
     .overlay(Capsule().strokeBorder(Color.white.opacity(configuration.isOn ? 0.60 : 0.30),lineWidth:0.8))
     .overlay(alignment:configuration.isOn ? .trailing : .leading) { Circle().fill(configuration.isOn ? Color.white : .gray).frame(width:17,height:17).padding(4) }
     .frame(width:43,height:25)
   }.frame(minHeight:44).contentShape(Rectangle())
  }.buttonStyle(OrbitConnectTap()).accessibilityValue(configuration.isOn ? "Включено" : "Выключено")
 }
}
struct OrbitConnectPage: ViewModifier {
 @AppStorage("orbit.studio.accent") private var accentName = "red"
 let title: String
 @Environment(\.dismiss) private var dismiss
 func body(content: Content) -> some View {
  content.scrollIndicators(.hidden).tint(.white).foregroundStyle(.white)
   .toggleStyle(OrbitConnectSwitch()).toolbar(.hidden,for:.navigationBar)
   .safeAreaInset(edge:.top,spacing:0) {
    ZStack {
     Text(title).font(.system(size:21,weight:.semibold)).multilineTextAlignment(.center).padding(.horizontal,52)
     HStack {
      Button { dismiss() } label: { Image(systemName:"chevron.left").font(.system(size:21,weight:.medium)).foregroundStyle(OrbitConnectPalette.accent(accentName)).frame(width:44,height:44) }.buttonStyle(OrbitConnectTap()).accessibilityLabel("Назад")
      Spacer(minLength:0)
     }
    }.padding(.horizontal,10).frame(minHeight:54).background(Color.black.opacity(0.84))
   }
 }
}
extension View {
 func orbitGlass() -> some View { modifier(OrbitGlass()) }
 func orbitConnectPage(_ title:String) -> some View { modifier(OrbitConnectPage(title:title)) }
}
#endif
