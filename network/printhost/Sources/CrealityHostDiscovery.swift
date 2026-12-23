// Port of :network:printhost CrealityHostDiscovery.kt of the Android version.
//
// iOS: the query goes to the mDNS group from sockets of its own, as on
// Android, which iOS allows only with Apple's multicast entitlement
// (com.apple.developer.networking.multicast); the system's DNS-SD cannot ask
// for every service type of a network on an app's behalf without it either. So
// the same query also goes to every address of the network in turn, which needs
// the user's permission for the local network alone and which the printers
// answer alike (checked with a K2 Plus). Until the user answers the system's
// question, every send is refused: the query is repeated for a while.

import CoreModel
import Foundation
import os

/// CrealityHostDiscovery: the Creality K-series printers of the local network.
/// Their firmware announces every printer under a service type of its own,
/// _Creality-<hex of its MAC>._udp, which a lookup of a fixed type cannot find,
/// so the scan asks for every service type there is (DNS-SD's
/// _services._dns-sd._udp.local) from a port of its own, which the printers
/// answer directly (Creality Print's cxmdns), keeps the types that name
/// Creality, and asks each printer its model at http://<ip>/info.
///
/// Unlike cxmdns, which stops reading a reply at its first answer (it never
/// steps over the answer's data) and drops a reply whose first type is another
/// device's, the scan reads every answer of a reply; and it asks over IPv4
/// only, since cxmdns takes the address of an IPv6 reply up to its first colon
/// ("[fe80"), which no request can reach.
public final class CrealityHostDiscovery: Sendable {
    private let http: any HttpClient

    public init(http: any HttpClient = UrlConnectionHttpClient(
        connectTimeoutMillis: CrealityHostDiscovery.probeConnectMillis,
        maxMillis: CrealityHostDiscovery.probeMaxMillis
    )) {
        self.http = http
    }

    /// CrealityHostDiscovery::scan(): the printers found, once no reply came for five seconds.
    public func scan(probe: Bool = true) async -> [CrealityHost] {
        let raw = await discoverServices(Self.prefixes)
        // One printer may answer twice, from several interfaces.
        var seen = Set<String>()
        let hosts = raw.filter { seen.insert($0.ip).inserted }.map { found in
            CrealityHost(ip: found.ip, serviceName: found.type, hostname: Self.hostnameFromService(found.type))
        }
        if !probe { return hosts }
        var probed: [CrealityHost] = []
        for host in hosts { probed.append(await probeInfo(host)) }
        return probed
    }

    /// probe_info(): the model and the MAC the printer reports, with a short timeout.
    private func probeInfo(_ host: CrealityHost) async -> CrealityHost {
        guard let body = await http.get(url: "http://\(host.ip)/info", headers: [:]).getOrNull() else { return host }
        guard let info = (try? Json.parseToJsonElement(body)) as? JsonObject else { return host }
        let modelCode = ((info["model"] as? JsonPrimitive).flatMap { $0.isString ? $0 : nil })?.content ?? host.modelCode
        let mac = ((info["mac"] as? JsonPrimitive).flatMap { $0.isString ? $0 : nil })?.content ?? host.mac
        let modelName = Self.k2Models[modelCode]
        var probed = host
        probed.modelCode = modelCode
        probed.mac = mac
        probed.cfsCapable = modelName != nil
        probed.modelName = modelName ?? host.modelName
        return probed
    }

