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
    var minimal = false
    @Environment(\.orbitAppearance) private var appearance
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if !appearance.oled && !minimal {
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
                        let count = minimal ? 76 : (appearance.theme == .celestial ? 320 : 140)
                        for i in 0..<count {
                            let x = next() * size.width
                            let y = next() * size.height
                            let r = minimal ? (i % 23 == 0 ? 0.85 : 0.30 + next() * 0.45) : (i % 23 == 0 ? 1.25 : 0.35 + next() * 0.45)
                            let opacity = minimal ? 0.07 + next() * 0.20 : 0.12 + next() * 0.38
                            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(opacity)))
                        }
                    }
                }
            }
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension View { func orbitGlass() -> some View { orbitPanel(28) } }

struct OrbitStudioView: View {
    @AppStorage(OrbitAppearance.themeKey) private var rawTheme = OrbitTheme.darkViolet.rawValue
    @AppStorage(OrbitAppearance.glowKey) private var glow = 0.65
    @AppStorage(OrbitAppearance.starsKey) private var stars = true
    @AppStorage(OrbitAppearance.motionKey) private var motion = true
    @AppStorage("orbit.studio.haptics") private var haptics = true
    @AppStorage("orbit.studio.oled") private var oled = false
    @AppStorage("orbit.studio.intro") private var intro = true
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Твой космос.").font(.title2.weight(.light))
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
                                .orbitPanel(18)
                        }.buttonStyle(OrbitTapStyle())
                         .accessibilityAddTraits(rawTheme == theme.rawValue ? .isSelected : [])
                    }
                    Text("Атмосфера").font(.headline)
                    Slider(value: $glow, in: 0...1).accessibilityLabel("Интенсивность свечения")
                    Text("Свечение: \(Int(min(1, max(0, glow.isFinite ? glow : 0.65)) * 100))%").font(.caption).foregroundStyle(.secondary)
                    Toggle("Звёздное поле", isOn: $stars)
                    Toggle("Вращение планеты", isOn: $motion)
                    Toggle("Тактильный отклик", isOn: $haptics)
                    Toggle("OLED Black", isOn: $oled)
                    Toggle("Singularity · заставка при запуске", isOn: $intro)
                    Text("Локальная анимация без звука и загрузок. Коснитесь экрана, чтобы пропустить.").font(.caption).foregroundStyle(.secondary)
                    Text("Карты Земли: NASA Earth Observatory / Blue Marble / Black Marble.").font(.caption2).foregroundStyle(.secondary)
                    Text("Тема и эффекты меняют только внешний вид. VPN и профили не перезапускаются. Системное уменьшение движения имеет приоритет.").font(.caption).foregroundStyle(.secondary)
                    Button("Восстановить стандартный вид") {
                        rawTheme = OrbitTheme.darkViolet.rawValue; glow = 0.65; stars = true; motion = true; haptics = true; oled = false; intro = true
                    }.font(.subheadline)
                }.padding(20)
            }
            .background { OrbitSpaceBackground() }
            .orbitPage("ORBIT Studio")
        }
        .environment(\.orbitAppearance, OrbitAppearance(theme: OrbitTheme(rawValue: rawTheme) ?? .darkViolet, glow: glow, stars: stars, motion: motion, oled: oled))
        .preferredColorScheme(.dark)
    }
}
