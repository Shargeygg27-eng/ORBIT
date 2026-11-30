import Foundation
import Darwin

// Only country-coded entries from the bundled v2fly GeoIP protobuf are used.
// Never infer the exit country from a server name or declared map location.
enum OrbitExitGeo {
    static func addressBytes(_ address: String) -> [UInt8]? {
        var v4 = in_addr(), v6 = in6_addr()
        if inet_pton(AF_INET, address, &v4) == 1 { return withUnsafeBytes(of: &v4) { Array($0) } }
        if inet_pton(AF_INET6, address, &v6) == 1 { return withUnsafeBytes(of: &v6) { Array($0) } }
        return nil
    }
    static func flag(_ code: String?) -> String? {
        guard let code, Locale.isoRegionCodes.contains(code), code.utf8.count == 2,
              code.utf8.allSatisfy({ (65...90).contains($0) }) else { return nil }
        return code.utf8.compactMap { UnicodeScalar(UInt32($0) + 127397) }.map(String.init).joined()
    }
    static func country(_ address: String) -> String? {
        guard let ip = addressBytes(address), let url = Bundle.main.url(forResource: "geoip", withExtension: "dat"),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count <= 64 * 1024 * 1024 else { return nil }
        return country(ip: ip, data: data)
    }
    static func country(ip: [UInt8], data: Data) -> String? {
        var best: (String, Int)?
        var ambiguous = false
        var root = Reader(data: data, position: 0, end: data.count)
        while let field = root.next() {
            guard field.number == 1, let range = field.bytes else { continue }
            var entry = Reader(data: data, position: range.lowerBound, end: range.upperBound)
            var code: String?
            var ranges = [Range<Int>]()
            var reversed = false
            while let f = entry.next() {
                if f.number == 1, let r = f.bytes { code = String(data: data[r], encoding: .utf8)?.uppercased() }
                if f.number == 2, let r = f.bytes { ranges.append(r) }
                if f.number == 3, f.value == 1 { reversed = true }
            }
            guard !reversed, let code, flag(code) != nil else { continue }
            for range in ranges {
                var cidr = Reader(data: data, position: range.lowerBound, end: range.upperBound)
                var network: [UInt8]?, prefix = 0
                while let f = cidr.next() {
                    if f.number == 1, let r = f.bytes, r.count == ip.count { network = Array(data[r]) }
                    if f.number == 2, let n = f.value, n <= 128 { prefix = Int(n) }
                }
                guard let network, prefix > 0, prefix <= ip.count * 8 else { continue }
                let whole = prefix / 8, rem = prefix % 8
                guard ip.prefix(whole).elementsEqual(network.prefix(whole)) else { continue }
                if rem != 0 {
                    let mask = UInt8(truncatingIfNeeded: 0xff << (8 - rem))
                    guard ip[whole] & mask == network[whole] & mask else { continue }
                }
                if best == nil || prefix > best!.1 { best = (code, prefix); ambiguous = false }
                else if prefix == best!.1 && best!.0 != code { ambiguous = true }
            }
        }
        return ambiguous ? nil : best?.0
    }

    private struct Field { let number: Int; var bytes: Range<Int>? = nil; var value: UInt64? = nil }
    private struct Reader {
        let data: Data
        var position: Int
        let end: Int
        mutating func varint() -> UInt64? {
            var n: UInt64 = 0
            for shift in stride(from: 0, to: 64, by: 7) {
                guard position < end else { return nil }
                let b = data[position]; position += 1
                if shift == 63 && b > 1 { return nil }
                n |= UInt64(b & 127) << shift
                if b < 128 { return n }
            }
            return nil
        }
        mutating func next() -> Field? {
            guard let tag = varint(), tag > 0, tag >> 3 <= UInt64(Int.max) else { position = end; return nil }
            let number = Int(tag >> 3)
            switch tag & 7 {
            case 0:
                guard let value = varint() else { position = end; return nil }
                return Field(number: number, value: value)
            case 2:
                guard let length = varint(), length <= UInt64(end - position) else { position = end; return nil }
                let start = position; position += Int(length)
                return Field(number: number, bytes: start..<position)
            case 1, 5:
                let size = tag & 7 == 1 ? 8 : 4
                guard end - position >= size else { position = end; return nil }
                position += size; return Field(number: number)
            default: position = end; return nil
            }
        }
    }
}
