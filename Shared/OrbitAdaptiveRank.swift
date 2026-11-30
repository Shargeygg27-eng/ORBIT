import Foundation

struct OrbitProbeSample: Codable, Hashable {
    let date: Date
    let delay: Int?
    var network: String? = nil
    var transportRevision: String? = nil
    var method: String? = nil
    var unsupported: Bool? = nil
}

enum OrbitAdaptiveRank {
    enum Mode: String, CaseIterable, Identifiable {
        case speed, stability
        var id: String { rawValue }
        var title: String { self == .speed ? "Скорость" : "Стабильность" }
    }
    static func parallelism(constrained: Bool) -> Int { constrained ? 1 : 3 }
    static func score(_ samples: [OrbitProbeSample], mode: Mode, now: Date = Date(), network: String? = nil, transportRevision: String? = nil, method: String? = nil) -> Double? {
        let recent = samples.filter {  $0.method == method && $0.unsupported != true && $0.transportRevision == transportRevision && (network == nil || $0.network == network) && now.timeIntervalSince($0.date) >= 0 && now.timeIntervalSince($0.date) <= 900 }
        guard let last = recent.enumerated().max(by: { a, b in
            a.element.date == b.element.date ? a.offset < b.offset : a.element.date < b.element.date
        })?.element, let delay = last.delay, delay >= 0 else { return nil }
        let valid = recent.compactMap(\.delay).filter { $0 >= 0 }
        guard !valid.isEmpty else { return nil }
        if mode == .speed { return Double(delay) }
        let values = valid.map(Double.init).sorted()
        let median = values[values.count / 2]
        let spread = (values.last ?? median) - (values.first ?? median)
        let ratio = Double(valid.count) / Double(recent.count)
        return median + spread * 0.5 + (1 - ratio) * 2000 + Double(5 - min(5, recent.count)) * 30
    }
}
