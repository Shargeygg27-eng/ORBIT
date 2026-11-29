import SwiftUI
import NetworkExtension

@main struct OrbitApp: App {
    var body: some Scene { WindowGroup { Dashboard() } }
}
struct Dashboard: View {
    @State private var link = ""
    @StateObject private var store = ServerStore()
    @StateObject private var metrics = NetworkMetrics()
    @StateObject private var vpn = VPNController()
    @State private var tab = 0
    @State private var showImport = false
    private var connected: Bool { vpn.status == .connected }
    private var active: Bool { connected || vpn.status == .connecting || vpn.status == .reasserting }
    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 680
            let inset: CGFloat = geo.size.width < 375 ? 12 : 18
            let globeHeight = max(80, min(geo.size.width * 0.80, geo.size.height - 410))
            ZStack {
                Color.black.ignoresSafeArea()
                Canvas { ctx, size in
                    for i in 0..<240 {
                        let x = Double((i * 7919) % 1009) / 1009 * size.width
                        let y = Double((i * 3571) % 1013) / 1013 * size.height
                        let r = i % 17 == 0 ? 1.5 : 0.6
                        ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(i % 17 == 0 ? 0.65 : 0.22)))
                    }
                }.ignoresSafeArea().allowsHitTesting(false)
                VStack(spacing: compact ? 7 : 12) {
                    HStack {
                        Button { tab = 3 } label: { iconTile("chart.bar.xaxis") }
                        Spacer()
                        Text("O R B I T").font(.system(size: 24, weight: .medium))
                        Spacer()
                        Button { showImport = true } label: { iconTile("plus") }
                    }
                    if tab == 0 {
                        VStack(spacing: compact ? 7 : 10) {
                                OrbitGlobe(connected: connected).frame(height: globeHeight)
                                HStack(spacing: 9) {
                                    Circle().fill(connected ? .white : .gray).frame(width: 8, height: 8)
                                    Text(connected ? "VPN подключён" : active ? "Подключение…" : "VPN не подключён").font(.system(size: 17, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                                }
                                Button { Task { await vpn.toggle(link: store.link) } } label: {
                                    Label(active ? "Отключить" : "Подключить", systemImage: "power")
                                        .font(.system(size: 17, weight: .regular)).frame(maxWidth: .infinity).frame(height: 48)
                                        .background(Color.white.opacity(0.035), in: Capsule())
                                        .overlay(Capsule().strokeBorder(.white.opacity(0.55), lineWidth: 0.8))
                                }.padding(.horizontal, 12)
                                Button { tab = 1 } label: {
                                    HStack {
                                        Image(systemName: "location.circle")
                                        Text(store.servers.first { $0.id == store.selected }?.name ?? "Выбрать сервер").lineLimit(1)
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.caption)
                                    }.font(.system(size: 15)).padding(12).background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 16))
                                }
                                if !vpn.errorMessage.isEmpty { Text(vpn.errorMessage).font(.caption2).lineLimit(1).foregroundStyle(.secondary) }
                                HStack(spacing: 8) {
                                    metric("IP", metrics.ip, "location")
                                    metric("Пинг HTTP", metrics.latency, "arrow.left.arrow.right")
                                    metric("Скорость", metrics.speed, "speedometer")
                                }
                                Button(metrics.busy ? "Измерение…" : "Проверить соединение") { Task { await metrics.measure() } }.font(.caption).foregroundStyle(.secondary).disabled(metrics.busy || !connected)
                                if !metrics.message.isEmpty { Text(metrics.message).font(.caption2).lineLimit(1).foregroundStyle(.secondary) }
                            }.frame(maxHeight: .infinity)
                    } else if tab == 1 || tab == 2 {
                        ScrollView {
                            VStack(spacing: 12) {
                                Text(tab == 1 ? "Серверы" : "Профили").font(.title2.bold()).frame(maxWidth: .infinity, alignment: .leading)
                                Button { showImport = true } label: { Label("Добавить подписку", systemImage: "plus.circle").frame(maxWidth: .infinity).padding().background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18)) }
                                ForEach(store.servers) { server in
                                    Button { store.selected = server.id; tab = 0 } label: {
                                        HStack { Image(systemName: "server.rack"); Text(server.name); Spacer(); if store.selected == server.id { Image(systemName: "checkmark.circle.fill") } }.padding().background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                                    }
                                }
                            }
                        }
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                Text("Настройки").font(.title2.bold())
                                Text("Диагностика").font(.headline)
                                HStack { metric("IP", metrics.ip, "location"); metric("HTTP", metrics.latency, "arrow.left.arrow.right"); metric("Скорость", metrics.speed, "speedometer") }
                                Button("Проверить соединение") { Task { await metrics.measure() } }.disabled(metrics.busy || !connected)
                                Text(metrics.message).font(.caption)
                                Text("ORBIT • Xray").foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    HStack(spacing: 2) {
                        nav(0, "house", "Главная")
                        nav(1, "server.rack", "Серверы")
                        nav(2, "list.bullet", "Профили")
                        nav(3, "gearshape", "Настройки")
                    }.padding(5).background(Color.white.opacity(0.035), in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.15), lineWidth: 0.7))
                }.frame(maxWidth: 600).padding(.horizontal, inset).padding(.vertical, compact ? 3 : 6)
            }
        }.foregroundStyle(.white).buttonStyle(.plain).preferredColorScheme(.dark)
        .task { try? await vpn.load() }
        .sheet(isPresented: $showImport) {
            NavigationStack {
                Form {
                    TextEditor(text: $link).frame(minHeight: 100).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Импортировать подписку") { Task { await store.add(link) } }.disabled(store.busy)
                    Text(store.message)
                    ForEach(store.servers) { server in
                        Button { store.selected = server.id; showImport = false } label: { HStack { Text(server.name); Spacer(); if store.selected == server.id { Image(systemName: "checkmark") } } }
                    }
                }.navigationTitle("Подписки").toolbar { Button("Готово") { showImport = false } }
            }
        }
    }
    func iconTile(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 17, weight: .light)).frame(width: 40, height: 40).background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 14))
    }
    func nav(_ index: Int, _ icon: String, _ label: String) -> some View {
        Button { tab = index } label: {
            VStack(spacing: 5) { Image(systemName: icon).font(.system(size: 19, weight: .light)); Text(label).font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.8) }
                .frame(maxWidth: .infinity).padding(.vertical, 7).background(tab == index ? Color.white.opacity(0.12) : .clear, in: Capsule())
        }
    }
    func metric(_ name: String, _ value: String, _ icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 20, weight: .light))
            Text(name).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.caption2.monospaced()).lineLimit(2).minimumScaleFactor(0.55)
        }.frame(maxWidth: .infinity).padding(.vertical, 8).background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 19)).overlay(RoundedRectangle(cornerRadius: 19).strokeBorder(.white.opacity(0.13), lineWidth: 0.7))
    }
}
