// iOS: java.net's addresses and interfaces and java.nio's DatagramChannel and
// Selector, on BSD sockets, with which the discovery of printers sends and
// receives its datagrams as the Kotlin does on the JVM's.
//
// iOS lets an app send multicast (mDNS's 224.0.0.251) or broadcast datagrams
// only with Apple's com.apple.developer.networking.multicast entitlement;
// without it the send fails, mostly with EHOSTUNREACH ("No route to host").
// The callers tell such a refusal apart (sendRefused). A datagram to one address
// needs the user's permission for the local network alone, so the discoveries
// also ask every address of the network in turn (NetworkInterface.neighbours).

import Foundation

/// java.net.InetAddress: an IPv4 or an IPv6 address.
struct InetAddress: Hashable, Sendable {
    /// Its 4 or 16 bytes, as getAddress() gives them.
    let address: [UInt8]

    /// InetAddress.getByAddress().
    static func getByAddress(_ address: [UInt8]) -> InetAddress { InetAddress(address: address) }

    /// InetAddress.getByName() of a numeric address, which needs no lookup; nil for any other text.
    static func getByName(_ host: String) -> InetAddress? {
        var ipv4 = in_addr()
        if inet_pton(AF_INET, host, &ipv4) == 1 { return InetAddress(address: withUnsafeBytes(of: ipv4) { Array($0) }) }
        var ipv6 = in6_addr()
        if inet_pton(AF_INET6, host, &ipv6) == 1 { return InetAddress(address: withUnsafeBytes(of: ipv6) { Array($0) }) }
        return nil
    }

    /// Inet4Address.
    var isIPv4: Bool { address.count == 4 }

    /// getHostAddress(): dotted for IPv4; for IPv6 eight groups of hex without
    /// their leading zeros, none left out, as Inet6Address writes them.
    var hostAddress: String {
        if isIPv4 { return address.map(String.init).joined(separator: ".") }
        return stride(from: 0, to: address.count, by: 2)
            .map { String((Int(address[$0]) << 8) | Int(address[$0 + 1]), radix: 16) }
            .joined(separator: ":")
    }

    fileprivate var socketAddress4: in_addr {
        var value = in_addr()
        withUnsafeMutableBytes(of: &value) { $0.copyBytes(from: address.prefix(4)) }
        return value
    }

    fileprivate var socketAddress6: in6_addr {
        var value = in6_addr()
        withUnsafeMutableBytes(of: &value) { $0.copyBytes(from: address.prefix(16)) }
        return value
    }
}

/// java.net.NetworkInterface: an interface of the machine and its addresses, from getifaddrs().
struct NetworkInterface: Sendable {
    let name: String
    let index: UInt32
    private let flags: UInt32
    /// getInetAddresses()
    let inetAddresses: [InetAddress]
    /// getInterfaceAddresses(): the IPv4 addresses with their networks' masks.
    let networks: [Ipv4Network]

    var isUp: Bool { flags & UInt32(IFF_UP) != 0 }
    var isLoopback: Bool { flags & UInt32(IFF_LOOPBACK) != 0 }
    var isPointToPoint: Bool { flags & UInt32(IFF_POINTOPOINT) != 0 }
    func supportsMulticast() -> Bool { flags & UInt32(IFF_MULTICAST) != 0 }

    /// getNetworkInterfaces(): every interface with its IPv4 and IPv6 addresses.
    static func getNetworkInterfaces() -> [NetworkInterface] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return [] }
        defer { freeifaddrs(first) }
        var names: [String] = []
        var flags: [String: UInt32] = [:]
        var addresses: [String: [InetAddress]] = [:]
        var networks: [String: [Ipv4Network]] = [:]
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let name = String(cString: entry.pointee.ifa_name)
            if flags[name] == nil {
                names.append(name)
                flags[name] = entry.pointee.ifa_flags
            }
            guard let address = entry.pointee.ifa_addr else { continue }
            switch Int32(address.pointee.sa_family) {
            case AF_INET:
                let ipv4 = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
                let own = InetAddress(address: withUnsafeBytes(of: ipv4) { Array($0) })
                addresses[name, default: []].append(own)
                if let mask = entry.pointee.ifa_netmask {
                    let bits = mask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
                    networks[name, default: []].append(Ipv4Network(address: own, mask: bits))
                }
            case AF_INET6:
                let ipv6 = address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee.sin6_addr }
                addresses[name, default: []].append(InetAddress(address: withUnsafeBytes(of: ipv6) { Array($0) }))
            default:
                break
            }
        }
        return names.map { name in
            NetworkInterface(
                name: name,
                index: if_nametoindex(name),
                flags: flags[name] ?? 0,
                inetAddresses: addresses[name] ?? [],
                networks: networks[name] ?? []
            )
        }
    }

    /// iOS: the interfaces of the local networks, whose devices a discovery asks.
    static func localNetworks() -> [NetworkInterface] {
        getNetworkInterfaces().filter { $0.isUp && !$0.isLoopback && !$0.isPointToPoint && $0.inetAddresses.contains(where: \.isIPv4) }
    }

    /// iOS: the other addresses of the interface's networks, each of which a
    /// discovery asks where the system sends no multicast and no broadcast.
    var neighbours: [InetAddress] { networks.flatMap(\.neighbours) }
}

