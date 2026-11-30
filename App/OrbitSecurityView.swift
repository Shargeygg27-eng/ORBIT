import SwiftUI
import NetworkExtension

struct OrbitSecurityView: View {
    @ObservedObject var store: ServerStore
    @ObservedObject var vpn: VPNController
    @Environment(\.dismiss) private var dismiss
    @State private var protection = OrbitNetworkSettings.load().effectiveStrictProtection
    @State private var confirmProtection = false
    @State private var showSpectre = false
    @State private var message = ""
    @StateObject private var audit = OrbitLeakDiagnostics()
    @Environment(\.scenePhase) private var scenePhase
    @State private var integrityResult: Bool?
    @State private var integrityRequest = UUID()
    @State private var auditRequest: UUID?
    private struct AuditContext: Equatable {
        let session: UUID
        let profile: UUID?
        let engine: String?
        let bridge: String
        let recoveries: Int
    }
    private var auditContext: AuditContext? {
        guard scenePhase == .active, vpn.status == .connected, let info = vpn.tunnelStatus,
              OrbitSpectrePolicy.fresh(info.sampledAt), let session = info.sessionIdentity, info.engineRunning, info.bridgeConnected,
              !info.recovering, info.failClosed != true else { return nil }
        return .init(session: session, profile: info.activeProfileID, engine: info.activeEngine, bridge: info.bridge, recoveries: info.recoveryCount)
    }
    private var pollStatus: Bool { scenePhase == .active && [.connected, .reasserting].contains(vpn.status) }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 9) { Image(systemName: "shield.lefthalf.filled").font(.system(size: 38, weight: .ultraLight)).foregroundStyle(Color(red: 0.93, green: 0.23, blue: 0.28)); Text(vpn.label).font(.title3.weight(.light)); Text("Состояние защиты подтверждается отдельной проверкой").font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity).padding(.vertical, 12)
                }.orbitListRows()
                Section("Сетевой аудит") {
                    Button { showSpectre = true } label: { Label("ORBIT SPECTRE", systemImage: "waveform.path.ecg") }
                    Text("Сравнение внешних IP, GeoIP, HTTPS и локальное состояние маршрутов. Только по вашему согласию.").font(.caption)
                }.orbitListRows()
                Section("Хранилище") {
                    LabeledContent("ORBIT SHIELD", value: "Проверка ресурсов при запуске VPN")
                    LabeledContent("Ресурсы приложения", value: integrityResult.map { $0 ? "SHA-256 совпадает" : "Не подтверждены" } ?? "Проверка…")
                    Button("Перепроверить ресурсы") { integrityRequest = UUID() }.disabled(integrityResult == nil)
                    Text("Сравнение с локальным манифестом, не цифровая подпись и не проверка всего исполняемого кода.").font(.caption).foregroundStyle(.secondary)
                    LabeledContent("Профили AES-GCM", value: store.vaultAvailable ? "Доступно" : "Недоступно")
                    Text("Ключ AES-256 хранится в Keychain устройства. Профили не синхронизируются через iCloud.")
                        .font(.caption).foregroundStyle(.secondary)
                    if !store.vaultAvailable { Button("Повторить открытие") { store.reloadVault() } }
                }.orbitListRows()
                Section("Leak Protection / Kill Switch") {
                    Toggle("Строгая защита трафика", isOn: $protection)
                    Button("Сохранить для следующего подключения") {
                        if protection { confirmProtection = true } else { saveProtection() }
                    }
                    if !message.isEmpty { Text(message).font(.caption) }
                    LabeledContent("Политика в профиле iOS", value: vpn.systemStrictConfigured.map { $0 ? "includeAllNetworks" : "Стандартная" } ?? "Не определена")
                    Text("В строгом режиме DIRECT запрещён. При отказе ядра ORBIT удерживает туннель и отбрасывает пакеты, пока расширение живо. После ручного отключения VPN защита прекращается. Системные исключения iOS и служебные подключения остаются.")
                        .font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
                Section("Активное соединение") {
                    LabeledContent("Статус iOS", value: vpn.label)
                    if (vpn.status == .connected || vpn.status == .reasserting), let info = vpn.tunnelStatus {
                        LabeledContent("Активное ядро", value: info.activeEngine ?? "Не определено")
                        LabeledContent("Версия ядра", value: info.version ?? "Не определена")
                        LabeledContent("Smart Routing", value: info.smartRouting == true ? "Включён" : "Выключен")
                        LabeledContent("Сетевой мост", value: info.bridge)
                        LabeledContent("Ядро запущено", value: info.engineRunning ? "Да" : "Нет")
                        LabeledContent("Мост подключён", value: info.bridgeConnected ? "Да" : "Нет")
                        LabeledContent("Режим DNS", value: info.dnsMode == "fake" ? "FakeDNS + DoH" : info.dnsMode == "split" ? "Раздельный DoH" : info.dnsMode == "doh" ? "DoH" : "Обычный")
                        if info.dnsMode == "doh" {
                            LabeledContent("Резервный DoH", value: info.dnsFallbackConfigured.map { $0 ? "Настроен" : "Нет" } ?? "Не определено")
                            LabeledContent("DNS-кеш", value: info.dnsCacheConfigured.map { $0 ? "Включён" : "Выключен" } ?? "Не определён")
                            if let ms = info.dnsTimeoutMs { LabeledContent("Тайм-аут DNS", value: "\(ms) мс") }
                        }
                        LabeledContent("Логи ядра", value: info.quietLogs ? "Отключены" : "Предупреждения")
                        LabeledContent("Правила DIRECT", value: info.hasDirectRules ? "Есть" : "Нет")
                        LabeledContent("MTU", value: String(info.mtu))
                        LabeledContent("IPv4 / IPv6 маршруты", value: info.ipv4DefaultRoute == true && info.ipv6DefaultRoute == true ? "Оба по умолчанию" : "Не подтверждены")
                        LabeledContent("Строгий режим сессии", value: info.strictProtection.map { $0 ? "Включён" : "Выключен" } ?? "Не определён")
                        LabeledContent("Fail Closed", value: info.failClosed.map { $0 ? "Пакеты блокируются" : "Не активен" } ?? "Не определён")
                        LabeledContent("Восстановление", value: info.recovering ? "В процессе" : "Нет")
                        LabeledContent("Попытки за сессию", value: String(info.recoveryCount))
                        if let id = info.activeProfileID { LabeledContent("Активный профиль", value: store.servers.first { $0.id == id }?.name ?? "Недоступен в каталоге") }
                        LabeledContent("Переключений на резерв", value: String(info.failoverCount))
                        LabeledContent("Осталось резервов", value: String(info.remainingAlternatives))
                        LabeledContent("Обновлено", value: info.sampledAt.formatted(date: .omitted, time: .standard))
                    } else {
                        Text(vpn.checkingStatus ? "Запрашиваем состояние расширения…" : "Нет подтверждённых данных активного туннеля.")
                            .foregroundStyle(.secondary)
                    }
                    Button("Обновить состояние") { vpn.refreshTunnelStatus() }
                        .disabled(vpn.checkingStatus || !(vpn.status == .connected || vpn.status == .reasserting))
                }.orbitListRows()
                Section("Проверка IPv4 и IPv6") {
                    LabeledContent("IPv4", value: audit.ipv4)
                    LabeledContent("IPv6", value: audit.ipv6)
                    if let date = audit.checkedAt { LabeledContent("Измерено", value: date.formatted(date: .omitted, time: .standard)) }
                    Button("Проверить внешние адреса") { auditRequest = UUID() }
                        .disabled(audit.running || auditContext == nil)
                    if vpn.tunnelStatus?.hasDirectRules == true { Text("DIRECT включён: внешние сервисы могут увидеть прямой IP. Результат — наблюдение, не доказательство приватности.").font(.caption).foregroundStyle(.secondary) }
                    if auditContext == nil { Text("Нет подтверждённого здорового туннеля. Причина IPC: " + vpn.ipcDetail).font(.caption).foregroundStyle(.secondary) }
                    if audit.running { Button("Отменить проверку") { auditRequest = nil; audit.invalidate() } }
                    Text("Запросы к ipify отправляются только по вашей команде. DNS leak-test и проверка при падении туннеля требуют отдельного стенда.").font(.caption)
                    if !audit.note.isEmpty { Text(audit.note).font(.caption) }
                }.orbitListRows()
                Section("Границы проверки") {
                    Text("Запуск ядра не доказывает доступность интернета или отсутствие утечек. DNS, IPv6 и поведение при отключении VPN требуют отдельных испытаний.")
                    Text("Watchdog проверяет состояние ядра и моста каждые 10 секунд. При отказе возможны ограниченные попытки восстановления, если включена эта настройка. В строгом режиме после исчерпания попыток трафик блокируется в живом расширении.")
                }.orbitListRows().font(.footnote)
            }.orbitList().orbitPage("ORBIT SHIELD")
                .sheet(isPresented: $showSpectre) { OrbitSpectreView(vpn: vpn) }
                .alert("Включить строгую защиту?", isPresented: $confirmProtection) {
                    Button("Отмена", role: .cancel) {}
                    Button("Включить") { saveProtection() }
                } message: { Text("Локальная сеть, AirDrop, уведомления и некоторые сервисы могут перестать работать. Если интернет пропадёт, отключите ORBIT вручную. Не является MDM Always-On VPN.") }

                .task(id: integrityRequest) {
                    integrityResult = nil
                    let result = await Task.detached(priority: .utility) { OrbitAppIntegrity.verify() }.value
                    guard !Task.isCancelled else { return }
                    integrityResult = result
                }
                .task(id: pollStatus) {
                    guard pollStatus else { return }
                    while !Task.isCancelled && pollStatus {
                        vpn.refreshTunnelStatus()
                        do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { break }
                    }
                }
                .task(id: auditRequest) {
                    guard auditRequest != nil, let context = auditContext else { return }
                    await audit.run(connected: { auditContext == context })
                }
                .onChange(of: auditContext) { _, _ in auditRequest = nil; audit.invalidate() }
                .onDisappear { auditRequest = nil; audit.invalidate() }
        }.preferredColorScheme(.dark)
    }
    private func saveProtection() {
        do {
            var current = try OrbitNetworkSettings.loadValidated()
            if protection && current.rules.contains(where: { $0.enabled && $0.target == .direct }) {
                message = "Сначала отключите правила DIRECT в маршрутизации."; return
            }
            current.strictProtection = protection
            UserDefaults.standard.set(try current.encoded(), forKey: OrbitNetworkSettings.storageKey)
            message = "Сохранено. Применится после переподключения."
        } catch { message = "Не удалось сохранить: " + error.localizedDescription }
    }
}
