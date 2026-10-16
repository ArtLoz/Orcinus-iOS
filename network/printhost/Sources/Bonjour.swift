// Port of :network:printhost Bonjour.kt of the Android version.
//
// iOS: the lookup does not send Orca's query on sockets of its own. An app
// may send to the mDNS group (224.0.0.251, ff02::fb) only with Apple's
// multicast entitlement; the system's own mDNS, which needs none, asks
// instead: DNS-SD browses the kind of service (DNSServiceBrowse), resolves
// every service found to its SRV and TXT records (DNSServiceResolve) and its
// host to an address (DNSServiceGetAddrInfo), and a reply is made of the three
// as Orca makes one of a datagram — the address of the A record, or of the
// AAAA one when the host has no IPv4 address, the port and host of the SRV
// record, the TXT values asked for ("path" always), which DnsMessage's decoder
// reads. The kind has to be one of Info.plist's NSBonjourServices
// (_octoprint._tcp); the first lookup asks the user for the local network
// (NSLocalNetworkUsageDescription). A lookup the system refuses — a kind not
// listed, the local network not allowed — ends at once, with nothing found,
// and says why in the log. The system queries as it sees fit rather than
// [retries] times; the lookup ends after the time Orca's rounds take.
//
// The socket helpers below (openMulticast(), send(), receive()) are the
// Kotlin's, which CrealityHostDiscovery sends its own query with.

import CoreModel
import dnssd
import Foundation
import os
import Synchronization

/// OrcaSlicer's Bonjour (Bonjour.cpp): a minimal mDNS / DNS-SD client that asks
/// the local network for the services of one kind — a PTR query of
/// _<service>._<protocol>.local sent to the mDNS group from port 5353 — and
/// answers with every service that replies with an SRV record, with the TXT
/// values asked for ("path" always).
///
/// The query goes out [retries] times, [timeoutSeconds] apart, and the lookup
/// ends [timeoutSeconds] after the last one. There is a socket for every
/// network interface that takes multicast, for IPv4 and for IPv6, as the
/// desktop app opens one for every address of the machine.
public final class Bonjour: Sendable {
    private let service: String
    private let protocolName: String
    private let txtKeys: Set<String>
    private let timeoutSeconds: Int
    private let retries: Int

    public init(service: String, protocol protocolName: String = "tcp", txtKeys: Set<String> = [], timeoutSeconds: Int = 10, retries: Int = 1) {
        self.service = service
        self.protocolName = protocolName
        self.txtKeys = txtKeys
        self.timeoutSeconds = timeoutSeconds
        self.retries = retries
    }

    /// Bonjour::lookup(): every reply as it comes; the stream ends when the lookup does.
    public func lookup() -> AsyncStream<BonjourReply> {
        let (stream, continuation) = AsyncStream.makeStream(of: BonjourReply.self)
        guard BonjourRequest.makePtr(service, protocolName) != nil else {
            continuation.finish()
            return stream
        }
        let session = BonjourLookup(
            type: "_\(service)._\(protocolName)",
            txtKeys: txtKeys,
            onReply: { continuation.yield($0) },
            onEnd: { continuation.finish() }
        )
        // The rounds of the query: the lookup ends [timeoutSeconds] after the last one.
        session.start(seconds: max(retries, 1) * timeoutSeconds)
        continuation.onTermination = { _ in session.stop() }
        return stream
    }
}

/// iOS: one lookup on the system's DNS-SD, whose calls all run on its queue.
private final class BonjourLookup: @unchecked Sendable {
    private let type: String
    private let txtKeys: Set<String>
    private let onReply: @Sendable (BonjourReply) -> Void
    private let onEnd: @Sendable () -> Void
    private let queue = DispatchQueue(label: "app.orcinus.network.bonjour")
    private var browse: DNSServiceRef?
    /// The services being resolved, which their callbacks find through the context.
    private var resolutions: [ObjectIdentifier: Resolution] = [:]
    private var ended = false

    init(type: String, txtKeys: Set<String>, onReply: @escaping @Sendable (BonjourReply) -> Void, onEnd: @escaping @Sendable () -> Void) {
        self.type = type
        self.txtKeys = txtKeys
        self.onReply = onReply
        self.onEnd = onEnd
    }

