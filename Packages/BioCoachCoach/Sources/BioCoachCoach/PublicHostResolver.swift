import Foundation
#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

public protocol PublicHostResolving: Sendable {
    func addresses(for hostname: String) throws -> [String]
}

public struct SystemPublicHostResolver: PublicHostResolving {
    public init() {}

    public func addresses(for hostname: String) throws -> [String] {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        hints.ai_flags = AI_ADDRCONFIG
        var head: UnsafeMutablePointer<addrinfo>?
        let result = hostname.withCString { getaddrinfo($0, nil, &hints, &head) }
        guard result == 0, let first = head else { throw PublicDirectoryReadError.hostResolutionFailed }
        defer { freeaddrinfo(first) }

        var values: [String] = []
        var cursor: UnsafeMutablePointer<addrinfo>? = first
        while let current = cursor {
            if let address = current.pointee.ai_addr {
                let addressLength: socklen_t
                switch Int32(current.pointee.ai_family) {
                case AF_INET:
                    addressLength = socklen_t(MemoryLayout<sockaddr_in>.size)
                case AF_INET6:
                    addressLength = socklen_t(MemoryLayout<sockaddr_in6>.size)
                default:
                    cursor = current.pointee.ai_next
                    continue
                }
                var numericHost = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let nameResult = numericHost.withUnsafeMutableBufferPointer { buffer in
                    getnameinfo(
                        address,
                        addressLength,
                        buffer.baseAddress,
                        socklen_t(buffer.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    )
                }
                if nameResult == 0 {
                    let bytes = numericHost.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                    if let numericAddress = String(bytes: bytes, encoding: .utf8) {
                        values.append(numericAddress)
                    }
                }
            }
            cursor = current.pointee.ai_next
        }
        guard !values.isEmpty else { throw PublicDirectoryReadError.hostResolutionFailed }
        return Array(Set(values)).sorted()
    }
}
