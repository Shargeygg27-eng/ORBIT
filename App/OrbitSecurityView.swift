import SwiftUI
import NetworkExtension

struct OrbitSecurityView: View {
    @ObservedObject var store: ServerStore
    @ObservedObject var vpn: VPNController
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("Хранилище") {
                    LabeledContent("Профили AES-GCM", value: store.vaultAvailable ? "Доступно" : "Недоступно")
                    Text("Ключ AES-256 хранится в Keychain устройства. Профили не синхронизируются через iCloud.")
                        .font(.caption).foregroundStyle(.secondary)
                    if !store.vaultAvailable { Button("Повторить открытие") { store.reloadVault() } }
                }
                Section("Активное соединение") {
                    LabeledContent("Статус iOS", value: vpn.label)
                    if (vpn.status == .connected || vpn.status == .reasserting), let info = vpn.tunnelStatus {
                        LabeledContent("Версия Xray", value: info.version ?? "Не определена")
                        LabeledContent("Сетевой мост", value: info.bridge)
                        LabeledContent("Ядро запущено", value: info.engineRunning ? "Да" : "Нет")
                        LabeledContent("Мост подключён", value: info.bridgeConnected ? "Да" : "Нет")
                        LabeledContent("Режим DNS", value: info.dnsMode == "doh" ? "DoH" : "Обычный")
                        LabeledContent("Логи ядра", value: info.quietLogs ? "Отключены" : "Предупреждения")
                        LabeledContent("Правила DIRECT", value: info.hasDirectRules ? "Есть" : "Нет")
                        LabeledContent("MTU", value: String(info.mtu))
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
                }
                Section("Границы проверки") {
                    Text("Запуск ядра не доказывает доступность интернета или отсутствие утечек. DNS, IPv6 и поведение при отключении VPN требуют отдельных испытаний.")
                    Text("Watchdog проверяет состояние ядра и моста каждые 10 секунд. При отказе возможны ограниченные попытки восстановления, если включена эта настройка. Это не системный Kill Switch.")
                }.font(.footnote)
            }.navigationTitle("Security Center")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } } }
                .onAppear { vpn.refreshTunnelStatus() }
        }.preferredColorScheme(.dark)
    }
}
