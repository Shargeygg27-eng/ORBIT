#if os(iOS) && canImport(SwiftUI) && canImport(Security)
import SwiftUI
public struct StealthSurfConsoleView: View {
 @State private var key = ""
 @State private var client: Client?
 @State private var configs: [VPNConfig] = []
 @State private var message = ""
 @State private var busy = false
 @State private var confirmLogout = false
 private let onConnection: ((ConnectionSnapshot) async throws -> Void)?
 public init(onConnection: ((ConnectionSnapshot) async throws -> Void)? = nil) { self.onConnection = onConnection }
 public var body: some View {
  ZStack {
   OrbitBackdrop()
   ScrollView {
    VStack(alignment: .leading, spacing: 22) {
     HStack { VStack(alignment: .leading, spacing: 6) { Text("ORBIT / CONNECT").font(.caption2.weight(.semibold)).tracking(3).foregroundStyle(.secondary); Text("StealthSurf").font(.system(size: 36, weight: .light)); Text("Управление конфигурациями").font(.subheadline).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "network").font(.system(size: 30, weight: .ultraLight)) }
     VStack(alignment: .leading, spacing: 14) {
      Label(client == nil ? "Авторизация" : "Аккаунт", systemImage: "lock.shield").font(.headline)
      if client == nil { SecureField("API-ключ", text: $key).autocorrectionDisabled().textInputAutocapitalization(.never).padding(12).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14)) }
      Button { Task { await load() } } label: { HStack { Text(client == nil ? "Подключить аккаунт" : "Обновить"); Spacer(); if busy { ProgressView() } else { Image(systemName: "arrow.clockwise") } }.padding(14).orbitGlass() }.buttonStyle(.plain).disabled(busy)
      if client != nil { Button("Отключить аккаунт", role: .destructive) { confirmLogout = true }.disabled(busy) }
      if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
     }.padding(18).orbitGlass()
     if let client { NavigationLink { AccountView(client: client) } label: { HStack { Label("Баланс и трафик", systemImage: "chart.bar"); Spacer(); Image(systemName: "chevron.right") }.padding(16).orbitGlass() }.buttonStyle(.plain) }
     if let client { NavigationLink { SubscriptionView(client: client, configs: configs) } label: { HStack { Label("Сборные подписки", systemImage: "square.stack"); Spacer(); Image(systemName: "chevron.right") }.padding(16).orbitGlass() }.buttonStyle(.plain) }
     HStack { Text("Конфигурации").font(.title2.weight(.medium)); Spacer(); Text("\(configs.count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary) }
     if configs.isEmpty { Text("Здесь появятся ваши конфигурации").font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 12) }
     ForEach(configs,id: \.id) { config in
      NavigationLink { if let client { ConfigEditorView(client: client, config: config, onConnection: onConnection) } } label: {
       HStack(spacing: 14) { Image(systemName: "globe.europe.africa").font(.title2.weight(.light)).frame(width: 42, height: 42).background(.white.opacity(0.06), in: Circle()); VStack(alignment: .leading, spacing: 5) { Text(config.title ?? "Конфигурация \(config.id)").font(.headline); Text("\(config.protocolName) · Локация \(config.location_id)").font(.caption).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary) }.padding(16).orbitGlass()
      }.buttonStyle(.plain)
     }
    }.padding(20)
   }
  }.preferredColorScheme(.dark).navigationTitle("").navigationBarTitleDisplayMode(.inline).alert("Отключить аккаунт?", isPresented: $confirmLogout) { Button("Отмена", role: .cancel) {} ; Button("Отключить", role: .destructive) { logout() } } message: { Text("Ключ будет удалён с устройства. Серверные конфигурации не изменятся.") }.task { if let saved = try? KeyStore.load() { key = saved; await load() } }
 }
 @MainActor private func load() async {
  guard !busy else { return }; busy = true; defer { busy = false }
  do { if let existing = client { configs = try await existing.configs() } else { let c = try Client(key:key); let result = try await c.configs(); try KeyStore.save(key); client = c; configs = result; key = "" }; message = "Аккаунт подключён" }
  catch { message = "Не удалось загрузить конфигурации. Проверьте ключ и сеть." }
 }
 @MainActor private func logout() {
  guard !busy else { return }
  do { try KeyStore.remove(); client = nil; configs = []; key = ""; message = "Аккаунт отключён" } catch { message = "Не удалось удалить ключ из Keychain." }
 }
}
#endif