/// java.net.InterfaceAddress: an IPv4 address and the mask of its network.
struct Ipv4Network: Hashable, Sendable {
    let address: InetAddress
    let mask: UInt32

    /// Every other address a device of the network can have; of a network
    /// larger than 1024 addresses, those that share the first three numbers.
    var neighbours: [InetAddress] {
        let own = address.address.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        let mask = max(mask, 0xffff_fc00) == mask ? mask : 0xffff_ff00
        let first = own & mask, last = first | ~mask
        // Neither the network's own address nor its broadcast address, which a /31 and a /32 do without.
        guard last - first >= 3 else { return [] }
        return ((first + 1)..<last).filter { $0 != own }.map { value in
            InetAddress(address: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: value >> UInt32($0)) })
        }
    }
}

/// java.nio.channels.DatagramChannel: a UDP socket of IPv4 or IPv6.
final class DatagramChannel: @unchecked Sendable {
    let descriptor: Int32
    let ipv4: Bool

    private init(descriptor: Int32, ipv4: Bool) {
        self.descriptor = descriptor
        self.ipv4 = ipv4
    }

    /// DatagramChannel.open(INET or INET6)
    static func open(ipv4: Bool) throws -> DatagramChannel {
        let descriptor = socket(ipv4 ? AF_INET : AF_INET6, SOCK_DGRAM, IPPROTO_UDP)
        if descriptor < 0 { throw Self.failure() }
        return DatagramChannel(descriptor: descriptor, ipv4: ipv4)
    }

    /// StandardSocketOptions.SO_REUSEADDR; on Apple's systems a datagram socket that shares its port needs SO_REUSEPORT too.
    func setReuseAddress() throws {
        try option(SOL_SOCKET, SO_REUSEADDR, 1)
        try option(SOL_SOCKET, SO_REUSEPORT, 1)
    }

    /// StandardSocketOptions.SO_BROADCAST
    func setBroadcast() throws { try option(SOL_SOCKET, SO_BROADCAST, 1) }

