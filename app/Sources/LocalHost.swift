import Darwin
import Foundation

/// IPv4 and MAC addresses of this Mac's network interfaces, used to find "this Mac" in the router's device list.
enum LocalHost {
    struct Addresses {
        var ips: Set<String> = []
        var macs: Set<String> = []
    }

    static func addresses() -> Addresses {
        var out = Addresses()
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return out }
        defer { freeifaddrs(head) }

        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let sa = p.pointee.ifa_addr else { continue }
            let family = Int32(sa.pointee.sa_family)
            if family == AF_INET {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: host)
                    if !ip.hasPrefix("127.") && !ip.hasPrefix("169.254.") { out.ips.insert(ip) }
                }
            } else if family == AF_LINK {
                sa.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { dl in
                    guard dl.pointee.sdl_alen == 6, let dataOffset = MemoryLayout<sockaddr_dl>.offset(of: \sockaddr_dl.sdl_data) else { return }
                    let base = UnsafeRawPointer(dl).advanced(by: dataOffset + Int(dl.pointee.sdl_nlen))
                    let bytes = (0..<6).map { base.load(fromByteOffset: $0, as: UInt8.self) }
                    if bytes.contains(where: { $0 != 0 }) {
                        out.macs.insert(bytes.map { String(format: "%02x", $0) }.joined(separator: ":"))
                    }
                }
            }
        }
        return out
    }
}