    /// cxnet::syncDiscoveryService(): the address and the service type of every
    /// answer that names one of [prefixes], from a socket of every interface.
    private func discoverServices(_ prefixes: [String]) async -> [Found] {
        await onIoThread { flag in
            var found: [Found] = []
            let links = Self.openClientSockets()
            defer { links.forEach { $0.socket.close() } }
            let sockets = links.map(\.socket)
            let start = nanoTime()
            // iOS: the query goes out [rounds] times, and until it went once, for [refusedNanos].
            var sent = 0
            var askedAt = start - Self.roundNanos
            var refusal: (any Error)?
            // It reads for as long as replies come, and five seconds more.
            var quietSince = start
            while !links.isEmpty && (sent == 0 ? nanoTime() - start < Self.refusedNanos : nanoTime() - quietSince < Self.quietNanos) {
                if sent < Self.rounds && nanoTime() - askedAt >= Self.roundNanos {
                    askedAt = nanoTime()
                    refusal = Self.ask(links)
                    if refusal == nil {
                        if sent == 0 { quietSince = askedAt }
                        sent += 1
                    }
                }
                let ready = DatagramChannel.select(sockets, timeoutMillis: Self.pollMillis)
                if !ready.isEmpty {
                    for channel in ready {
                        receive(channel, Self.capacity) { datagram, from in
                            Self.machineInfo(datagram, from, prefixes, &found)
                        }
                    }
                    quietSince = nanoTime()
                }
                // ensureActive()
                if flag.isCancelled { break }
            }
            if sent == 0 && !flag.isCancelled {
                let reason = refusal.map { $0.message.orEmpty + (sendRefused($0) ? " (the local network has to be allowed in Settings)" : "") } ?? "no local network"
                Logger(subsystem: "app.orcinus", category: "Discovery").error("The Creality scan sent no query: \(reason, privacy: .public)")
            }
            return found
        }
    }

    /// An answer of the scan: the printer's address and its service type.
    typealias Found = (ip: String, type: String)

    /// A socket of the scan, and the addresses of its interface's network.
    private typealias Link = (socket: DatagramChannel, neighbours: [InetAddress])

    /// open_client_sockets(): a socket on a port of its own for every interface with an IPv4 address.
    private static func openClientSockets() -> [Link] {
        NetworkInterface.localNetworks().compactMap { nif in
            // iOS: one that takes no multicast still asks the addresses.
            let multicast = nif.supportsMulticast() ? openMulticast(ipv4: true, port: 0, group: BonjourRequest.mcastIp4, nif: nif) : nil
            guard let socket = multicast ?? openSocket() else { return nil }
            try? socket.setInterface(nif)
            return (socket, nif.neighbours)
        }
    }

    private static func openSocket() -> DatagramChannel? {
        guard let socket = try? DatagramChannel.open(ipv4: true) else { return nil }
        do {
            try socket.bind(port: 0)
            try socket.configureNonBlocking()
            return socket
        } catch {
            socket.close()
            return nil
        }
    }

    /// iOS: the query to the mDNS group and to every address of the networks;
    /// why it did not go when none of them could be sent.
    private static func ask(_ links: [Link]) -> (any Error)? {
        var refusal: (any Error)?
        var sent = false
        for link in links {
            for address in [BonjourRequest.mcastIp4] + link.neighbours {
                if let error = send(link.socket, address, servicesQuery) { refusal = error } else { sent = true }
            }
        }
        return sent ? nil : refusal
    }

    /// The K2 family, which prints from CFS boxes, by the model code /info reports.
    static let k2Models: LinkedHashMap<String, String> = ["F008": "K2 Plus", "F012": "K2 Pro", "F021": "K2"]

    static let prefixes = ["Creality", "creality"]

    /// mdns_services_query: _services._dns-sd._udp.local., PTR, the unicast-response bit and class IN.
    static let servicesQuery: [UInt8] = ([0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0] + labels("_services", "_dns-sd", "_udp", "local") + [0, ptr, 0x80, classIn])
        .map { UInt8(truncatingIfNeeded: $0) }

    private static let ptr = 12
    private static let classIn = 1
    private static let capacity = 2048
    private static let maxSubstrings = 64
    private static let quietNanos: Int64 = 5_000_000_000
    private static let rounds = 3
    private static let roundNanos: Int64 = 1_500_000_000
    private static let refusedNanos: Int64 = 20_000_000_000
    private static let pollMillis = 250
    // iOS: public, as the default of the public init names them.
    public static let probeConnectMillis = 2_000
    public static let probeMaxMillis = 4_000
    private static let servicesLabels = ["_services", "_dns-sd", "_udp", "local"]

    private static func labels(_ names: String...) -> [Int] {
        names.flatMap { name in [name.utf16.count] + name.utf16.map { Int($0) } } + [0]
    }

