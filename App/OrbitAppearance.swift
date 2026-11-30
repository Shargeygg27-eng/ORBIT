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
    var planetSize = 1.0
    var spinRate = 1.0
    var fps = 60
    var rebirthDuration = 2.5
    var density = 1.0
    var panelOpacity = 0.018
    var outlineWidth = 0.5
    static func bound(_ value: Double, _ range: ClosedRange<Double>, fallback: Double) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
    }
    var size: Double { Self.bound(planetSize, 0.72...1.08, fallback: 1) }
    var speed: Double { Self.bound(spinRate, 0.25...3, fallback: 1) }
    var duration: Double { Self.bound(rebirthDuration, 1...4, fallback: 2.5) }
    var starDensity: Double { Self.bound(density, 0.25...2, fallback: 1) }
    var panelFill: Double { Self.bound(panelOpacity, 0...0.12, fallback: 0.018) }
    var borderWidth: CGFloat { CGFloat(Self.bound(outlineWidth, 0.25...1.5, fallback: 0.5)) }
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
                        let count = Int(Double(minimal ? 76 : (appearance.theme == .celestial ? 320 : 140)) * appearance.starDensity)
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
    @AppStorage("orbit.studio.planetSize") private var planetSize = 1.0
    @AppStorage("orbit.studio.spinRate") private var spinRate = 1.0
    @AppStorage("orbit.studio.fps") private var frameRate = 60
    @AppStorage("orbit.studio.rebirthDuration") private var rebirthDuration = 2.5
    @AppStorage("orbit.studio.starDensity") private var starDensity = 1.0
    @AppStorage("orbit.studio.panelOpacity") private var panelOpacity = 0.018
    @AppStorage("orbit.studio.outlineWidth") private var outlineWidth = 0.5
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var demoToken = 0
    @State private var demoConnected = false
    private var appearance: OrbitAppearance {
        .init(theme: OrbitTheme(rawValue: rawTheme) ?? .darkViolet, glow: glow, stars: stars, motion: motion && !reduceMotion, oled: oled, planetSize: planetSize, spinRate: spinRate, fps: frameRate, rebirthDuration: rebirthDuration, density: starDensity, panelOpacity: panelOpacity, outlineWidth: outlineWidth)
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Твой космос.").font(.title2.weight(.light))
                    VStack(spacing: 8) {
                        OrbitGlobe(connected: demoConnected, motion: appearance.motion, celestial: appearance.theme == .celestial,
                                   glow: appearance.intensity, size: appearance.size, spinRate: appearance.speed, frameRate: appearance.fps,
                                   rebirthDuration: appearance.duration, rebirthToken: demoToken, powerLabel: "Демонстрация анимации",
                                   onPower: { demoConnected.toggle(); if appearance.motion { demoToken &+= 1 } })
                            .frame(height: 236)
                            .background { OrbitSpaceBackground(minimal: true).clipped() }
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                        Text("Предпросмотр · коснись Земли").font(.caption)
                        Text("Не переключает настоящий VPN").font(.caption2).foregroundStyle(.secondary)
                    }.padding(12).orbitPanel(22)
                    Text("Планета").font(.headline)
                    studioSlider("Размер", value: $planetSize, range: 0.72...1.08, format: "%.2f×")
                    studioSlider("Вращение", value: $spinRate, range: 0.25...3, format: "%.2f×")
                    studioSlider("Распад и сборка", value: $rebirthDuration, range: 1...4, format: "%.1f с")
                    Picker("Частота кадров", selection: $frameRate) {
                        Text("30 FPS").tag(30); Text("60 FPS").tag(60); Text("До 120 FPS").tag(120)
                    }.pickerStyle(.segmented)
                    Text("Частота ограничена экраном, энергосбережением и производительностью.").font(.caption2).foregroundStyle(.secondary)
                    Text("Стекло").font(.headline)
                    studioSlider("Заливка", value: $panelOpacity, range: 0...0.12, format: "%.3f")
                    studioSlider("Контур", value: $outlineWidth, range: 0.25...1.5, format: "%.2f pt")
                    studioSlider("Плотность звёзд", value: $starDensity, range: 0.25...2, format: "%.2f×")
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
                        planetSize = 1; spinRate = 1; frameRate = 60; rebirthDuration = 2.5; starDensity = 1; panelOpacity = 0.018; outlineWidth = 0.5
                    }.font(.subheadline)
                }.padding(20)
            }
            .background { OrbitSpaceBackground() }
            .orbitPage("ORBIT Studio 2.0")
        }
        .environment(\.orbitAppearance, appearance)
        .preferredColorScheme(.dark)
    }
    private func studioSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack { Text(title); Spacer(); Text(String(format: format, value.wrappedValue)).monospacedDigit().foregroundStyle(.secondary) }
            Slider(value: value, in: range).accessibilityLabel(title)
        }.padding(12).orbitPanel(16)
    }
}
