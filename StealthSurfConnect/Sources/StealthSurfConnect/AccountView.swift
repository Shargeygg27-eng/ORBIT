#if os(iOS) && canImport(SwiftUI)
import SwiftUI
struct AccountView: View {
 let client: Client
 @State private var balance: AccountBalance?
 @State private var spend: MonthlySpend?
 @State private var traffic: AccountTraffic?
 @State private var days = 7
 @State private var busy = false
 @State private var hasError = false
 var body: some View {
  ZStack { OrbitBackdrop(); ScrollView { VStack(alignment: .leading, spacing: 18) {
   Text("Аккаунт").font(.largeTitle.weight(.light))
   if let balance { VStack(alignment: .leading) { Text("Баланс").foregroundStyle(.secondary); Text("\(balance.balance.formatted()) ₽").font(.largeTitle); Text("Реферальный: \(balance.referral_balance.formatted()) ₽") }.frame(maxWidth: .infinity, alignment: .leading).padding(18).orbitGlass() }
   if let spend { Text("Расходы за 30 дней: \(spend.total.formatted()) \(spend.currency)").frame(maxWidth: .infinity, alignment: .leading).padding(18).orbitGlass() }
   Picker("Период", selection: $days) { Text("7 дней").tag(7); Text("30 дней").tag(30) }.pickerStyle(.segmented).disabled(busy)
   if let traffic { VStack(alignment: .leading) { Text("Трафик за \(days) дней"); Text("\(traffic.total_bytes) Б").font(.title2.monospacedDigit()); if !traffic.complete { Text("Данные неполные").foregroundStyle(.secondary) }; if let start = traffic.accounted_from { Text("Учёт с \(Date(timeIntervalSince1970: Double(start)).formatted())").font(.caption) } }.frame(maxWidth: .infinity, alignment: .leading).padding(18).orbitGlass() }
   if hasError { Text("Часть данных недоступна. Попробуйте обновить.").foregroundStyle(.secondary) }
   Button { Task { await load() } } label: { Label("Обновить", systemImage: "arrow.clockwise").padding(14).orbitGlass() }.buttonStyle(OrbitConnectTap()).disabled(busy)
   if busy { ProgressView() }
  }.padding(20) } }.preferredColorScheme(.dark).orbitConnectPage("Баланс и трафик").task(id: days) { await load() }
 }
 @MainActor private func load() async {
  guard !busy else { return }; busy = true; defer { busy = false }
  hasError = false; balance = nil; spend = nil; traffic = nil
  let now = Int(Date().timeIntervalSince1970)
  do { balance = try await client.accountBalance() } catch { hasError = true }
  do { spend = try await client.monthlySpend() } catch { hasError = true }
  do { traffic = try await client.accountTraffic(from: now-days*86400, to: now) } catch { hasError = true }
 }
}
#endif
