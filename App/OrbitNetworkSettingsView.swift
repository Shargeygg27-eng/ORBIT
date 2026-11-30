import SwiftUI
import NetworkExtension

struct OrbitNetworkSettingsView: View {
    enum Scope { case all, routing, network, connection }
    @ObservedObject var vpn: VPNController
    var scope: Scope = .all
    private var pageTitle: String { switch scope { case .all: return "Сеть и маршрутизация"; case .routing: return "Маршрутизация"; case .network: return "Сеть и системные службы"; case .connection: return "Подключение" } }
    @AppStorage("orbit.geo.auto") private var autoGeo = false
    @State private var draft = OrbitNetworkSettings.load()
    @State private var message = ""
    @State private var confirmDirect = false
    @State private var ruleEditMode: EditMode = .inactive
    @State private var previewHost = ""
    @State private var previewPort = 443
    @State private var previewNetwork = "tcp"
    @State private var previewResult = ""
    private let catalog = OrbitGeoCatalog.load()
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                if scope == .all || scope == .network {
                Section("DNS через VPN") {
                    Picker("Режим", selection: Binding(get: { draft.effectiveDNSMode }, set: { draft.dnsMode = $0; if $0 == .fake { draft.sniffing = true; draft.domainStrategy = .asIs }; if $0 == .split { draft.smartRouting = true } })) {
                        ForEach(OrbitNetworkSettings.DNSMode.allCases.filter { $0 != .split || (!draft.effectiveStrictProtection && ![OrbitNetworkSettings.Engine.ferrum, .singBox, .mihomo].contains(draft.effectiveEngine)) }) { Text($0.title).tag($0) }
                    }
                    Picker("DNS", selection: $draft.dns) {
                        ForEach(OrbitNetworkSettings.DNS.allCases) { Text($0.title).tag($0) }
                    }
                    if draft.dns == .custom {
                        if draft.effectiveDNSMode != .plain {
                            TextField("https://…/dns-query", text: Binding(get: { draft.customDoH ?? "" }, set: { draft.customDoH = $0 }))
                                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        } else {
                            TextField("IP-адреса через запятую", text: $draft.customDNS)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                        }
                    }
                    if draft.effectiveDNSMode == .doh {
                        Picker("Резервный DoH", selection: Binding<OrbitNetworkSettings.DNS?>(get: { draft.dohFallback }, set: { draft.dohFallback = $0 })) {
                            Text("Нет").tag(OrbitNetworkSettings.DNS?.none)
                            ForEach(OrbitNetworkSettings.DNS.allCases.filter { $0 != .custom && $0 != draft.dns }) { item in
                                Text(item.title).tag(Optional(item))
                            }
                        }
                        .onChange(of: draft.dns) { _, value in if draft.dohFallback == value { draft.dohFallback = nil } }
                        Stepper("Тайм-аут: \(draft.effectiveDoHTimeout / 1000) с", value: Binding(get: { draft.effectiveDoHTimeout }, set: { draft.dohTimeoutMs = $0 }), in: 2000...8000, step: 1000)
                        Toggle("DNS-кеш", isOn: Binding(get: { draft.effectiveDoHCache }, set: { draft.dohCacheEnabled = $0 }))
                        Text("Резервный сервер также получает запросы по HTTPS через прокси. Используется последовательно при неудаче основного. Обычный DNS не включается автоматически.").font(.caption).foregroundStyle(.secondary)
                    }
                    if let info = vpn.tunnelStatus, [.connected, .reasserting].contains(vpn.status) {
                        LabeledContent("Активный режим", value: info.dnsMode.uppercased())
                    }
                    if draft.effectiveDNSMode == .split { Text("Российские домены: Яндекс DNS напрямую по HTTPS. Остальные: выбранный DoH через VPN. При ошибке российского DNS нет переключения на другой резолвер. Несовместимо со строгим режимом и Ferrum.").font(.caption).foregroundStyle(.secondary) }
                    else { Text(draft.effectiveDNSMode == .fake ? "Виртуальные IPv4/IPv6 с обратным преобразованием в домены; внутренние запросы используют DoH. Требует Sniffing и AsIs. Несовместимо с DIRECT и IP/GeoIP-правилами в этой версии. После переподключения старые записи DNS могут временно не работать." : draft.effectiveDNSMode == .doh ? "A/AAAA-запросы через HTTPS и прокси. Резервный DoH опционален; отката на обычный DNS нет. Для других типов записей возвращается пустой ответ. Требует испытания на устройстве." : "Обычный DNS через прокси.").font(.caption).foregroundStyle(.secondary) }
                }.orbitListRows()
                }
                if scope == .all || scope == .connection {
                Section("Туннель") {
                    Stepper("Базовый MTU: \(draft.mtu)", value: $draft.mtu, in: 1280...1500, step: 10)
                    Toggle("MTU по типу сети", isOn: Binding(get: { draft.adaptiveMTU ?? false }, set: { draft.adaptiveMTU = $0 }))
                    if draft.adaptiveMTU == true {
                        Stepper("Wi-Fi: \(draft.wifiMTU ?? draft.mtu)", value: Binding(get: { draft.wifiMTU ?? draft.mtu }, set: { draft.wifiMTU = $0 }), in: 1280...1500, step: 10)
                        Stepper("Мобильная сеть: \(draft.cellularMTU ?? draft.mtu)", value: Binding(get: { draft.cellularMTU ?? draft.mtu }, set: { draft.cellularMTU = $0 }), in: 1280...1500, step: 10)
                        Text("Выбирается при подключении. При смене сети активный MTU не меняется до нового сеанса.").font(.caption).foregroundStyle(.secondary)
                    }
                    if let status = vpn.tunnelStatus, [.connected, .reasserting].contains(vpn.status) { LabeledContent("Активный MTU", value: String(status.mtu)) }
                    Toggle("Восстановление соединения", isOn: Binding(get: { draft.effectiveRecovery }, set: { draft.automaticRecovery = $0 }))
                    Text("При смене интерфейса сети или отказе ядра — до трёх попыток восстановления. Это не Kill Switch.").font(.caption).foregroundStyle(.secondary)
                    Toggle("Sniffing (только маршрутизация)", isOn: $draft.sniffing)
                    Text("Для пользовательских доменных правил включите Sniffing. Smart Routing включает его автоматически.").font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
                }
                if scope == .all || scope == .network {
                Section("Конфиденциальность") {
                    Toggle("Отключить логи Xray", isOn: Binding(get: { draft.effectiveQuietLogs }, set: { draft.quietLogs = $0 }))
                    Text("Логи доступа отключены всегда. При выключении этого параметра ядро может записывать предупреждения в системный журнал.").font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
                }
                if scope == .all || scope == .routing {
                Section("Умная маршрутизация") {
                    Toggle("Россия — напрямую", isOn: Binding(get: { draft.smartRouting ?? true }, set: { draft.smartRouting = $0 }))
                        .disabled(draft.effectiveStrictProtection || draft.effectiveDNSMode == .fake)
                    Text(draft.effectiveStrictProtection || draft.effectiveDNSMode == .fake ? "Умная маршрутизация приостановлена: строгий режим или FakeDNS не допускают DIRECT." : "Российские домены и GeoIP RU — напрямую, остальное через VPN. DNS остаётся через прокси. Пользовательские правила имеют приоритет.").font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
                }
                if scope == .all || scope == .routing {
                Section("Обновление GeoIP / GeoSite") {
                    LabeledContent("Активные базы", value: vpn.tunnelStatus?.geodata ?? "Не проверено")
                    if vpn.tunnelStatus?.geoUpdatePending == true { Text("Обновление ожидает переподключения").font(.caption) }
                    Toggle("Автоматически при подключении (раз в сутки)", isOn: $autoGeo)
                        .onChange(of: autoGeo) { _, value in if value { vpn.checkGeoSchedule() } }
                    Button("Обновить базы") { Task { await vpn.updateGeodata() } }.disabled(vpn.status != .connected || vpn.geoUpdating)
                    Button("Вернуть встроенные базы") { Task { await vpn.resetGeodata() } }.disabled(vpn.status != .connected || vpn.geoUpdating)
                    if vpn.geoUpdating { ProgressView() }
                    Text(vpn.geoMessage).font(.caption)
                    Text("Официальные HTTPS-релизы v2fly, SHA-256, применение при переподключении. Обновление доступно при активном VPN; может потребовать десятки МБ. Контрольные суммы не являются цифровой подписью.").font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
                }
                if scope == .all || scope == .routing {
                Section("Симулятор маршрута") {
                    TextField("Домен или IP", text: $previewHost).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Порт", value: $previewPort, format: .number.grouping(.never)).keyboardType(.numberPad)
                    Picker("Транспорт", selection: $previewNetwork) { Text("TCP").tag("tcp"); Text("UDP").tag("udp") }
                    Button("Проверить маршрут") {
                        do { previewResult = try OrbitRoutePreview.preview(host: previewHost, port: previewPort, transport: previewNetwork, settings: draft) }
                        catch { previewResult = "Проверьте адрес, порт и настройки." }
                    }
                    if !previewResult.isEmpty { Text(previewResult).font(.subheadline) }
                    Text("Локальная проверка черновика правил Xray без отправки пакетов. Не заменяет реальный результат ядра; GeoIP, GeoSite и Sniffing могут требовать дополнительной информации.").font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
                Section("Правила маршрутизации") {
                    if scope == .routing { Toggle("Sniffing (маршрутизация)", isOn: $draft.sniffing) }
                    Button(ruleEditMode == .active ? "Завершить изменение порядка" : "Изменить порядок правил") { ruleEditMode = ruleEditMode == .active ? .inactive : .active }
                    Picker("Domain Strategy", selection: Binding(get: { draft.effectiveDomainStrategy }, set: { draft.domainStrategy = $0 })) {
                        ForEach(OrbitNetworkSettings.DomainStrategy.allCases) { Text($0.rawValue).tag($0) }
                    }
                    if let catalog {
                        Text("GeoIP: \(catalog.geoipVersion) • GeoSite: \(catalog.geositeVersion)").font(.caption)
                        Text("Каталог категорий относится к встроенным базам.").font(.caption).foregroundStyle(.secondary)
                        Button("Добавить блокировку рекламы (GeoSite)") {
                            draft.sniffing = true
                            draft.rules.insert(.init(kind: .geosite, value: "CATEGORY-ADS-ALL", target: .block), at: 0)
                        }.disabled(!catalog.geosite.contains("CATEGORY-ADS-ALL") || draft.rules.count >= 100 || draft.rules.contains(where: { $0.kind == .geosite && $0.value.uppercased() == "CATEGORY-ADS-ALL" && $0.target == .block }))
                    }
                    ForEach($draft.rules) { $rule in
                        VStack(alignment: .leading) {
                            Toggle("Правило", isOn: $rule.enabled)
                            Picker("Тип", selection: $rule.kind) {
                                ForEach(OrbitNetworkSettings.Kind.allCases) { Text($0.rawValue.uppercased()).tag($0) }
                            }
                            if rule.kind == .geoip || rule.kind == .geosite {
                                TextField("Код категории", text: $rule.value)
                                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                                let matches = (catalog?.codes(rule.kind) ?? []).filter { rule.value.isEmpty || $0.localizedCaseInsensitiveContains(rule.value) }
                                if !matches.isEmpty {
                                    Menu("Выбрать категорию") {
                                        ForEach(Array(matches.prefix(30)), id: \.self) { code in
                                            Button(code) { rule.value = code }
                                        }
                                    }
                                }
                                Text(catalog?.contains(rule) == true ? "Категория найдена" : "Введите существующий код из базы").font(.caption)
                            } else if rule.kind == .network || rule.kind == .protocolType {
                                Picker("Значение", selection: $rule.value) {
                                    Text("Выберите").tag("")
                                    ForEach(rule.kind == .network ? ["tcp", "udp", "tcp,udp"] : ["http", "tls", "quic"], id: \.self) { Text($0).tag($0) }
                                }
                            } else {
                                TextField("Домен, IP/CIDR или порт", text: $rule.value)
                                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                            }
                            Picker("Действие", selection: $rule.target) {
                                ForEach(OrbitNetworkSettings.Target.allCases) { Text($0.rawValue.uppercased()).tag($0) }
                            }
                        }
                    }.onDelete { draft.rules.remove(atOffsets: $0) }
                     .onMove { draft.rules.move(fromOffsets: $0, toOffset: $1) }
                    Button("Добавить правило") { draft.rules.append(.init()) }
                        .disabled(draft.rules.count >= 100)
                    Text("Первое совпадение определяет маршрут. По умолчанию PROXY. DIRECT отправляет совпавший трафик без прокси.").font(.caption).foregroundStyle(.secondary)
                }.orbitListRows()
                }
                Section {
                    Button("Сохранить") {
                        if draft.rules.contains(where: { $0.enabled && $0.target == .direct }) { confirmDirect = true }
                        else { save() }
                    }
                    if scope == .all { Button("Сбросить настройки", role: .destructive) { draft = .init(); message = "Нажмите «Сохранить» для применения." } }
                    if !message.isEmpty { Text(message).font(.caption) }
                } footer: { Text("Настройки применяются при следующем подключении. Активный VPN не перезапускается автоматически.") }.orbitListRows()
            }
            .onChange(of: draft) { _, _ in previewResult = "" }
            .onChange(of: previewHost) { _, _ in previewResult = "" }
            .onChange(of: previewPort) { _, _ in previewResult = "" }
            .onChange(of: previewNetwork) { _, _ in previewResult = "" }
            .environment(\.editMode, $ruleEditMode)
            .orbitList().orbitPage(pageTitle).onAppear { vpn.refreshTunnelStatus() }

            .alert("Разрешить прямой трафик?", isPresented: $confirmDirect) {
                Button("Отмена", role: .cancel) {}
                Button("Сохранить", role: .destructive) { save() }
            } message: { Text("DIRECT может раскрывать IP-адрес и DNS-запросы для совпавших соединений. Используйте только осознанно.") }
        }.preferredColorScheme(.dark)
    }
    private func save() {
        guard draft.rules.filter({ $0.enabled && ($0.kind == .geoip || $0.kind == .geosite) }).allSatisfy({ catalog?.contains($0) == true }) else { message = "GeoIP/GeoSite: неизвестная категория или база недоступна."; return }
        do { UserDefaults.standard.set(try draft.encoded(), forKey: OrbitNetworkSettings.storageKey); message = "Сохранено. Переподключите VPN." }
        catch { message = error.localizedDescription }
    }
}
