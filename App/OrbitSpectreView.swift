import SwiftUI
import NetworkExtension

struct OrbitSpectreView: View {
    @ObservedObject var vpn: VPNController
    @StateObject private var audit = OrbitSpectre()
    @Environment(\.scenePhase) private var scenePhase
    @State private var request: UUID?
    @State private var consent = false
    private struct Context: Equatable {
        let session: UUID
        let profile: UUID?
        let engine: String?
        let bridge: String
        let recoveries: Int
    }
    private var context: Context? {
        guard scenePhase == .active, vpn.status == .connected, let info = vpn.tunnelStatus,
              OrbitSpectrePolicy.fresh(info.sampledAt), let session = info.sessionIdentity,
              info.engineRunning, info.bridgeConnected, !info.recovering, info.failClosed != true,
              !info.hasDirectRules else { return nil }
        return Context(session: session, profile: info.activeProfileID, engine: info.activeEngine, bridge: info.bridge, recoveries: info.recoveryCount)
    }
    var body: some View {
        NavigationStack {
            List {
                Section("ORBIT SPECTRE") {
                    Image(systemName: "shield.checkered").font(.system(size: 38, weight: .ultraLight)).frame(maxWidth: .infinity)
                    Text("Сетевой аудит приватности. Наблюдения, а не гарантия анонимности.").font(.caption)
                    LabeledContent("Результат", value: audit.verdict)
                    Button("Начать внешний аудит") { consent = true }.disabled(context == nil || audit.running)
                    if audit.running {
                        ProgressView(value: Double(audit.readings.count), total: 5)
                        Button("Отменить") { request = nil; audit.invalidate() }
                    }
                    if context == nil { Text("Нужен подтверждённый активный туннель без правил DIRECT.").font(.caption).foregroundStyle(.secondary) }
                }.orbitListRows()
                Section("Route Inspector · локально") {
                    if let info = vpn.tunnelStatus, OrbitSpectrePolicy.fresh(info.sampledAt), vpn.status == .connected {
                        LabeledContent("Ядро", value: info.activeEngine ?? "Не подтверждено")
                        LabeledContent("DNS", value: info.dnsMode)
                        LabeledContent("MTU", value: String(info.mtu))
                        LabeledContent("Строгий режим", value: info.strictProtection == true ? "Включён" : "Не подтверждён / выключен")
                        LabeledContent("Маршруты IPv4 / IPv6", value: info.ipv4DefaultRoute == true && info.ipv6DefaultRoute == true ? "Настроены" : "Не подтверждены")
                    } else { Text("Нет свежего состояния туннеля.") }
                    Text("Показана конфигурация ORBIT, не полный маршрут каждого пакета.").font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
                Section("IP Comparison · GeoIP") {
                    ForEach(audit.readings) { row in
                        LabeledContent(row.service, value: row.address ?? "Не подтверждено")
                    }
                    LabeledContent("Сравнение одного семейства", value: audit.comparison.label)
                    LabeledContent("Страна первого IP (локальная база)", value: audit.country ?? "Не определена")
                    Text("Различие IP не доказывает утечку. ASN и репутация не проверяются.").font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
                Section("HTTPS / DNS / TLS") {
                    ForEach(audit.readings) { row in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(row.service)
                            Text("HTTPS: " + ms(row.elapsed) + " · DNS: " + ms(row.dns))
                            Text("Соединение: " + ms(row.connection) + " · TLS: " + ms(row.tls))
                        }.font(.caption)
                    }
                    LabeledContent("Разброс HTTPS (Cloudflare)", value: ms(audit.variation))
                    Text("Фазы берутся из URLSession, могут отсутствовать из-за кеша или протокола. Время соединения может включать TLS; HTTPS не равен RTT. Это не DNS leak-test и не доказательство DPI.").font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
                Section("Отчёт") {
                    ShareLink(item: audit.report) { Label("Поделиться без секретов", systemImage: "square.and.arrow.up") }.disabled(!audit.completed)
                    Text("IP остаются только в памяти экрана. Отчёт не включает адреса, страну, профили или ключи. UDP/STUN и полноценный DNS leak-test пока не реализованы.").font(.caption)
                }.orbitListRows()
            }.orbitList().orbitPage("ORBIT SPECTRE")
                .alert("Запустить внешний аудит?", isPresented: $consent) {
                    Button("Отмена", role: .cancel) {}
                    Button("Проверить") { if context != nil { request = UUID() } }
                } message: { Text("Два запроса к ipify и три к Cloudflare покажут этим сервисам наблюдаемый IP. При изменении соединения проверка отменяется, но уже отправленные запросы отозвать нельзя. VPN не отключается.") }
                .task(id: request) {
                    guard request != nil, let initial = context else { return }
                    await audit.run(allowed: { context == initial })
                }
                .task(id: scenePhase) {
                    guard scenePhase == .active else { return }
                    while !Task.isCancelled {
                        vpn.refreshTunnelStatus()
                        do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { break }
                    }
                }
                .onChange(of: context) { _, _ in request = nil; audit.invalidate() }
                .onDisappear { request = nil; audit.invalidate() }
        }.preferredColorScheme(.dark)
    }
    private func ms(_ value: Int?) -> String { value.map { String($0) + " мс" } ?? "—" }
}
