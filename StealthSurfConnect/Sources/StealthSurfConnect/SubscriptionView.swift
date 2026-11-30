#if os(iOS) && canImport(SwiftUI)
import SwiftUI
struct SubscriptionView: View {
 let client: Client
 let configs: [VPNConfig]
 @State private var subscriptions: [SubscriptionSummary] = []
 @State private var title = ""
 @State private var selected: [Int] = []
 @State private var busy = false
 @State private var message = ""
 @State private var confirm = false
 var body: some View {
  ZStack {
   OrbitBackdrop()
   ScrollView {
    VStack(alignment: .leading, spacing: 18) {
     Text("Подписки").font(.system(size: 36, weight: .light))
     ForEach(subscriptions) { entry in
      NavigationLink { SubscriptionDetailView(client: client, id: entry.id) } label: {
       HStack { Image(systemName: "square.stack"); VStack(alignment: .leading) { Text(entry.title); Text("Конфигураций: \(entry.items_count)").font(.caption).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "chevron.right") }.padding(16).orbitGlass()
      }.buttonStyle(OrbitConnectTap())
     }
     VStack(alignment: .leading, spacing: 12) {
      Text("Новая подписка").font(.headline)
      TextField("Название", text: $title).padding(12).orbitGlass()
      ForEach(configs, id: \.id) { config in
       Button { if selected.contains(config.id) { selected.removeAll { $0 == config.id } } else { selected.append(config.id) } } label: {
        HStack { Text(config.title ?? "Конфигурация \(config.id)"); Spacer(); Image(systemName: selected.contains(config.id) ? "checkmark.circle.fill" : "circle") }.padding(10)
       }.buttonStyle(OrbitConnectTap())
      }
      Button("Создать") { confirm = true }.disabled(busy || (try? SubscriptionDraft.createPayload(title: title, configIDs: selected)) == nil).padding(12).orbitGlass()
     }.padding(16).orbitGlass().disabled(busy)
     if busy { ProgressView() }; Text(message).font(.footnote).foregroundStyle(.secondary)
    }.padding(20)
   }
  }.preferredColorScheme(.dark).orbitConnectPage("Сборные подписки").task { await refresh() }.refreshable { await refresh() }
  .confirmationDialog("Создать подписку на сервере?", isPresented: $confirm, titleVisibility: .visible) { Button("Создать") { Task { await create() } }; Button("Отмена", role: .cancel) {} }
 }
 @MainActor private func refresh() async { guard !busy else { return }; busy = true; defer { busy = false }; do { subscriptions = try await client.subscriptions(); message = "" } catch { message = "Не удалось загрузить подписки" } }
 @MainActor private func create() async { guard !busy else { return }; busy = true; defer { busy = false }; do { _ = try await client.createSubscription(title: title, configIDs: selected, confirmed: true); title = ""; selected = []; subscriptions = try await client.subscriptions(); message = "Подписка создана" } catch { message = "Не удалось подтвердить результат. Обновите список перед повтором." } }
}
struct SubscriptionDetailView: View {
 @Environment(\.dismiss) private var dismiss
 @State private var newTitle = ""
 @State private var renameConfirm = false
 @State private var deleteConfirm = false
 let client: Client
 let id: Int
 @State private var detail: SubscriptionDetail?
 @State private var items: [SubscriptionDetail.Item] = []
 @State private var busy = false
 @State private var confirm = false
 @State private var message = ""
 var body: some View {
  ZStack { OrbitBackdrop(); ScrollView { VStack(alignment: .leading, spacing: 12) {
   Text(detail?.title ?? "Подписка").font(.largeTitle.weight(.light))
   TextField("Новое название", text: $newTitle).padding(12).orbitGlass().disabled(busy || detail == nil)
   Button("Переименовать") { renameConfirm = true }.disabled(busy || detail == nil || newTitle == detail?.title || (try? SubscriptionDraft.renamePayload(newTitle)) == nil).padding(12).orbitGlass()
   Button("Удалить подписку", role: .destructive) { deleteConfirm = true }.disabled(busy || detail == nil).padding(12).orbitGlass()
   ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
    HStack { Text(item.resolved_title ?? "Конфигурация \(item.item_reference_id)"); Spacer(); Button { items.swapAt(index,index-1) } label: { Image(systemName: "chevron.up") }.disabled(index == 0 || busy); Button { items.swapAt(index,index+1) } label: { Image(systemName: "chevron.down") }.disabled(index == items.count-1 || busy) }.padding(14).orbitGlass()
   }
   Button("Сохранить порядок") { confirm = true }.disabled(busy || detail == nil || items.isEmpty || items.map(\.id) == detail?.items.sorted(by: {$0.position < $1.position}).map(\.id)).padding(12).orbitGlass()
   if busy { ProgressView() }; Text(message).font(.footnote)
  }.padding(20) } }.preferredColorScheme(.dark).orbitConnectPage("Подписка").task { await load() }
  .alert("Переименовать подписку?", isPresented: $renameConfirm) { Button("Сохранить") { Task { await rename() } }; Button("Отмена", role: .cancel) {} }
  .confirmationDialog("Удалить подписку?", isPresented: $deleteConfirm, titleVisibility: .visible) { Button("Удалить", role: .destructive) { Task { await remove() } }; Button("Отмена", role: .cancel) {} } message: { Text("Ссылка подписки может перестать работать.") }
  .confirmationDialog("Изменить порядок на сервере?", isPresented: $confirm) { Button("Сохранить") { Task { await save() } }; Button("Отмена", role: .cancel) {} }
 }
 @MainActor private func rename() async { guard !busy else { return }; busy = true; defer { busy = false }; do { _ = try await client.renameSubscription(id: id, title: newTitle, confirmed: true); let value = try await client.subscription(id: id); detail = value; newTitle = value.title; items = value.items.sorted { $0.position < $1.position }; message = "Название сохранено" } catch { message = "Не удалось подтвердить переименование" } }
 @MainActor private func remove() async { guard !busy else { return }; busy = true; defer { busy = false }; do { try await client.deleteSubscription(id: id, confirmed: true); dismiss() } catch { message = "Не удалось подтвердить удаление. Обновите список." } }
 @MainActor private func load() async { busy = true; defer { busy = false }; do { let value = try await client.subscription(id: id); detail = value; newTitle = value.title; items = value.items.sorted { $0.position < $1.position } } catch { message = "Ошибка загрузки" } }
 @MainActor private func save() async { guard !busy else { return }; busy = true; defer { busy = false }; do { let value = try await client.reorderSubscription(id: id, itemIDs: items.map(\.id), confirmed: true); detail = value; newTitle = value.title; items = value.items.sorted { $0.position < $1.position }; message = "Порядок сохранён" } catch { message = "Не удалось подтвердить сохранение" } }
}
#endif
