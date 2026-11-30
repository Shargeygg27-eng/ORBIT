import SwiftUI
import NetworkExtension

struct OrbitIntelligenceHealthView: View {
    @ObservedObject var store: ServerStore
    @ObservedObject var vpn: VPNController
    @ObservedObject var metrics: NetworkMetrics
    @ObservedObject var adaptive: OrbitAdaptive
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSpectre = false
    @State private var showEngine = false
    @State private var now = Date()
    private var phase: OrbitIntelligencePolicy.Phase {
        switch vpn.status {
        case .connected: return .connected
        case .connecting: return .starting
        case .reasserting: return .recovering
        case .disconnecting: return .stopping
        default: return .offline
        }
    }
    private var status: OrbitTunnelStatus? {
        guard phase == .connected || phase == .recovering, let info = vpn.tunnelStatus,
              OrbitSpectrePolicy.fresh(info.sampledAt, now: max(now, Date())) else { return nil }
        return info
    }
    private var dashboard: OrbitDashboardTelemetry? {
        guard let info = status, let session = info.sessionIdentity, let sample = vpn.dashboardTelemetry,
              sample.session == session, sample.profileID == info.activeProfileID,
              OrbitSpectrePolicy.fresh(sample.sampledAt, now: max(now, Date())) else { return nil }
        return sample
    }
    private var external: Bool? {
        guard let info = status, let started = info.startedAt, let date = metrics.exitCheckedAt,
              (0...120).contains(max(now, Date()).timeIntervalSince(date)), date >= started,
              !info.recovering, info.failoverCount == 0,
              info.lastRecovery.map({ date >= $0 }) ?? true else { return nil }
        return metrics.exitReachable
    }
    private var finding: OrbitIntelligencePolicy.Finding {
        let info = status
        return OrbitIntelligencePolicy.assess(phase: phase, fresh: info != nil,
            failClosed: info?.failClosed, engine: info?.engineRunning, bridge: info?.bridgeConnected,
            path: dashboard?.pathAvailable, external: external)
    }
    private var profile: OrbitServer? {
        let id = (phase == .connected || phase == .recovering) ? status?.activeProfileID : store.selected
        return store.servers.first { $0.id == id }
    }
    private var trend: OrbitIntelligencePolicy.Trend {
        let revision = OrbitNetworkSettings.load().effectiveTransport.revision
        guard phase == .offline else { return .insufficient }
        return OrbitIntelligencePolicy.trend(profile?.probeSamples ?? [], network: adaptive.networkKind, transportRevision: revision, now: max(now, Date()))
    }
    private func timing(_ value: Int?) -> String { value.map { String($0) + " мс" } ?? "—" }
    private var memory: String {
        guard let sample = dashboard, let bytes = sample.memoryBytes else { return "Не подтверждена" }
        return String(format: "%.1f МБ", Double(bytes) / 1_000_000)
    }
    private var report: String {
        var lines = ["ORBIT Intelligence 3.0", finding.title, finding.advice]
        lines.append("Память: " + memory)
        lines.append("Запуск: " + timing(status?.startupMilliseconds))
        lines.append("TCP: " + timing(dashboard?.tcpMilliseconds))
        lines.append("Результат не доказывает отсутствие утечек.")
        return lines.joined(separator: "\n")
    }
    var body: some View {
        NavigationStack {
            List {
                Section("Живой анализ") {
                    Text(finding.title).font(.headline)
                    Text(finding.advice).font(.subheadline)
                    LabeledContent("Уровень данных", value: status == nil ? "Без свежего статуса расширения" : "Свежая телеметрия")
                    Button("Обновить состояние") {
                        vpn.refreshTunnelStatus()
                        vpn.refreshDashboardTelemetry()
                    }.disabled(phase != .connected && phase != .recovering)
                }.orbitListRows()
                Section("Connection Autopsy") {
                    LabeledContent("Память расширения", value: memory)
                    LabeledContent("Запуск туннеля", value: timing(status?.startupMilliseconds))
                    LabeledContent("Запуск ядра", value: timing(status?.engineStartupMilliseconds))
                    LabeledContent("Запуск моста", value: timing(status?.bridgeStartupMilliseconds))
                    LabeledContent("TCP-пинг", value: timing(dashboard?.tcpMilliseconds))
                    LabeledContent("Восстановления", value: status.map { String($0.recoveryCount) } ?? "—")
                    if let reason = dashboard?.recoveryReason { Text(reason).font(.caption) }
                }.orbitListRows()
                Section("Predictive Connection · история TCP") {
                    Text(trend.rawValue)
                    Text("Оценка последних замеров выбранного профиля в текущем типе сети при отключённом VPN. Это не прогноз скорости, не нейросеть и не гарантия будущего соединения.").font(.caption)
                    Button("Проверить серверы") { adaptive.scan(store: store, vpn: vpn) }
                        .disabled(phase != .offline || adaptive.busy || !store.vaultAvailable || store.servers.isEmpty)
                    if adaptive.busy {
                        ProgressView(value: Double(adaptive.completed), total: Double(max(1, adaptive.total)))
                        Button("Остановить") { adaptive.cancel() }
                    }
                    if !adaptive.message.isEmpty { Text(adaptive.message).font(.caption) }
                }.orbitListRows()
                Section("Рекомендации") {
                    Button("Открыть настройки ядер") { showEngine = true }
                    Button("Открыть аудит SPECTRE") { showSpectre = true }
                    ShareLink(item: report) { Label("Поделиться сводкой", systemImage: "square.and.arrow.up") }
                    Text("Анализ локальный. Настройки, маршруты и VPN не изменяются автоматически. Внешний аудит требует отдельного согласия.").font(.caption)
                }.orbitListRows()
            }.orbitList().orbitPage("Intelligence 3.0")
                .fullScreenCover(isPresented: $showSpectre) { OrbitSpectreView(vpn: vpn) }
                .fullScreenCover(isPresented: $showEngine) { OrbitEngineView(vpn: vpn, profile: profile?.link) }
                .task(id: scenePhase) {
                    guard scenePhase == .active else { return }
                    while !Task.isCancelled {
                        now = Date()
                        if phase == .connected || phase == .recovering {
                            vpn.refreshTunnelStatus()
                            vpn.refreshDashboardTelemetry()
                        }
                        do { try await Task.sleep(nanoseconds: 5_000_000_000) } catch { break }
                    }
                }
        }.preferredColorScheme(.dark)
    }
}
