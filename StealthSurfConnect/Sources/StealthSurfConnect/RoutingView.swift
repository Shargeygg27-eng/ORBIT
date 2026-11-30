#if os(iOS) && canImport(SwiftUI)
import SwiftUI
struct RoutingView: View {
 let client: Client
 let config: VPNConfig
 @State private var draft: RoutingDraft?
 @State private var confirm = false
 @State private var busy = false
 @State private var message = ""
 @State private var domains = ""
 @State private var deletion: Int?
 @State private var confirmDelete = false
 var body: some View {
 ZStack { OrbitBackdrop(); ScrollView { VStack(alignment: .leading, spacing: 16) {
 if let d = draft {
 ForEach(Array(d.rules.indices), id: \.self) { i in
 VStack(alignment: .leading) {
 Text("Правило \(i+1)").font(.headline)
 Text((d.rules[i]["domain"] as? [String] ?? []).joined(separator: ", ")).font(.caption)
 Text((d.rules[i]["outboundTag"] ?? d.rules[i]["balancerTag"]) as? String ?? "—")
 Menu("Назначение") {
 ForEach(d.outboundTags, id: \.self) { tag in Button(tag) { change { try $0.setTarget(at: i, tag: tag) } } }
 ForEach(d.balancers.compactMap { $0["tag"] as? String }, id: \.self) { tag in Button("Группа: \(tag)") { change { try $0.setTarget(at: i, tag: tag, balancer: true) } } }
 }
 HStack {
 Button { change { try $0.moveRule(from: i, to: i-1) } } label: { Image(systemName: "arrow.up") }.disabled(i == 0)
 Button { change { try $0.moveRule(from: i, to: i+1) } } label: { Image(systemName: "arrow.down") }.disabled(i == d.rules.count-1)
 Spacer()
 Button { deletion = i; confirmDelete = true } label: { Image(systemName: "trash") }
 }
 }.padding(16).frame(maxWidth: .infinity, alignment: .leading).orbitGlass()
 }
 VStack(alignment: .leading) {
 Text("Новое правило").font(.headline)
 TextField("Домены через запятую", text: $domains).autocorrectionDisabled().textInputAutocapitalization(.never)
 Menu("Добавить с назначением") {
 ForEach(d.outboundTags, id: \.self) { tag in Button(tag) { add(tag: tag, balancer: false) } }
 ForEach(d.balancers.compactMap { $0["tag"] as? String }, id: \.self) { tag in Button("Группа: \(tag)") { add(tag: tag, balancer: true) } }
 }.disabled(domains.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
 Text("Новое правило добавляется в конец. При необходимости переместите его выше.").font(.caption)
 }.padding(16).frame(maxWidth: .infinity, alignment: .leading).orbitGlass()
 ForEach(Array(d.balancers.indices), id: \.self) { i in
 VStack(alignment: .leading) {
 Text(d.balancers[i]["tag"] as? String ?? "Группа").font(.headline)
 Text((d.balancers[i]["strategy"] as? [String: Any])?["type"] as? String ?? "random")
 Menu("Стратегия") { ForEach(["random", "roundRobin", "leastPing", "leastLoad"], id: \.self) { type in Button(type) { change { try $0.setStrategy(at: i, type: type) } } } }
 }.padding(16).frame(maxWidth: .infinity, alignment: .leading).orbitGlass()
 }
 Button("Применить") { confirm = true }.padding(14).orbitGlass()
 }
 if busy { ProgressView() }; Text(message).font(.footnote)
 }.padding(20).disabled(busy) } }.preferredColorScheme(.dark).orbitConnectPage("Маршрутизация")
 .task { await load() }
 .confirmationDialog("Удалить правило из черновика?", isPresented: $confirmDelete) { Button("Удалить", role: .destructive) { if let i = deletion { change { try $0.removeRule(at: i) } }; deletion = nil }; Button("Отмена", role: .cancel) { deletion = nil } }
 .alert("Сохранить правила Xray?", isPresented: $confirm) { Button("Отмена", role: .cancel) {}; Button("Применить", role: .destructive) { Task { await save() } } } message: { Text("Соединение может прерваться. Проверьте конфигурацию после изменения.") }
 }
 private func add(tag: String, balancer: Bool) {
 guard var d = draft else { return }
 do { try d.addDomainRule(domains: domains.components(separatedBy: ","), tag: tag, balancer: balancer); draft = d; domains = "" } catch { message = "Некорректное правило" }
 }
 private func change(_ edit: (inout RoutingDraft) throws -> Void) { guard var d = draft else { return }; do { try edit(&d); draft = d } catch { message = "Некорректное изменение" } }
 @MainActor private func load() async { busy = true; defer { busy = false }; do { guard let raw = try await client.configs().first(where: { $0.id == config.id })?.xray_config else { throw APIError.invalidSettings }; draft = try RoutingDraft(json: raw) } catch { message = "Полная конфигурация Xray недоступна" } }
 @MainActor private func save() async { guard let draft else { return }; busy = true; defer { busy = false }; do { _ = try await client.updateXray(id: config.id, json: draft.json(), confirmed: true); message = "Изменения приняты"; self.draft = nil; await load() } catch { message = "Результат не подтверждён. Откройте редактор заново."; self.draft = nil } }
}
#endif
