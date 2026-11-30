import SwiftUI

enum OrbitTheme: String, CaseIterable, Identifiable {
    case darkViolet, celestial
    var id: String { rawValue }
    var title: String { self == .darkViolet ? "Dark Violet" : "Celestial Edition" }
    var detail: String {
        self == .darkViolet ? "Сдержанный фиолетовый космос и минимализм." :
            "Глубокая атмосфера, звёздное поле и выразительное оптическое стекло."
    }
    var atmosphere: Color { self == .darkViolet ? Color(red: 0.30, green: 0.19, blue: 0.40) : Color(red: 0.40, green: 0.28, blue: 0.64) }
    var edge: Color { self == .darkViolet ? Color(red: 0.80, green: 0.75, blue: 0.91) : Color(red: 0.86, green: 0.81, blue: 1) }
}
struct OrbitAppearance {
    static let themeKey = "orbit.studio.theme"
    static let glowKey = "orbit.studio.glow"
    static let starsKey = "orbit.studio.stars"
    static let motionKey = "orbit.studio.motion"
    var theme: OrbitTheme = .darkViolet
    var glow: Double = 0.65
    var stars = true
    var motion = true
    var oled = false
    var intensity: Double { glow.isFinite ? min(1, max(0, glow)) : 0.65 }
}
private struct OrbitAppearanceKey: EnvironmentKey {
    static let defaultValue = OrbitAppearance()
}
extension EnvironmentValues {
    var orbitAppearance: OrbitAppearance {
        get { self[OrbitAppearanceKey.self] }
        set { self[OrbitAppearanceKey.self] = newValue }
    }
}

struct OrbitSpaceBackground: View {
    @Environment(\.orbitAppearance) private var appearance
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if !appearance.oled {
                RadialGradient(colors: [appearance.theme.atmosphere.opacity(appearance.intensity * 0.6), .clear], center: .init(x: 0.82, y: 0.25), startRadius: 8, endRadius: geo.size.width * 0.95)
                RadialGradient(colors: [appearance.theme.atmosphere.opacity(appearance.intensity * 0.34), .clear], center: .init(x: 0.03, y: 0.75), startRadius: 0, endRadius: geo.size.width)
                }
                if appearance.stars {
                    Canvas { context, size in
                        var seed: UInt64 = 82729
                        func next() -> Double {
                            seed = seed &* 6364136223846793005 &+ 1442695040888963407
                            return Double(seed >> 40) / Double(1 << 24)
                        }
                        let count = appearance.theme == .celestial ? 320 : 140
                        for i in 0..<count {
                            let x = next() * size.width
                            let y = next() * size.height
                            let r = i % 23 == 0 ? 1.25 : 0.35 + next() * 0.45
                            let opacity = 0.12 + next() * 0.38
                            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(opacity)))
                        }
                    }
                }
            }
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct OrbitOpticalGlass: ViewModifier {
    @Environment(\.orbitAppearance) private var appearance
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(appearance.theme.atmosphere.opacity(appearance.theme == .celestial ? 0.26 : 0.10)).interactive(), in: Capsule())
        } else {
            fallback(content)
        }
    }
    private func fallback(_ content: Content) -> some View {
        let celestial = appearance.theme == .celestial
        let edge = appearance.theme.edge
        return content
            .background {
                Capsule().fill(.ultraThinMaterial)
                Capsule().fill(LinearGradient(colors: [appearance.theme.atmosphere.opacity(celestial ? 0.32 : 0.12), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay {
                Capsule().strokeBorder(LinearGradient(stops: [
                    .init(color: edge.opacity(celestial ? 0.90 : 0.53), location: 0),
                    .init(color: .white.opacity(0.10), location: 0.36),
                    .init(color: .white.opacity(0.05), location: 0.65),
                    .init(color: edge.opacity(celestial ? 0.65 : 0.32), location: 1)
                ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.0)
                .allowsHitTesting(false)
            }
            .overlay {
                if celestial {
                    Capsule().inset(by: 3).stroke(LinearGradient(colors: [.white.opacity(0.35), .clear, edge.opacity(0.18)], startPoint: .top, endPoint: .bottom), lineWidth: 0.7)
                        .allowsHitTesting(false)
                }
            }
            .shadow(color: appearance.theme.atmosphere.opacity(celestial ? appearance.intensity * 0.26 : 0.08), radius: celestial ? 12 : 4, y: 2)
            .contentShape(Capsule())
    }
}
extension View {
    func orbitGlass() -> some View { modifier(OrbitOpticalGlass()) }
}

struct OrbitStudioView: View {
    @AppStorage(OrbitAppearance.themeKey) private var rawTheme = OrbitTheme.darkViolet.rawValue
    @AppStorage(OrbitAppearance.glowKey) private var glow = 0.65
    @AppStorage(OrbitAppearance.starsKey) private var stars = true
    @AppStorage(OrbitAppearance.motionKey) private var motion = true
    @AppStorage("orbit.studio.haptics") private var haptics = true
    @AppStorage("orbit.studio.oled") private var oled = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Темы").font(.title2.weight(.light))
                    ForEach(OrbitTheme.allCases) { theme in
                        Button {
                            rawTheme = theme.rawValue
                        } label: {
                            HStack(spacing: 14) {
                                ZStack {
                                    Circle().fill(theme.atmosphere.opacity(0.30)).blur(radius: 9)
                                    Circle().fill(RadialGradient(colors: [theme.atmosphere, .black], center: .topLeading, startRadius: 2, endRadius: 55))
                                        .overlay(Circle().strokeBorder(theme.edge.opacity(0.65), lineWidth: 1))
                                        .padding(9)
                                }.frame(width: 76, height: 76)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(theme.title).font(.headline)
                                    Text(theme.detail).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: rawTheme == theme.rawValue ? "checkmark.circle.fill" : "circle")
                            }.padding(12)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
                        }.buttonStyle(.plain)
                         .accessibilityAddTraits(rawTheme == theme.rawValue ? .isSelected : [])
                    }
                    Text("Атмосфера").font(.headline)
                    Slider(value: $glow, in: 0...1).accessibilityLabel("Интенсивность свечения")
                    Text("Свечение: \(Int(min(1, max(0, glow.isFinite ? glow : 0.65)) * 100))%").font(.caption).foregroundStyle(.secondary)
                    Toggle("Звёздное поле", isOn: $stars)
                    Toggle("Вращение планеты", isOn: $motion)
                    Toggle("Тактильный отклик", isOn: $haptics)
                    Toggle("OLED Black", isOn: $oled)
                    Text("Карты Земли: NASA Earth Observatory / Blue Marble / Black Marble.").font(.caption2).foregroundStyle(.secondary)
                    Text("Тема и эффекты меняют только внешний вид. VPN и профили не перезапускаются. Системное уменьшение движения имеет приоритет.").font(.caption).foregroundStyle(.secondary)
                    Button("Восстановить стандартный вид") {
                        rawTheme = OrbitTheme.darkViolet.rawValue; glow = 0.65; stars = true; motion = true; haptics = true; oled = false
                    }.font(.subheadline)
                }.padding(20)
            }
            .background { OrbitSpaceBackground() }
            .navigationTitle("ORBIT Studio")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } } }
        }
        .environment(\.orbitAppearance, OrbitAppearance(theme: OrbitTheme(rawValue: rawTheme) ?? .darkViolet, glow: glow, stars: stars, motion: motion, oled: oled))
        .preferredColorScheme(.dark)
    }
}
