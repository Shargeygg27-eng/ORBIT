import Foundation

/// Local, deterministic assessment. No automatic network action or learned model.
enum OrbitIntelligencePolicy {
    enum Phase { case offline, starting, connected, recovering, stopping }
    enum Finding: String, Equatable {
        case offline, transition, stale, failClosed, engine, bridge, path, external, healthy, unverified
        var title: String {
            switch self {
            case .offline: return "VPN отключён"
            case .transition: return "Состояние меняется"
            case .stale: return "Нет свежей телеметрии"
            case .failClosed: return "Трафик блокируется в расширении"
            case .engine: return "Ядро не подтверждает работу"
            case .bridge: return "Сетевой мост не подключён"
            case .path: return "Сетевой путь недоступен"
            case .external: return "Внешний сервис не ответил"
            case .healthy: return "Ядро, мост и внешний ответ подтверждены"
            case .unverified: return "Ядро и мост работают; внешний ответ не проверен"
            }
        }
        var advice: String {
            switch self {
            case .offline: return "Проверьте совместимость выбранного профиля и свежие TCP-замеры перед подключением."
            case .transition: return "Не меняйте настройки, пока подключение, отключение или восстановление не завершится."
            case .stale: return "Обновите состояние расширения. Отсутствие телеметрии не означает отказ VPN."
            case .failClosed: return "Проверьте восстановление и настройки ядра. Не отключайте защиту автоматически."
            case .engine: return "Откройте настройки ядер и проверьте совместимость профиля."
            case .bridge: return "Проверьте статус моста и журнал восстановления. Изменения — только вручную."
            case .path: return "Проверьте доступность Wi-Fi или мобильной сети."
            case .external: return "Возможна проблема сервиса, DNS или маршрута. Запустите SPECTRE вручную для дополнительной проверки."
            case .healthy: return "Не требуется менять настройки. Это не доказательство отсутствия утечек."
            case .unverified: return "Для внешней проверки можно вручную запустить SPECTRE."
            }
        }
    }
    static func assess(phase: Phase, fresh: Bool, failClosed: Bool?, engine: Bool?, bridge: Bool?, path: Bool?, external: Bool?) -> Finding {
        if phase == .offline { return .offline }
        if phase == .starting || phase == .stopping { return .transition }
        guard fresh else { return .stale }
        if failClosed == true { return .failClosed }
        if phase == .recovering { return .transition }
        if engine == false { return .engine }
        if bridge == false { return .bridge }
        if path == false { return .path }
        guard engine == true, bridge == true else { return .stale }
        if external == false { return .external }
        return external == true ? .healthy : .unverified
    }
    enum Trend: String {
        case insufficient = "Недостаточно свежих замеров"
        case stable = "Без заметного ухудшения в выборке"
        case variable = "Большой разброс TCP-задержки"
        case rising = "Последние задержки выросли"
        case failures = "Есть неудачные TCP-проверки"
    }
    static func trend(_ samples: [OrbitProbeSample], network: String?, transportRevision: String?, now: Date = Date()) -> Trend {
        guard let network else { return .insufficient }
        let recent = samples.filter {
            $0.network == network && $0.method == "tcp" && $0.unsupported != true &&
            $0.transportRevision == transportRevision && (0...900).contains(now.timeIntervalSince($0.date))
        }.sorted { $0.date < $1.date }
        guard recent.count >= 3 else { return .insufficient }
        if recent.contains(where: { $0.delay == nil || ($0.delay ?? -1) < 0 }) { return .failures }
        let values = recent.compactMap(\.delay).map(Double.init)
        guard let first = values.first, let last = values.last, let low = values.min(), let high = values.max() else { return .insufficient }
        if last - first >= max(40, first * 0.5) { return .rising }
        if high - low >= max(50, low * 0.75) { return .variable }
        return .stable
    }
}