    /// bind(): [port] of every address, 0 for one of its own.
    func bind(port: Int) throws {
        if ipv4 {
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = in_port_t(UInt16(port)).bigEndian
            address.sin_addr = in_addr(s_addr: INADDR_ANY)
            try check(withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
            })
        } else {
            var address = sockaddr_in6()
            address.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
            address.sin6_family = sa_family_t(AF_INET6)
            address.sin6_port = in_port_t(UInt16(port)).bigEndian
            address.sin6_addr = in6addr_any
            try check(withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in6>.size)) }
            })
        }
    }

    /// StandardSocketOptions.IP_MULTICAST_IF: multicast goes out of [nif].
    func setMulticastInterface(_ nif: NetworkInterface) throws {
        if ipv4 {
            guard let own = nif.inetAddresses.first(where: \.isIPv4) else { throw IOException("No IPv4 address on \(nif.name)") }
            var address = own.socketAddress4
            try check(setsockopt(descriptor, IPPROTO_IP, IP_MULTICAST_IF, &address, socklen_t(MemoryLayout<in_addr>.size)))
        } else {
            var index = nif.index
            try check(setsockopt(descriptor, IPPROTO_IPV6, IPV6_MULTICAST_IF, &index, socklen_t(MemoryLayout<UInt32>.size)))
        }
    }

    /// iOS: IP_BOUND_IF: whatever is sent goes out of [nif], past a VPN's routes.
    func setInterface(_ nif: NetworkInterface) throws {
        try option(IPPROTO_IP, IP_BOUND_IF, Int32(nif.index))
    }

    /// StandardSocketOptions.IP_MULTICAST_TTL
    func setMulticastTtl(_ ttl: Int) throws {
        if ipv4 {
            var value = UInt8(ttl)
            try check(setsockopt(descriptor, IPPROTO_IP, IP_MULTICAST_TTL, &value, socklen_t(MemoryLayout<UInt8>.size)))
        } else {
            try option(IPPROTO_IPV6, IPV6_MULTICAST_HOPS, Int32(ttl))
        }
    }

    /// join(group, nif): the socket takes what is sent to [group] on [nif].
    func join(_ group: InetAddress, _ nif: NetworkInterface) throws {
        if ipv4 {
            guard let own = nif.inetAddresses.first(where: \.isIPv4) else { throw IOException("No IPv4 address on \(nif.name)") }
            var request = ip_mreq(imr_multiaddr: group.socketAddress4, imr_interface: own.socketAddress4)
            try check(setsockopt(descriptor, IPPROTO_IP, IP_ADD_MEMBERSHIP, &request, socklen_t(MemoryLayout<ip_mreq>.size)))
        } else {
            var request = ipv6_mreq(ipv6mr_multiaddr: group.socketAddress6, ipv6mr_interface: nif.index)
            try check(setsockopt(descriptor, IPPROTO_IPV6, IPV6_JOIN_GROUP, &request, socklen_t(MemoryLayout<ipv6_mreq>.size)))
        }
    }

    /// configureBlocking(false): a receive with nothing waiting returns at once.
    func configureNonBlocking() throws {
        let flags = fcntl(descriptor, F_GETFL)
        try check(fcntl(descriptor, F_SETFL, flags | O_NONBLOCK))
    }

    /// send(): the datagram to [address]:[port]; an IOException when the system refuses it.
    func send(_ data: [UInt8], _ address: InetAddress, _ port: Int) throws {
        let sent: Int
        if address.isIPv4 {
            var target = sockaddr_in()
            target.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            target.sin_family = sa_family_t(AF_INET)
            target.sin_port = in_port_t(UInt16(port)).bigEndian
            target.sin_addr = address.socketAddress4
            sent = withUnsafePointer(to: &target) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(descriptor, data, data.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        } else {
            var target = sockaddr_in6()
            target.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
            target.sin6_family = sa_family_t(AF_INET6)
            target.sin6_port = in_port_t(UInt16(port)).bigEndian
            target.sin6_addr = address.socketAddress6
            sent = withUnsafePointer(to: &target) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(descriptor, data, data.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in6>.size))
                }
            }
        }
        if sent < 0 { throw Self.failure() }
    }

    /// receive(): the datagram waiting, with the address it came from; nil when none waits.
    func receive(capacity: Int) throws -> (data: [UInt8], from: InetAddress)? {
        var buffer = [UInt8](repeating: 0, count: capacity)
        var from = sockaddr_storage()
        var fromLength = socklen_t(MemoryLayout<sockaddr_storage>.size)
        let received = withUnsafeMutablePointer(to: &from) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(descriptor, &buffer, capacity, 0, $0, &fromLength) }
        }
        if received < 0 {
            if errno == EAGAIN || errno == EWOULDBLOCK { return nil }
            throw Self.failure()
        }
        let sender: InetAddress = withUnsafePointer(to: &from) { pointer in
            if Int32(pointer.pointee.ss_family) == AF_INET6 {
                let ipv6 = pointer.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee.sin6_addr }
                return InetAddress(address: withUnsafeBytes(of: ipv6) { Array($0) })
            }
            let ipv4 = pointer.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            return InetAddress(address: withUnsafeBytes(of: ipv4) { Array($0) })
        }
        return (Array(buffer.prefix(received)), sender)
    }

    func close() { Darwin.close(descriptor) }

    /// Selector.select(timeout): the channels with a datagram waiting, after up to [timeoutMillis].
    static func select(_ channels: [DatagramChannel], timeoutMillis: Int) -> [DatagramChannel] {
        if channels.isEmpty {
            usleep(useconds_t(timeoutMillis * 1000))
            return []
        }
        var descriptors = channels.map { pollfd(fd: $0.descriptor, events: Int16(POLLIN), revents: 0) }
        let ready = poll(&descriptors, nfds_t(descriptors.count), Int32(timeoutMillis))
        if ready <= 0 { return [] }
        return zip(channels, descriptors).filter { $0.1.revents & Int16(POLLIN) != 0 }.map(\.0)
    }

    private func option(_ level: Int32, _ name: Int32, _ value: Int32) throws {
        var value = value
        try check(setsockopt(descriptor, level, name, &value, socklen_t(MemoryLayout<Int32>.size)))
    }

    private func check(_ result: Int32) throws {
        if result < 0 { throw Self.failure() }
    }

    /// The failure of the call that just failed, with its errno.
    private static func failure() -> SocketCallException { SocketCallException(code: errno) }
}

/// The IOException of a socket call that failed: errno's text ("No route to host") and errno itself.
struct SocketCallException: Throwable, LocalizedError {
    let code: Int32

    var message: String? { String(cString: strerror(code)) }

    var errorDescription: String? { message }
}

/// Whether a send failed as iOS fails one the app may not make: multicast or
/// broadcast without the multicast entitlement, or the local network the user
/// did not allow.
func sendRefused(_ error: any Error) -> Bool {
    guard let failure = error as? SocketCallException else { return false }
    return [EHOSTUNREACH, EPERM, EACCES, ENETUNREACH].contains(failure.code)
}
