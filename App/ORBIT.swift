import SwiftUI
#if canImport(StealthSurfConnect)
import StealthSurfConnect
#endif
import NetworkExtension
import UIKit

@main struct OrbitApp: App {
    var body: some Scene { WindowGroup { Dashboard() } }
}
struct Dashboard: View {
    @State private var link = ""
    @StateObject private var store = ServerStore()
    @StateObject private var metrics = NetworkMetrics()
    @StateObject private var vpn = VPNController()
    @StateObject private var adaptive = OrbitAdaptive()
    @AppStorage("orbit.adaptive.mode") private var adaptiveMode = OrbitAdaptiveRank.Mode.stability.rawValue
    @AppStorage("orbit.adaptive.autoSelect") private var autoSelect = false
    @AppStorage("orbit.adaptive.failover") private var failover = false
    @State private var showAdaptive = false
    @State private var showTransport = false
    @State private var showEngine = false
    @State private var tab = 0
    @State private var showImport = false
    @State private var showStealthSurf = false
    @State private var showNetworkSettings = false
    @State private var showSecurity = false
    private var connected: Bool { vpn.status == .connected }
    private var active: Bool { connected || vpn.status == .connecting || vpn.status == .reasserting }
    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 680
            let inset: CGFloat = geo.size.width < 375 ? 12 : 18
            let globeHeight = max(80, min(geo.size.width * 0.98, geo.size.height - 285))
            ZStack {
                Color.black.ignoresSafeArea()
                RadialGradient(colors: [.clear, .black], center: .init(x: 0.5, y: 0.36), startRadius: 0, endRadius: geo.size.width * 0.8)
                    .ignoresSafeArea().allowsHitTesting(false)
                VStack(spacing: compact ? 7 : 12) {
                    Text("ORBIT").font(.system(size: 26, weight: .light)).tracking(8).frame(maxWidth: .infinity)
                    if tab == 0 {
                        VStack(spacing: compact ? 7 : 10) {
                                OrbitGlobe(connected: connected).frame(height: globeHeight)
                                    .background {
                                        Circle().strokeBorder(.white.opacity(0.28), lineWidth: 12)
                                            .blur(radius: 24).padding(10)
                                    }
                                HStack(spacing: 9) {
                                    Circle().fill(connected ? .white : .gray).frame(width: 8, height: 8)
                                    Text(connected ? "VPN подключён" : active ? "Подключение…" : "VPN не подключён").font(.system(size: 17, weight: .light)).fixedSize(horizontal: false, vertical: true)
                                }
                                HStack(spacing: 14) {
                                    Button {
                                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                                        Task {
                                            if !active && autoSelect, let kind = adaptive.networkKind, let best = store.recommended(mode: .init(rawValue: adaptiveMode) ?? .stability, network: kind) {
                                                store.selected = best.id
                                            }
                                            let plan = !active && failover && adaptive.networkKind != nil ? store.failoverPlan(mode: .init(rawValue: adaptiveMode) ?? .stability, network: adaptive.networkKind) : nil
                                            await vpn.toggle(link: store.link, plan: plan, profileID: store.selected)
                                        }
                                    } label: {
                                        Image(systemName: "power")
                                            .font(.system(size: 29, weight: .light))
                                            .frame(width: 76, height: 76)
                                            .orbitGlass()
                                            .shadow(color: .white.opacity(connected ? 0.45 : 0.06), radius: 15)
                                    }.accessibilityLabel(active ? "Отключить" : "Подключить").disabled(adaptive.busy && !active)
                                    Button { tab = 1 } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "server.rack").font(.system(size: 23, weight: .light))
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text("Сервер").font(.caption).foregroundStyle(.secondary)
                                                Text(store.servers.first { $0.id == store.selected }?.name ?? "Выбрать").font(.system(size: 16, weight: .medium)).lineLimit(1)
                                            }
                                            Spacer(minLength: 0)
                                            Image(systemName: "chevron.right").font(.caption)
                                        }.padding(.horizontal, 18).frame(height: 76).orbitGlass()
                                    }
                                }
                                if !vpn.errorMessage.isEmpty { Text(vpn.errorMessage == "Import a VLESS or VMess link first" ? "Добавьте подписку в разделе «Серверы»" : vpn.errorMessage).font(.caption2).lineLimit(1).foregroundStyle(.secondary) }

                            }.frame(maxHeight: .infinity, alignment: .top)
                    } else if tab == 1 {
                        ScrollView {
                            VStack(spacing: 12) {
                                Text("Серверы").font(.title2.bold()).frame(maxWidth: .infinity, alignment: .leading)
                                Button { showAdaptive = true } label: { Label("ORBIT Adaptive", systemImage: "waveform.path.ecg").frame(maxWidth: .infinity).padding().orbitGlass() }
                                Button { showImport = true } label: { Label("Добавить подписку", systemImage: "plus.circle").frame(maxWidth: .infinity).padding().orbitGlass() }
                                #if canImport(StealthSurfConnect)
                                Button { showStealthSurf = true } label: { Label("StealthSurf", systemImage: "network").frame(maxWidth: .infinity).padding().orbitGlass() }
                                #endif
                                ForEach(store.servers) { server in
                                    Button { store.selected = server.id; tab = 0 } label: {
                                        HStack { Image(systemName: "server.rack"); Text(server.name); Spacer(); if store.selected == server.id { Image(systemName: "checkmark.circle.fill") } }.padding().orbitGlass()
                                    }
                                }
                            }
                        }
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                Text("Настройки").font(.title2.bold())
                                Button { showAdaptive = true } label: { Label("ORBIT Adaptive", systemImage: "waveform.path.ecg").frame(maxWidth: .infinity).padding(14).orbitGlass() }
                                Button { showEngine = true } label: { Label("Сетевой движок", systemImage: "cpu").frame(maxWidth: .infinity).padding(14).orbitGlass() }
                                Button { showTransport = true } label: { Label("ORBIT Transport", systemImage: "point.3.connected.trianglepath.dotted").frame(maxWidth: .infinity).padding(14).orbitGlass() }
                                Button { showNetworkSettings = true } label: { Label("Сеть и маршрутизация", systemImage: "slider.horizontal.3").frame(maxWidth: .infinity).padding(14).orbitGlass() }
                                Button { showSecurity = true } label: { Label("Security Center", systemImage: "shield.lefthalf.filled").frame(maxWidth: .infinity).padding(14).orbitGlass() }
                                Text("Диагностика").font(.headline)
                                HStack { metric("IP", metrics.ip, "location"); metric("HTTP", metrics.latency, "arrow.left.arrow.right"); metric("Скорость", metrics.speed, "speedometer") }
                                Button { Task { await metrics.measure(whileConnected: { vpn.status == .connected }) } } label: { Text("Проверить соединение").padding(12).orbitGlass() }.disabled(metrics.busy || !connected)
                                HStack { metric("HTTP-разброс", metrics.httpVariation, "waveform"); metric("HTTP-успех", metrics.httpSuccess, "checkmark.circle") }
                                if let date = metrics.measuredAt { Text("Измерено: " + date.formatted(date: .omitted, time: .standard)).font(.caption2) }
                                Text("HTTP-проверки не являются ICMP-пингом или измерением потери пакетов.").font(.caption2).foregroundStyle(.secondary)
                                Text(metrics.message).font(.caption)
                                Text("ORBIT • Xray").foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    HStack(spacing: 2) {
                        nav(0, "house", "Главная")
                        nav(1, "server.rack", "Серверы")
                        nav(2, "gearshape", "Настройки")
                    }.padding(5).orbitGlass()
                }.frame(maxWidth: 600).padding(.horizontal, inset).padding(.vertical, compact ? 3 : 6)
            }
        }.foregroundStyle(.white).buttonStyle(.plain).preferredColorScheme(.dark)
        .task { try? await vpn.load() }
        #if canImport(StealthSurfConnect)
        .sheet(isPresented: $showStealthSurf) {
            NavigationStack {
                StealthSurfConsoleView(onConnection: { snapshot in
                    try await MainActor.run {
                        try store.importStealthSurf(configID: snapshot.configID, link: snapshot.connectionURL)
                    }
                })
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Готово") { showStealthSurf = false } } }
            }
        }
        #endif
        .sheet(isPresented: $showEngine) { OrbitEngineView(vpn: vpn) }
        .sheet(isPresented: $showTransport) { OrbitTransportView(store: store, vpn: vpn) }
        .sheet(isPresented: $showAdaptive) { OrbitAdaptiveView(store: store, vpn: vpn, adaptive: adaptive) }
        .sheet(isPresented: $showSecurity) { OrbitSecurityView(store: store, vpn: vpn) }
        .sheet(isPresented: $showNetworkSettings) { OrbitNetworkSettingsView() }
        .sheet(isPresented: $showImport) {
            NavigationStack {
                Form {
                    TextEditor(text: $link).frame(minHeight: 100).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Импортировать подписку") { Task { await store.add(link); if store.vaultAvailable { link = "" } } }.disabled(store.busy || !store.vaultAvailable)
                    if !store.vaultAvailable { Button("Открыть хранилище повторно") { store.reloadVault() } }
                    Text(store.message)
                    ForEach(store.servers) { server in
                        Button { store.selected = server.id; showImport = false } label: { HStack { Text(server.name); Spacer(); if store.selected == server.id { Image(systemName: "checkmark") } } }
                    }
                }.scrollContentBackground(.hidden).background(Color.black).navigationTitle("Подписки").toolbar { Button("Готово") { showImport = false } }
            }
        }
    }
    func iconTile(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 17, weight: .light)).frame(width: 40, height: 40).orbitGlass()
    }
    func nav(_ index: Int, _ icon: String, _ label: String) -> some View {
        Button { tab = index } label: {
            VStack(spacing: 5) { Image(systemName: icon).font(.system(size: 19, weight: .light)); Text(label).font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.8) }
                .frame(maxWidth: .infinity).padding(.vertical, 7).background(tab == index ? Color.white.opacity(0.025) : .clear, in: Capsule())
        }
    }
    func metric(_ name: String, _ value: String, _ icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 20, weight: .light))
            Text(name).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.caption2.monospaced()).lineLimit(2).minimumScaleFactor(0.55)
        }.frame(maxWidth: .infinity).padding(.vertical, 8).orbitGlass()
    }
}

private extension View {
    func orbitGlass() -> some View {
        self.background {
            Capsule().fill(Color.clear)
        }
        .overlay {
            Capsule().strokeBorder(LinearGradient(stops: [
                .init(color: .white.opacity(0.85), location: 0),
                .init(color: .white.opacity(0.12), location: 0.36),
                .init(color: .white.opacity(0.08), location: 0.62),
                .init(color: .white.opacity(0.65), location: 1)
            ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.1)
            .allowsHitTesting(false)
        }
        .overlay {
            Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.30), .clear, .white.opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 5)
                .blur(radius: 1.6).clipShape(Capsule()).allowsHitTesting(false)
        }
        .overlay {
            Capsule().inset(by: 3).stroke(LinearGradient(colors: [.white.opacity(0.32), .clear, .white.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 0.7).allowsHitTesting(false)
        }
        .contentShape(Capsule())
    }
}
