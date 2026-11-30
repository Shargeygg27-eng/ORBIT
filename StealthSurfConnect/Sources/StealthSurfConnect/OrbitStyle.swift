#if os(iOS) && canImport(SwiftUI)
import SwiftUI
struct OrbitBackdrop: View {
 var body: some View {
  ZStack { Color.black; RadialGradient(colors: [Color(red: 0.28, green: 0.17, blue: 0.40).opacity(0.8), .clear], center: .topTrailing, startRadius: 0, endRadius: 340) }.ignoresSafeArea()
 }
}
struct OrbitGlass: ViewModifier {
 func body(content: Content) -> some View {
  if #available(iOS 26.0, *) {
   #if compiler(>=6.2)
   content.glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 24))
   #else
   fallback(content)
   #endif
  } else { fallback(content) }
 }
 private func fallback(_ content: Content) -> some View {
  content.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24)).overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.14), lineWidth: 0.7))
 }
}
extension View { func orbitGlass() -> some View { modifier(OrbitGlass()) } }
#endif
