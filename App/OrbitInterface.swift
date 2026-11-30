import SwiftUI

private struct OrbitSettingsGlassKey: EnvironmentKey {
    static let defaultValue = false
}
extension EnvironmentValues {
    var orbitSettingsGlass: Bool {
        get { self[OrbitSettingsGlassKey.self] }
        set { self[OrbitSettingsGlassKey.self] = newValue }
    }
}

struct OrbitSettingsBackdrop: View {
    var body: some View {
        ZStack {
            Color.black
            RadialGradient(colors: [.white.opacity(0.032), .clear], center: .top, startRadius: 0, endRadius: 380)
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct OrbitTapStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).opacity(configuration.isPressed ? 0.65 : 1)
    }
}
struct OrbitClearSurface: ViewModifier {
    @Environment(\.orbitAppearance) private var appearance
    @Environment(\.orbitSettingsGlass) private var settingsGlass
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var radius: CGFloat
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background {
            if settingsGlass || appearance.economy {
                shape.fill(Color.white.opacity(reduceTransparency ? max(0.10, appearance.panelFill) : appearance.panelFill))
            } else {
                shape.fill(.ultraThinMaterial)
            }
        }
        .overlay {
            shape.strokeBorder(Color.white.opacity(settingsGlass ? 0.20 : 0.14), lineWidth: (settingsGlass || appearance.economy) ? appearance.borderWidth : 0.65)
                .allowsHitTesting(false)
        }
        .contentShape(shape)
    }
}
struct OrbitToggleStyle: ToggleStyle {
    @Environment(\.orbitSettingsGlass) private var settingsGlass
    @Environment(\.orbitAppearance) private var appearance
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 8)
                Capsule().fill(configuration.isOn ? (settingsGlass ? appearance.accent.color.opacity(0.85) : Color.purple.opacity(0.34)) : Color.white.opacity(0.018))
                    .overlay(Capsule().strokeBorder((settingsGlass ? Color.white : Color(red: 0.77, green: 0.66, blue: 0.93)).opacity(configuration.isOn ? 0.6 : 0.30), lineWidth: 0.5))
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
        content.scrollIndicators(.hidden).scrollContentBackground(.hidden).background { OrbitSettingsBackdrop() }
            .foregroundStyle(.white).tint(.white).toggleStyle(OrbitToggleStyle())
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                ZStack {
                    Text(title).font(.system(size: 21, weight: .semibold)).multilineTextAlignment(.center).padding(.horizontal, 52)
                    HStack {
                        Button { if let onBack { onBack() } else { dismiss() } } label: {
                            Image(systemName: "chevron.left").font(.system(size: 21, weight: .medium))
                                .foregroundStyle(appearance.accent.color)
                                .frame(width: 44, height: 44)
                        }.buttonStyle(OrbitTapStyle()).accessibilityLabel("Назад")
                        Spacer(minLength: 0)
                    }
                }.padding(.horizontal, 10).frame(minHeight: 54).background(Color.black.opacity(0.84))

            }
            .environment(\.orbitSettingsGlass, true)
    }
}
extension View {
    func orbitControl(_ radius: CGFloat = 22) -> some View { modifier(OrbitControlSurface(radius: radius)) }
    func orbitPanel(_ radius: CGFloat = 18) -> some View { modifier(OrbitClearSurface(radius: radius)) }
    func orbitPage(_ title: String, onBack: (() -> Void)? = nil) -> some View { modifier(OrbitPageChrome(title: title, onBack: onBack)) }
    func orbitList() -> some View { listStyle(.insetGrouped).scrollIndicators(.hidden).scrollContentBackground(.hidden).environment(\.defaultMinListRowHeight, 46) }
    func orbitListRows() -> some View {
        modifier(OrbitOutlineListRow())
    }
}
private struct OrbitControlSurface: ViewModifier {
    @Environment(\.orbitSettingsGlass) private var settingsGlass
    @Environment(\.orbitAppearance) private var appearance
    var radius: CGFloat
    @ViewBuilder func body(content: Content) -> some View {
        if settingsGlass || appearance.economy {
            content.orbitPanel(radius)
        } else if #available(iOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else { content.orbitPanel(radius) }
    }
}
private struct OrbitOutlineListRow: ViewModifier {
    @Environment(\.orbitAppearance) private var appearance
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    func body(content: Content) -> some View {
        // Keep native inset-grouped section clipping and row actions.
        // Continuous side rules replace separate rounded outlines on every row.
        content.listRowBackground(
            Color.white.opacity(reduceTransparency ? max(0.10, appearance.panelFill) : appearance.panelFill)
                .overlay(alignment: .leading) { Rectangle().fill(Color.white.opacity(0.14)).frame(width: appearance.borderWidth).allowsHitTesting(false) }
                .overlay(alignment: .trailing) { Rectangle().fill(Color.white.opacity(0.14)).frame(width: appearance.borderWidth).allowsHitTesting(false) }
        ).listRowSeparatorTint(Color.white.opacity(0.12))
            .listSectionSeparatorTint(Color.white.opacity(0.14))
    }
}
struct OrbitActionTile: View {
    let title: String
    let subtitle: String
    let symbol: String
    let action: () -> Void
    @Environment(\.orbitAppearance) private var appearance
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).font(.system(size: 19, weight: .light)).foregroundStyle(appearance.accent.color)
                Text(title).font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, minHeight: 64, alignment: .leading).padding(12).orbitPanel().contentShape(Rectangle())
        }.buttonStyle(OrbitTapStyle())
    }
}
struct OrbitAssistantOrb: View {
    @Environment(\.orbitAppearance) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [appearance.accent.color.opacity(pulse ? 0.25 : 0.12), .clear], center: .center, startRadius: 20, endRadius: 85)).frame(width: 170, height: 170)
            Circle().fill(RadialGradient(colors: [appearance.accent.color.opacity(0.18), .black], center: .topLeading, startRadius: 0, endRadius: 100)).overlay(Circle().strokeBorder(appearance.accent.color.opacity(0.65), lineWidth: 1)).frame(width: 88, height: 88)
            Ellipse().stroke(appearance.accent.color.opacity(0.45), lineWidth: 0.8).frame(width: 130, height: 35).rotationEffect(.degrees(-28))
            Ellipse().stroke(Color.white.opacity(0.16), lineWidth: 0.7).frame(width: 142, height: 48).rotationEffect(.degrees(38))
            Image(systemName: "sparkles").font(.system(size: 31, weight: .ultraLight))
        }.frame(height: 130).accessibilityHidden(true)
        .onAppear { if !reduceMotion && !appearance.economy && appearance.motion { withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) { pulse = true } } }
    }
}