    /// hostname_from_service(): "K2-" and the last four characters of the
    /// type's suffix, "_Creality-543324280CDB19._udp.local." being "K2-DB19".
    static func hostnameFromService(_ serviceName: String) -> String {
        let units = Array(serviceName.utf16)
        guard let dash = units.lastIndex(of: UInt16(UInt8(ascii: "-"))) else { return "" }
        guard let dot = units[dash...].firstIndex(of: UInt16(UInt8(ascii: "."))) else { return "" }
        let suffix = units[(dash + 1)..<dot]
        if suffix.count >= 4 { return "K2-" + String(decoding: suffix.suffix(4), as: UTF16.self) }
        if suffix.isEmpty { return "" }
        return "K2-" + String(decoding: suffix, as: UTF16.self)
    }

    /// recvMachineInfoFromSocket(): a reply to the query (its ID 0 and the
    /// flags of an authoritative answer, 0x8400) whose PTR answers to
    /// _services._dns-sd._udp.local name a type containing one of [prefixes].
    static func machineInfo(_ buffer: [UInt8], _ from: InetAddress, _ prefixes: [String], _ found: inout [Found]) {
        let size = buffer.count
        if size < headerSize || !from.isIPv4 { return }
        let queryId = u16(buffer, 0)
        let flags = u16(buffer, 2)
        let questions = u16(buffer, 4)
        let answers = u16(buffer, 6)
        // RFC 6762: the ID of a reply must be the query's, which is 0.
        if queryId != 0 || flags != 0x8400 { return }
        var offset = headerSize
        for _ in 0..<questions {
            guard let (question, end) = readName(buffer, offset) else { return }
            if !sameName(question, servicesLabels) || end + 4 > size { return }
            let rtype = u16(buffer, end)
            let rclass = u16(buffer, end + 2)
            // A reply to the PTR question of class IN.
            if rtype != ptr || (rclass & 0x7fff) != classIn { return }
            offset = end + 4
        }
        for _ in 0..<answers {
            guard let (name, end) = readName(buffer, offset) else { return }
            if end + 10 > size { return }
            let rtype = u16(buffer, end)
            let length = u16(buffer, end + 8)
            let data = end + 10
            if length > size - data { return }
            if sameName(name, servicesLabels) && rtype == ptr && length >= 2 {
                guard let (type, _) = readName(buffer, data) else { return }
                let answer = type.map { "\($0)." }.joined()
                if prefixes.contains(where: { answer.contains($0) }) { found.append((from.hostAddress, answer)) }
            }
            offset = data + length
        }
    }

    private static func sameName(_ labels: [String], _ expected: [String]) -> Bool {
        labels.count == expected.count && zip(labels, expected).allSatisfy { $0.lowercased() == $1.lowercased() }
    }

    /// mdns_string_extract() and mdns_string_skip(): the labels of the name
    /// at [start], following compression pointers, and where the name ends.
    static func readName(_ buffer: [UInt8], _ start: Int) -> ([String], Int)? {
        let size = buffer.count
        var labels: [String] = []
        var cur = start
        var end = -1
        var counter = 0
        while true {
            if cur >= size || counter > maxSubstrings { return nil }
            counter += 1
            var at = cur
            var ref = false
            var recursion = 0
            while (Int(buffer[at]) & 0xc0) == 0xc0 {
                if size < at + 2 { return nil }
                at = u16(buffer, at) & 0x3fff
                if at >= size { return nil }
                ref = true
                recursion += 1
                if recursion > 16 { return nil }
            }
            let length = Int(buffer[at])
            at += 1
            if size < at + length { return nil }
            if ref && end < 0 { end = cur + 2 }
            if length == 0 { break }
            labels.append(String(decoding: buffer[at..<(at + length)], as: UTF8.self))
            cur = at + length
        }
        return (labels, end < 0 ? cur + 1 : end)
    }

    private static func u16(_ buffer: [UInt8], _ at: Int) -> Int { (Int(buffer[at]) << 8) | Int(buffer[at + 1]) }

    private static let headerSize = 12
}