    func start(seconds: Int) {
        queue.async { [self] in
            var reference: DNSServiceRef?
            let context = Unmanaged.passUnretained(self).toOpaque()
            let error = DNSServiceBrowse(&reference, 0, 0, type, "local.", { _, flags, interface, error, name, type, domain, context in
                guard let context else { return }
                Unmanaged<BonjourLookup>.fromOpaque(context).takeUnretainedValue()
                    .browsed(flags: flags, interface: interface, error: error, name: name, type: type, domain: domain)
            }, context)
            guard error == kDNSServiceErr_NoError, let reference else {
                refused(error)
                return
            }
            DNSServiceSetDispatchQueue(reference, queue)
            browse = reference
            // The stream's end keeps the lookup until then.
            queue.asyncAfter(deadline: .now() + .seconds(seconds)) { [self] in end() }
        }
    }

    func stop() {
        queue.async { [self] in end() }
    }

    /// DNSServiceRefDeallocate() on the queue the references run on, and the stream's end.
    private func end() {
        if ended { return }
        ended = true
        if let browse { DNSServiceRefDeallocate(browse) }
        browse = nil
        for resolution in resolutions.values { resolution.deallocate() }
        resolutions.removeAll()
        onEnd()
    }

    /// A lookup the system does not let go: the kind is not in NSBonjourServices, or the local network was not allowed.
    private func refused(_ error: DNSServiceErrorType) {
        let reason = error == kDNSServiceErr_PolicyDenied
            ? "the system refused it (NSBonjourServices must list \(type), and the local network must be allowed)"
            : "DNS-SD error \(error)"
        Logger(subsystem: "app.orcinus", category: "Bonjour").error("The lookup of \(self.type, privacy: .public) failed: \(reason, privacy: .public)")
        end()
    }

    private func browsed(
        flags: DNSServiceFlags,
        interface: UInt32,
        error: DNSServiceErrorType,
        name: UnsafePointer<CChar>?,
        type: UnsafePointer<CChar>?,
        domain: UnsafePointer<CChar>?
    ) {
        if ended { return }
        guard error == kDNSServiceErr_NoError else {
            refused(error)
            return
        }
        guard flags & DNSServiceFlags(kDNSServiceFlagsAdd) != 0, let name, let type, let domain else { return }
        let resolution = Resolution(lookup: self, name: String(cString: name), interface: interface)
        let context = Unmanaged.passUnretained(resolution).toOpaque()
        var reference: DNSServiceRef?
        let resolved = DNSServiceResolve(&reference, 0, interface, name, type, domain, { _, _, _, error, _, host, port, txtLength, txt, context in
            guard let context else { return }
            let resolution = Unmanaged<Resolution>.fromOpaque(context).takeUnretainedValue()
            let record = txt.map { Array(UnsafeBufferPointer(start: $0, count: Int(txtLength))) } ?? []
            resolution.lookup.resolved(resolution, error: error, host: host.map { String(cString: $0) }, port: Int(UInt16(bigEndian: port)), txt: record)
        }, context)
        guard resolved == kDNSServiceErr_NoError, let reference else { return }
        DNSServiceSetDispatchQueue(reference, queue)
        resolution.resolve = reference
        resolutions[ObjectIdentifier(resolution)] = resolution
    }

    /// The SRV and TXT records of a service; its host's address is asked next.
    fileprivate func resolved(_ resolution: Resolution, error: DNSServiceErrorType, host: String?, port: Int, txt: [UInt8]) {
        if ended || resolution.port != nil { return }
        guard error == kDNSServiceErr_NoError, let host else { return }
        resolution.port = port
        // The SRV target without the root's dot, as DnsName::decode() joins the labels.
        resolution.hostname = host.hasSuffix(".") ? String(host.dropLast()) : host
        resolution.txt = decodeTxtRecord(txt, txtKeys) ?? [:]
        let context = Unmanaged.passUnretained(resolution).toOpaque()
        var reference: DNSServiceRef?
        let asked = DNSServiceGetAddrInfo(
            &reference,
            0,
            resolution.interface,
            DNSServiceProtocol(kDNSServiceProtocol_IPv4 | kDNSServiceProtocol_IPv6),
            host,
            { _, flags, _, error, _, address, _, context in
                guard let context else { return }
                let resolution = Unmanaged<Resolution>.fromOpaque(context).takeUnretainedValue()
                resolution.lookup.addressed(resolution, flags: flags, error: error, address: address.flatMap(BonjourLookup.inetAddress))
            },
            context
        )
        guard asked == kDNSServiceErr_NoError, let reference else { return }
        DNSServiceSetDispatchQueue(reference, queue)
        resolution.addresses = reference
    }

