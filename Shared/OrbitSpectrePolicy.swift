import Foundation

/// Observations, not a certificate of anonymity or a DPI verdict.
enum OrbitSpectrePolicy {
    enum Comparison: String {
        case match, mismatch, unavailable, differentFamilies
        var label: String {
            switch self {
            case .match: return "Совпадают"
            case .mismatch: return "Различаются — причина не установлена"
            case .unavailable: return "Недостаточно данных"
            case .differentFamilies: return "Разные семейства IP"
            }
        }
    }
    static func compare(_ first: [UInt8]?, _ second: [UInt8]?) -> Comparison {
        guard let first, let second, [4, 16].contains(first.count), [4, 16].contains(second.count) else { return .unavailable }
        guard first.count == second.count else { return .differentFamilies }
        return first == second ? .match : .mismatch
    }
    static func spread(_ samples: [Int]) -> Int? {
        let values = samples.filter { $0 >= 0 }
        guard values.count >= 2, let low = values.min(), let high = values.max() else { return nil }
        return high - low
    }
    static func fresh(_ date: Date, now: Date = Date()) -> Bool {
        let age = now.timeIntervalSince(date)
        return age >= 0 && age <= 20
    }
    static func verdict(successes: Int, total: Int, comparison: Comparison) -> String {
        guard total > 0 else { return "Не проверено" }
        if successes == 0 { return "Нет подтверждённых внешних ответов" }
        if comparison == .mismatch { return "Различие адресов требует анализа" }
        if successes < total { return "Часть проверок не подтверждена" }
        return "Ответы получены; отсутствие утечек не доказано"
    }
}
