#if os(iOS) && canImport(SwiftUI)
import SwiftUI
struct OrbitBackdrop: View {
 @AppStorage("orbit.studio.theme") private var theme = "darkViolet"
 @AppStorage("orbit.studio.glow") private var glow = 0.65
 @AppStorage("orbit.studio.stars") private var stars = true
 @AppStorage("orbit.studio.oled") private var oled = false
 var body: some View {
  ZStack {
   Color.black
   if !oled {
    RadialGradient(colors: [Color(red: 0.33, green: 0.20, blue: 0.48).opacity(min(1,max(0,glow.isFinite ? glow : 0.65)) * (theme == "celestial" ? 0.65 : 0.38)), .clear], center: .topTrailing, startRadius: 0, endRadius: 340)
   }
   if stars {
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
 func body(content: Content) -> some View {
  let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
  return content.background(shape.fill(Color.white.opacity(0.022)))
   .overlay(shape.strokeBorder(LinearGradient(colors: [Color(red: 0.78, green: 0.67, blue: 0.95).opacity(0.42),.white.opacity(0.07),Color.purple.opacity(0.23)], startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.8).allowsHitTesting(false))
   .contentShape(shape)
 }
}
struct OrbitConnectTap: ButtonStyle {
 func makeBody(configuration: Configuration) -> some View { configuration.label.contentShape(Rectangle()).opacity(configuration.isPressed ? 0.65 : 1) }
}
struct OrbitConnectSwitch: ToggleStyle {
 func makeBody(configuration: Configuration) -> some View {
  Button { configuration.isOn.toggle() } label: {
   HStack(spacing: 12) {
    configuration.label; Spacer(minLength: 8)
    Capsule().fill(configuration.isOn ? Color.purple.opacity(0.34) : Color.white.opacity(0.025))
     .overlay(Capsule().strokeBorder(Color(red:0.76,green:0.66,blue:0.93).opacity(configuration.isOn ? 0.85 : 0.30),lineWidth:0.8))
     .overlay(alignment:configuration.isOn ? .trailing : .leading) { Circle().fill(configuration.isOn ? Color.white : .gray).frame(width:17,height:17).padding(4) }
     .frame(width:43,height:25)
   }.frame(minHeight:44).contentShape(Rectangle())
  }.buttonStyle(OrbitConnectTap()).accessibilityValue(configuration.isOn ? "Включено" : "Выключено")
 }
}
struct OrbitConnectPage: ViewModifier {
 let title: String
 @Environment(\.dismiss) private var dismiss
 func body(content: Content) -> some View {
  content.scrollIndicators(.hidden).tint(Color(red:0.81,green:0.74,blue:0.94)).foregroundStyle(.white)
   .toggleStyle(OrbitConnectSwitch()).toolbar(.hidden,for:.navigationBar)
   .safeAreaInset(edge:.top,spacing:0) {
    HStack(spacing:13) {
     Button { dismiss() } label: { Image(systemName:"chevron.left").font(.system(size:17,weight:.medium)).frame(width:44,height:44).orbitGlass() }.buttonStyle(OrbitConnectTap()).accessibilityLabel("Назад")
     VStack(alignment:.leading,spacing:3) { Text("O R B I T  /  CONNECT").font(.system(size:9,weight:.medium)).foregroundStyle(.secondary); Text(title).font(.system(size:19,weight:.light)).fixedSize(horizontal:false,vertical:true) }
     Spacer(minLength:0)
    }.padding(.horizontal,18).padding(.vertical,9).background(Color.black.opacity(0.12))
   }
 }
}
extension View {
 func orbitGlass() -> some View { modifier(OrbitGlass()) }
 func orbitConnectPage(_ title:String) -> some View { modifier(OrbitConnectPage(title:title)) }
}
#endif
