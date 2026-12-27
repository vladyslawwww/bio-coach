import Foundation
#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

struct IPv4Address {
    let octets: [Int]

    init?(_ string: String) {
        let values = string.split(separator: ".")
        guard values.count == 4 else { return nil }
        let parsed = values.compactMap { Int($0) }
        guard parsed.count == 4, parsed.allSatisfy({ (0 ... 255).contains($0) }) else { return nil }
        octets = parsed
    }

    var isPublic: Bool {
        let first = octets[0]
        let second = octets[1]
        if first == 0 || first == 10 || first == 127 || first >= 224 {
            return false
        }
        if first == 100, (64 ... 127).contains(second) {
            return false
        }
        if first == 169, second == 254 {
            return false
        }
        if first == 172, (16 ... 31).contains(second) {
            return false
        }
        if first == 192, second == 0 || second == 168 {
            return false
        }
        if first == 198, second == 18 || second == 19 || second == 51 {
            return false
        }
        if first == 203, second == 0 {
            return false
        }
        return true
    }
}

struct IPv6Address {
    let words: [UInt16]

    init?(_ string: String) {
        var address = in6_addr()
        let result = string.withCString { inet_pton(AF_INET6, $0, &address) }
        guard result == 1 else { return nil }
        words = withUnsafeBytes(of: address) { bytes in
            stride(from: 0, to: bytes.count, by: 2).map { index in
                UInt16(bytes[index]) << 8 | UInt16(bytes[index + 1])
            }
        }
    }

    var isPublic: Bool {
        guard words.count == 8 else { return false }
        let isIPv4Mapped = words[0 ... 4].allSatisfy { $0 == 0 } && words[5] == 0xFFFF
        if isIPv4Mapped {
            let octets = [
                (words[6] >> 8) & 255,
                words[6] & 255,
                (words[7] >> 8) & 255,
                words[7] & 255,
            ]
            let address = octets.map(String.init).joined(separator: ".")
            return IPv4Address(address)?.isPublic == true
        }
        guard words[0] & 0xE000 == 0x2000 else { return false }
        if words[0] == 0x2001, words[1] <= 0x0020 {
            return false
        }
        if words[0] == 0x2001, words[1] == 0x0DB8 {
            return false
        }
        if words[0] == 0x2002 {
            return false
        }
        return true
    }
}
