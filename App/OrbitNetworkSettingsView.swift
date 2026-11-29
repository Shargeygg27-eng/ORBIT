import SwiftUI

struct OrbitNetworkSettingsView: View {
    @State private var draft = OrbitNetworkSettings.load()
    @State private var message = ""
    @State private var confirmDirect = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("DNS через VPN") {
                    Picker("Режим", selection: Binding(get: { draft.effectiveDNSMode }, set: { draft.dnsMode = $0 })) {
                        ForEach(OrbitNetworkSettings.DNSMode.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("DNS", selection: $draft.dns) {
                        ForEach(OrbitNetworkSettings.DNS.allCases) { Text($0.title).tag($0) }
                    }
                    if draft.dns == .custom {
                        if draft.effectiveDNSMode == .doh {
                            TextField("https://…/dns-query", text: Binding(get: { draft.customDoH ?? "" }, set: { draft.customDoH = $0 }))
                                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        } else {
                            TextField("IP-адреса через запятую", text: $draft.customDNS)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                        }
                    }
                    Text(draft.effectiveDNSMode == .doh ? "A/AAAA-запросы через HTTPS и прокси, без отката на обычный DNS. Для других типов записей возвращается пустой ответ. Требует испытания на устройстве." : "Обычный DNS через прокси.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Туннель") {
                    Stepper("MTU: \(draft.mtu)", value: $draft.mtu, in: 1280...1500, step: 10)
                    Toggle("Восстановление соединения", isOn: Binding(get: { draft.effectiveRecovery }, set: { draft.automaticRecovery = $0 }))
                    Text("При смене интерфейса сети или отказе ядра — до трёх попыток восстановления. Это не Kill Switch.").font(.caption).foregroundStyle(.secondary)
                    Toggle("Sniffing (только маршрутизация)", isOn: $draft.sniffing)
                    Text("Для доменных правил включите Sniffing.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Конфиденциальность") {
                    Toggle("Отключить логи Xray", isOn: Binding(get: { draft.effectiveQuietLogs }, set: { draft.quietLogs = $0 }))
                    Text("Логи доступа отключены всегда. При выключении этого параметра ядро может записывать предупреждения в системный журнал.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Правила маршрутизации") {
                    Picker("Domain Strategy", selection: Binding(get: { draft.effectiveDomainStrategy }, set: { draft.domainStrategy = $0 })) {
                        ForEach(OrbitNetworkSettings.DomainStrategy.allCases) { Text($0.rawValue).tag($0) }
                    }
                    ForEach($draft.rules) { $rule in
                        VStack(alignment: .leading) {
                            Toggle("Правило", isOn: $rule.enabled)
                            Picker("Тип", selection: $rule.kind) {
                                ForEach(OrbitNetworkSettings.Kind.allCases) { Text($0.rawValue.uppercased()).tag($0) }
                            }
                            TextField("Домен, IP/CIDR или порт", text: $rule.value)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                            Picker("Действие", selection: $rule.target) {
                                ForEach(OrbitNetworkSettings.Target.allCases) { Text($0.rawValue.uppercased()).tag($0) }
                            }
                        }
                    }.onDelete { draft.rules.remove(atOffsets: $0) }
                     .onMove { draft.rules.move(fromOffsets: $0, toOffset: $1) }
                    Button("Добавить правило") { draft.rules.append(.init()) }
                        .disabled(draft.rules.count >= 100)
                    Text("Первое совпадение определяет маршрут. По умолчанию PROXY. DIRECT отправляет совпавший трафик без прокси.").font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    Button("Сохранить") {
                        if draft.rules.contains(where: { $0.enabled && $0.target == .direct }) { confirmDirect = true }
                        else { save() }
                    }
                    Button("Сбросить настройки", role: .destructive) { draft = .init(); message = "Нажмите «Сохранить» для применения." }
                    if !message.isEmpty { Text(message).font(.caption) }
                } footer: { Text("Настройки применяются при следующем подключении. Активный VPN не перезапускается автоматически.") }
            }
            .navigationTitle("Сеть и маршрутизация")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } }; ToolbarItem(placement: .primaryAction) { EditButton() } }
            .alert("Разрешить прямой трафик?", isPresented: $confirmDirect) {
                Button("Отмена", role: .cancel) {}
                Button("Сохранить", role: .destructive) { save() }
            } message: { Text("DIRECT может раскрывать IP-адрес и DNS-запросы для совпавших соединений. Используйте только осознанно.") }
        }.preferredColorScheme(.dark)
    }
    private func save() {
        do { UserDefaults.standard.set(try draft.encoded(), forKey: OrbitNetworkSettings.storageKey); message = "Сохранено. Переподключите VPN." }
        catch { message = error.localizedDescription }
    }
}
