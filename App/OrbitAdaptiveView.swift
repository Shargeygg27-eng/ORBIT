import SwiftUI
import NetworkExtension

struct OrbitAdaptiveView: View {
    enum Scope { case all, auto, network }
    @ObservedObject var store: ServerStore
    @ObservedObject var vpn: VPNController
    @ObservedObject var adaptive: OrbitAdaptive
    var scope: Scope = .all
    @AppStorage("orbit.adaptive.mode") private var mode = OrbitAdaptiveRank.Mode.stability.rawValue
    @AppStorage("orbit.adaptive.autoSelect") private var autoSelect = false
    @AppStorage("orbit.adaptive.failover") private var failover = false
    @AppStorage("orbit.network.memory") private var rememberNetwork = true
    @State private var memoryMessage = ""
    @State private var confirmClearMemory = false
    @Environment(\.dismiss) private var dismiss
    private var selectedMode: OrbitAdaptiveRank.Mode { .init(rawValue: mode) ?? .stability }
    private var offline: Bool { [.invalid, .disconnected].contains(vpn.status) }
    var body: some View {
        NavigationStack {
            List {
                if scope != .network {
                Section("Подбор") {
                    Picker("Приоритет", selection: $mode) {
                        ForEach(OrbitAdaptiveRank.Mode.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    Toggle("Автоподбор при подключении", isOn: $autoSelect)
                    Toggle("Резервные серверы", isOn: $failover)
                    Text("До двух свежих проверенных альтернатив. Используются при неудачном восстановлении ядра, если включено восстановление в настройках сети. Не выявляет все отказы удалённого сервера.").font(.caption)
                    LabeledContent("Тип сети", value: adaptive.networkKind ?? "Не определён")
                    Text("Использует успешные TCP-проверки не старше 15 минут и совместимость с выбранным ядром. Стабильность учитывает разброс задержки и отказы. Если подходящих результатов нет, остаётся выбранный вручную сервер.").font(.caption)
                    if let kind = adaptive.networkKind, let best = store.recommended(mode: selectedMode, network: kind) {
                        LabeledContent("Рекомендация", value: best.name)
                        Button("Выбрать рекомендованный") { store.selected = best.id }
                            .disabled(!offline || adaptive.busy)
                    } else { Text("Нет свежих успешных проверок.").foregroundStyle(.secondary) }
                }.orbitListRows()
                }
                if scope == .network {
                    Section("Текущая сеть") {
                        LabeledContent("Тип сети", value: adaptive.networkKind ?? "Не определён")
                        if let kind = adaptive.networkKind, let best = store.recommended(mode: selectedMode, network: kind) {
                            LabeledContent("Рекомендация", value: best.name)
                            Button("Выбрать рекомендованный") { store.selected = best.id }.disabled(!offline || adaptive.busy)
                        } else { Text("Нет свежих успешных проверок.").foregroundStyle(.secondary) }
                    }.orbitListRows()
                }
                if scope != .auto {
                    Section("Network Memory") {
                        Toggle("Запоминать работу туннеля", isOn: $rememberNetwork)
                        Text("Локальные наблюдения после 60 секунд работы ядра и моста. Хранятся в зашифрованном каталоге до 30 дней; это не подтверждение доступности интернета. В режиме стабильности свежий TCP-пинг имеет приоритет.").font(.caption).foregroundStyle(.secondary)
                        if let profile = store.servers.first(where: { $0.id == store.selected }),
                           let kind = adaptive.networkKind,
                           let last = OrbitNetworkObservation.recent(profile.networkObservations ?? []).last(where: { $0.network == kind }) {
                            LabeledContent("Последнее наблюдение", value: last.date.formatted(date: .abbreviated, time: .shortened))
                            LabeledContent("Ядро", value: last.engine)
                            LabeledContent("Мост", value: last.bridge)
                            LabeledContent("MTU", value: String(last.mtu))
                        } else { Text("Нет наблюдений для выбранного сервера и типа сети.").font(.caption) }
                        Button("Очистить историю", role: .destructive) { confirmClearMemory = true }
                        if !memoryMessage.isEmpty { Text(memoryMessage).font(.caption) }
                    }.orbitListRows()
                Section("TCP-пинг серверов") {
                    Text("При отключённом ORBIT измеряется время TCP-подключения к адресу и порту сервера, включая DNS при необходимости. До трёх проверок одновременно, в режиме экономии или при нагреве — одна. UDP-only профили не проверяются. TCP не подтверждает авторизацию прокси или доступность интернета.").font(.caption)
                    if adaptive.busy {
                        ProgressView(value: Double(adaptive.completed), total: Double(max(1, adaptive.total)))
                        Text("\(adaptive.completed) из \(adaptive.total)")
                        Button("Остановить") { adaptive.cancel() }
                    } else {
                        Button("Проверить серверы") { adaptive.scan(store: store, vpn: vpn) }
                            .disabled(!offline || !store.vaultAvailable || store.servers.isEmpty)
                    }
                    if !adaptive.message.isEmpty { Text(adaptive.message).font(.caption) }
                }.orbitListRows()
                }
                if scope != .auto {
                Section("Серверы") {
                    ForEach(store.servers) { server in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(server.name).lineLimit(1)
                            Text(server.stealthSurfConfigID == nil ? "Импорт" : "StealthSurf").font(.caption)
                            if let sample = server.latestTCPProbe {
                                Text(sample.unsupported == true ? "TCP не поддерживается" : (sample.delay.map { "\($0) мс TCP" } ?? "Нет TCP-ответа"))
                                Text(sample.date.formatted(date: .omitted, time: .shortened)).font(.caption2)
                            } else { Text("Не проверялся").font(.caption) }
                        }
                    }
                }.orbitListRows()
                }
            }.orbitList().orbitPage(scope == .auto ? "Авторежим" : scope == .network ? "Автовыбор по сети" : "ORBIT Adaptive")
                .alert("Очистить Network Memory?", isPresented: $confirmClearMemory) {
                    Button("Отмена", role: .cancel) {}
                    Button("Очистить", role: .destructive) {
                        do { try store.clearNetworkMemory(); memoryMessage = "История очищена." }
                        catch { memoryMessage = "Не удалось очистить историю." }
                    }
                } message: { Text("Профили, подписки и TCP-проверки останутся.") }

        }.preferredColorScheme(.dark)
    }
}
