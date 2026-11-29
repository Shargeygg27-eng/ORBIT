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
                    Picker("DNS", selection: $draft.dns) {
                        ForEach(OrbitNetworkSettings.DNS.allCases) { Text($0.title).tag($0) }
                    }
                    if draft.dns == .custom {
                        TextField("IP-адреса через запятую", text: $draft.customDNS)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    Text("Обычный DNS через прокси. DoH и DoT пока не реализованы.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Туннель") {
                    Stepper("MTU: \(draft.mtu)", value: $draft.mtu, in: 1280...1500, step: 10)
                    Toggle("Sniffing (только маршрутизация)", isOn: $draft.sniffing)
                    Text("Для доменных правил включите Sniffing.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Правила маршрутизации") {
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
