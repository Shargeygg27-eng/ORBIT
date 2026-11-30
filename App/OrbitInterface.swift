import SwiftUI

struct OrbitTapStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).opacity(configuration.isPressed ? 0.65 : 1)
    }
}
struct OrbitClearSurface: ViewModifier {
    @Environment(\.orbitAppearance) private var appearance
    var radius: CGFloat
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content.background(shape.fill(Color.white.opacity(0.022)))
            .overlay { shape.strokeBorder(LinearGradient(colors: [appearance.theme.edge.opacity(0.42), .white.opacity(0.07), appearance.theme.edge.opacity(0.22)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8).allowsHitTesting(false) }
            .contentShape(shape)
    }
}
struct OrbitToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 8)
                Capsule().fill(configuration.isOn ? Color.purple.opacity(0.34) : Color.white.opacity(0.025))
                    .overlay(Capsule().strokeBorder(Color(red: 0.77, green: 0.66, blue: 0.93).opacity(configuration.isOn ? 0.85 : 0.30), lineWidth: 0.8))
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) { Circle().fill(configuration.isOn ? Color.white : .gray).frame(width: 17, height: 17).padding(4) }
                    .frame(width: 43, height: 25)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(OrbitTapStyle()).accessibilityValue(configuration.isOn ? "Включено" : "Выключено")
    }
}
struct OrbitPageChrome: ViewModifier {
    let title: String
    var onBack: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.orbitAppearance) private var appearance
    func body(content: Content) -> some View {
        content.scrollIndicators(.hidden).scrollContentBackground(.hidden).background { OrbitSpaceBackground() }
            .foregroundStyle(.white).tint(appearance.theme.edge).toggleStyle(OrbitToggleStyle())
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 13) {
                    Button { if let onBack { onBack() } else { dismiss() } } label: {
                        Image(systemName: "chevron.left").font(.system(size: 17, weight: .medium)).frame(width: 44, height: 44).orbitPanel(22)
                    }.buttonStyle(OrbitTapStyle()).accessibilityLabel("Назад")
                    VStack(alignment: .leading, spacing: 3) {
                        Text("O R B I T").font(.system(size: 9, weight: .medium)).foregroundStyle(appearance.theme.edge)
                        Text(title).font(.system(size: 19, weight: .light)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }.padding(.horizontal, 18).padding(.vertical, 9).background(Color.black.opacity(0.12))
            }
    }
}
extension View {
    func orbitPanel(_ radius: CGFloat = 18) -> some View { modifier(OrbitClearSurface(radius: radius)) }
    func orbitPage(_ title: String, onBack: (() -> Void)? = nil) -> some View { modifier(OrbitPageChrome(title: title, onBack: onBack)) }
    func orbitList() -> some View { listStyle(.insetGrouped).scrollIndicators(.hidden).scrollContentBackground(.hidden).environment(\.defaultMinListRowHeight, 46) }
    func orbitListRows() -> some View { listRowBackground(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.025))).listRowSeparatorTint(Color.white.opacity(0.09)) }
}
struct OrbitActionTile: View {
    let title: String
    let subtitle: String
    let symbol: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).font(.system(size: 19, weight: .light)).foregroundStyle(Color(red: 0.82, green: 0.74, blue: 0.96))
                Text(title).font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, minHeight: 64, alignment: .leading).padding(12).orbitPanel().contentShape(Rectangle())
        }.buttonStyle(OrbitTapStyle())
    }
}
struct OrbitAssistantOrb: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Color.purple.opacity(pulse ? 0.38 : 0.20), .clear], center: .center, startRadius: 20, endRadius: 85)).frame(width: 170, height: 170)
            Circle().fill(RadialGradient(colors: [Color(red: 0.20, green: 0.12, blue: 0.33), .black], center: .topLeading, startRadius: 0, endRadius: 100)).overlay(Circle().strokeBorder(Color.purple.opacity(0.8), lineWidth: 1)).frame(width: 88, height: 88)
            Ellipse().stroke(Color.purple.opacity(0.5), lineWidth: 0.8).frame(width: 130, height: 35).rotationEffect(.degrees(-28))
            Ellipse().stroke(Color.white.opacity(0.16), lineWidth: 0.7).frame(width: 142, height: 48).rotationEffect(.degrees(38))
            Image(systemName: "sparkles").font(.system(size: 31, weight: .ultraLight))
        }.frame(height: 130).accessibilityHidden(true)
        .onAppear { if !reduceMotion { withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) { pulse = true } } }
    }
}
