#if os(iOS) && canImport(SwiftUI) && canImport(Security)
import SwiftUI
public struct StealthSurfConsoleView: View {
 @State private var key = ""
 @State private var client: Client?
 @State private var configs: [VPNConfig] = []
 @State private var message = ""
 @State private var busy = false
 @State private var confirmLogout = false
 @State private var balance: AccountBalance?
 @State private var traffic: AccountTraffic?
 @State private var openInitial = false
 @State private var didOpenInitial = false
 @State private var lastSync: Date?
 @State private var privacy = false
 private let initialConfigID: Int?
 private let onSync: (([ConnectionSnapshot]) async throws -> Int)?
 private let onConnection: ((ConnectionSnapshot) async throws -> Void)?
 public init(initialConfigID: Int? = nil, onSync: (([ConnectionSnapshot]) async throws -> Int)? = nil, onConnection: ((ConnectionSnapshot) async throws -> Void)? = nil) { self.initialConfigID = initialConfigID; self.onSync = onSync; self.onConnection = onConnection }
 public var body: some View {
  ZStack {
   OrbitBackdrop()
   ScrollView {
    VStack(alignment: .leading, spacing: 22) {
     HStack { VStack(alignment: .leading, spacing: 6) { Text("ORBIT / CONNECT").font(.caption2.weight(.semibold)).tracking(3).foregroundStyle(.secondary); Text("StealthSurf").font(.system(size: 29, weight: .light)); Text(client == nil ? "Безопасное подключение API" : "Ваш персональный кабинет").font(.subheadline).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "network").font(.system(size: 30, weight: .ultraLight)) }
     if client != nil {
      VStack(alignment: .leading, spacing: 10) {
       Label("Баланс", systemImage: "wallet.bifold").font(.caption).foregroundStyle(.secondary)
       Text(privacy ? "••••" : (balance.map { $0.balance.formatted() + " ₽" } ?? "—")).font(.system(size: 34, weight: .light)).monospacedDigit()
       HStack { Text("StealthSurf").font(.caption2).tracking(3); Spacer(); Button { privacy.toggle() } label: { Image(systemName: privacy ? "eye.slash" : "eye").frame(width: 44, height: 44) }.accessibilityLabel(privacy ? "Показать баланс" : "Скрыть баланс") }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(20).orbitGlass()
      HStack {
       VStack(alignment: .leading, spacing: 6) {
        Text("Трафик · 30 дней").font(.caption).foregroundStyle(.secondary)
        Text(traffic.flatMap { Int64($0.total_bytes) }.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "—").font(.title3.monospacedDigit())
        if traffic?.complete == false { Text("Неполные данные").font(.caption2) }
       }.frame(maxWidth: .infinity, alignment: .leading).padding(16).orbitGlass()
       VStack(alignment: .leading, spacing: 6) {
        Text("Конфигурации").font(.caption).foregroundStyle(.secondary)
        Text("\(configs.count)").font(.title3.monospacedDigit())
       }.frame(maxWidth: .infinity, alignment: .leading).padding(16).orbitGlass()
      }
     }
     VStack(alignment: .leading, spacing: 14) {
      Label(client == nil ? "Авторизация" : "Аккаунт", systemImage: "lock.shield").font(.headline)
      if client == nil { Text("Введите ключ API из личного кабинета. ORBIT сохранит его в Keychain и загрузит доступные профили без автоматического подключения.").font(.subheadline).foregroundStyle(.secondary); SecureField("API-ключ", text: $key).autocorrectionDisabled().textInputAutocapitalization(.never).padding(12).orbitGlass() }
      Button { Task { await load() } } label: { HStack { Text(client == nil ? "Подключить аккаунт" : "Обновить"); Spacer(); if busy { ProgressView() } else { Image(systemName: "arrow.clockwise") } }.padding(14).orbitGlass() }.buttonStyle(OrbitConnectTap()).disabled(busy)
      if client != nil { DisclosureGroup("Доступ к API") { Button("Отключить аккаунт", role: .destructive) { confirmLogout = true }.disabled(busy) }.font(.subheadline) }
      if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }; if let lastSync { Label("Синхронизация: " + lastSync.formatted(date: .omitted, time: .shortened), systemImage: "checkmark.circle").font(.caption).foregroundStyle(.secondary) }
     }.padding(18).orbitGlass()
     if let client { NavigationLink { AccountView(client: client) } label: { HStack { Label("Баланс и трафик", systemImage: "chart.bar"); Spacer(); Image(systemName: "chevron.right") }.padding(16).orbitGlass() }.buttonStyle(OrbitConnectTap()) }
     if let client { NavigationLink { SubscriptionView(client: client, configs: configs) } label: { HStack { Label("Сборные подписки", systemImage: "square.stack"); Spacer(); Image(systemName: "chevron.right") }.padding(16).orbitGlass() }.buttonStyle(OrbitConnectTap()) }
     HStack { Text("Конфигурации").font(.title2.weight(.medium)); Spacer(); Text("\(configs.count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary) }
     if configs.isEmpty { Text("Здесь появятся ваши конфигурации").font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 12) }
     ForEach(configs,id: \.id) { config in
      NavigationLink { if let client { ConfigEditorView(client: client, config: config, onConnection: onConnection) } } label: {
       HStack(spacing: 14) { Image(systemName: "globe.europe.africa").font(.title2.weight(.light)).frame(width: 42, height: 42).background(.white.opacity(0.06), in: Circle()); VStack(alignment: .leading, spacing: 5) { Text(config.title ?? "Конфигурация \(config.id)").font(.headline); Text("\(config.protocolName) · Локация \(config.location_id)").font(.caption).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary) }.padding(16).orbitGlass()
      }.buttonStyle(OrbitConnectTap())
     }
    }.padding(20)
   }.refreshable { if client != nil { await load() } }
  }.preferredColorScheme(.dark).orbitConnectPage("StealthSurf").alert("Отключить аккаунт?", isPresented: $confirmLogout) { Button("Отмена", role: .cancel) {} ; Button("Отключить", role: .destructive) { logout() } } message: { Text("Ключ будет удалён с устройства. Серверные конфигурации не изменятся.") }.navigationDestination(isPresented: $openInitial) { if let client, let config = configs.first(where: { $0.id == initialConfigID }) { ConfigEditorView(client: client, config: config, onConnection: onConnection) } }.task { if let saved = try? KeyStore.load() { key = saved; await load() } }
 }
 @MainActor private func load() async {
  guard !busy else { return }; busy = true; defer { busy = false }
  do { if let existing = client { configs = try await existing.configs() } else { let c = try Client(key:key); let result = try await c.configs(); try KeyStore.save(key); client = c; configs = result; key = "" }; message = "Аккаунт подключён"; if let onSync { let snapshots = configs.compactMap { config in try? ConnectionSync.snapshot(id: config.id, configs: [config]) }; do { let imported = try await onSync(snapshots); lastSync = Date(); message = "Синхронизировано: \(imported) из \(configs.count). " + (imported < configs.count ? "Некоторые профили не поддерживаются или не содержат ссылки." : "Все доступные профили сохранены.") } catch { message = "Аккаунт подключён. Не удалось сохранить профили в ORBIT." } }; if !didOpenInitial, let initialConfigID, configs.contains(where: { $0.id == initialConfigID }) { didOpenInitial = true; openInitial = true }; if let c = client { balance = try? await c.accountBalance(); let now = Int(Date().timeIntervalSince1970); traffic = try? await c.accountTraffic(from: now-30*86400, to: now) } }
  catch { message = "Не удалось загрузить конфигурации. Проверьте ключ и сеть." }
 }
 @MainActor private func logout() {
  guard !busy else { return }
  do { try KeyStore.remove(); client = nil; configs = []; balance = nil; traffic = nil; lastSync = nil; key = ""; message = "Аккаунт отключён" } catch { message = "Не удалось удалить ключ из Keychain." }
 }
}
#endif