    /// An address of the service's host: the first IPv4 one makes the reply;
    /// an IPv6 one does when no IPv4 one comes within a second (the A record, or else the AAAA one).
    fileprivate func addressed(_ resolution: Resolution, flags: DNSServiceFlags, error: DNSServiceErrorType, address: InetAddress?) {
        if ended || resolution.replied { return }
        guard error == kDNSServiceErr_NoError, flags & DNSServiceFlags(kDNSServiceFlagsAdd) != 0, let address else { return }
        if address.isIPv4 {
            reply(resolution, address)
            return
        }
        if resolution.ipv6 != nil { return }
        resolution.ipv6 = address
        queue.asyncAfter(deadline: .now() + .seconds(1)) { [self] in
            if !ended && !resolution.replied { reply(resolution, address) }
        }
    }

    private func reply(_ resolution: Resolution, _ address: InetAddress) {
        resolution.replied = true
        onReply(
            BonjourReply(
                ip: address.hostAddress,
                port: resolution.port ?? 0,
                serviceName: resolution.name,
                hostname: resolution.hostname,
                txtData: resolution.txt
            )
        )
    }

    private static func inetAddress(_ address: UnsafePointer<sockaddr>) -> InetAddress? {
        switch Int32(address.pointee.sa_family) {
        case AF_INET:
            let ipv4 = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            return InetAddress.getByAddress(withUnsafeBytes(of: ipv4) { Array($0) })
        case AF_INET6:
            let ipv6 = address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee.sin6_addr }
            return InetAddress.getByAddress(withUnsafeBytes(of: ipv6) { Array($0) })
        default:
            return nil
        }
    }
}

/// A service the lookup found, on its way to a reply; used on the lookup's queue alone.
private final class Resolution: @unchecked Sendable {
    let lookup: BonjourLookup
    /// The service's own name, without its kind and domain (strip_service_dn()).
    let name: String
    let interface: UInt32
    var resolve: DNSServiceRef?
    var addresses: DNSServiceRef?
    var port: Int?
    var hostname = ""
    var txt = LinkedHashMap<String, String>()
    var ipv6: InetAddress?
    var replied = false

    init(lookup: BonjourLookup, name: String, interface: UInt32) {
        self.lookup = lookup
        self.name = name
        self.interface = interface
    }

    func deallocate() {
        if let resolve { DNSServiceRefDeallocate(resolve) }
        if let addresses { DNSServiceRefDeallocate(addresses) }
        resolve = nil
        addresses = nil
    }
}

/// Whether the interface has an address of IPv4, or of IPv6.
extension NetworkInterface {
    func hasAddress(ipv4: Bool) -> Bool {
        inetAddresses.contains { $0.address.count == (ipv4 ? ipv4Size : ipv6Size) }
    }
}

/// UdpSocket's setup: a socket bound to [port] of every address (0 for one of
/// its own), which joins the mDNS [group] on the interface and sends there.
/// Null when the interface does not let it.
func openMulticast(ipv4: Bool, port: Int, group: InetAddress, nif: NetworkInterface) -> DatagramChannel? {
    guard let channel = try? DatagramChannel.open(ipv4: ipv4) else { return nil }
    do {
        try channel.setReuseAddress()
        try channel.bind(port: port)
        try channel.setMulticastInterface(nif)
        try channel.setMulticastTtl(1)
        try channel.join(group, nif)
        try channel.configureNonBlocking()
        return channel
    } catch {
        channel.close()
        return nil
    }
}

/// Sends [request] to the mDNS group; an interface that cannot send stays
/// quiet, as the desktop app logs and goes on. iOS: whether it went, which
/// tells a refused send apart (sendRefused()).
@discardableResult
func send(_ channel: DatagramChannel, _ group: InetAddress, _ request: [UInt8]) -> (any Error)? {
    do {
        try channel.send(request, group, BonjourRequest.mcastPort)
        return nil
    } catch {
        return error
    }
}

/// Every datagram waiting on [channel], with the address it came from.
func receive(_ channel: DatagramChannel, _ capacity: Int, _ onDatagram: ([UInt8], InetAddress) -> Void) {
    while true {
        guard let received = try? channel.receive(capacity: capacity) else { return }
        onDatagram(received.data, received.from)
    }
}

private let ipv4Size = 4
private let ipv6Size = 16
