// Port of :network:printhost Dns.kt of the Android version.

import CoreModel

/*
 * The DNS decoding of OrcaSlicer's Bonjour.cpp, which only lets fully correct
 * replies through: the decoder gives up the moment it meets anything odd
 * (RFC 6762, RFC 6763).
 */

/// Where the decoder is in the datagram, which the decoding functions move on.
final class Cursor {
    var offset: Int

    init(_ offset: Int) {
        self.offset = offset
    }
}

extension Array where Element == UInt8 {
    fileprivate func u8(_ at: Int) -> Int { Int(self[at]) }

    fileprivate func u16(_ at: Int) -> Int { (u8(at) << 8) | u8(at + 1) }

    fileprivate func u32(_ at: Int) -> Int64 { (Int64(u16(at)) << 16) | Int64(u16(at + 2)) }
}

/// DnsName::decode(): the labels of a name joined with dots, following compression pointers.
func decodeDnsName(_ buffer: [UInt8], _ cursor: Cursor, _ depth: Int = 0) -> String? {
    // Check offset sanity, and the depth, which keeps names from nesting too deep or going round.
    if cursor.offset + 1 >= buffer.count || depth >= dnsMaxRecursion { return nil }
    var res = ""
    let bsize = buffer.count
    while true {
        let ptr = cursor.offset
        var len = buffer.u8(ptr)
        if (len & 0xc0) != 0 {
            // A pointer to a name elsewhere in the datagram.
            if ptr + 1 >= bsize { return nil }
            let pointer = Cursor(((len & 0x3f) << 8) | buffer.u8(ptr + 1))
            guard let nested = decodeDnsName(buffer, pointer, depth + 1) else { return nil }
            if !res.isEmpty { res.append(".") }
            res.append(nested)
            cursor.offset += 2
            return res
        } else if len == 0 {
            // The end of the name.
            cursor.offset += 1
            break
        } else {
            len = len & 0x3f
            if len + cursor.offset + 1 >= bsize { return nil }
            if !res.isEmpty { res.append(".") }
            for at in (ptr + 1)...(ptr + len) {
                let c = buffer.u8(at)
                if (0x20...0x7f).contains(c) { res.unicodeScalars.append(Unicode.Scalar(UInt8(c))) } else { return nil }
            }
            cursor.offset += len + 1
        }
    }
    return res.isEmpty ? nil : res
}

/// DnsResource: a record of the datagram, with where its data starts.
private struct DnsResource {
    let name: String
    let type: Int
    let data: [UInt8]
    let dataOffset: Int
}

private func decodeResource(_ buffer: [UInt8], _ cursor: Cursor) -> DnsResource? {
    let bsize = buffer.count
    if cursor.offset + 1 >= bsize { return nil }
    guard let name = decodeDnsName(buffer, cursor) else { return nil }
    if cursor.offset + 10 >= bsize { return nil }
    let at = cursor.offset
    let type = buffer.u16(at)
    let rdlength = buffer.u16(at + 8)
    cursor.offset += 10
    if cursor.offset + rdlength > bsize { return nil }
    let dataOffset = cursor.offset
    cursor.offset += rdlength
    return DnsResource(name: name, type: type, data: Array(buffer[dataOffset..<(dataOffset + rdlength)]), dataOffset: dataOffset)
}

/// DnsRR_SRV: the port of a service and the host it runs on.
final class DnsSrv {
    let port: Int
    let hostname: String

    init(port: Int, hostname: String) {
        self.port = port
        self.hostname = hostname
    }
}

private func decodeSrv(_ buffer: [UInt8], _ rr: DnsResource) -> DnsSrv? {
    if rr.data.count < srvMinSize { return nil }
    guard let hostname = decodeDnsName(buffer, Cursor(rr.dataOffset + 6)) else { return nil }
    return DnsSrv(port: rr.data.u16(4), hostname: hostname)
}

/// DnsRR_TXT: the key=value strings asked for, and "path" always.
private func decodeTxt(_ rr: DnsResource, _ txtKeys: Set<String>) -> LinkedHashMap<String, String>? {
    let data = rr.data
    if data.count < 2 { return nil }
    var res = LinkedHashMap<String, String>()
    var it = 0
    while it < data.count {
        let valSize = data.u8(it)
        if valSize == 0 || it + valSize >= data.count { return nil }
        it += 1
        let itEnd = it + valSize
        let itEq = (it..<itEnd).first { data[$0] == UInt8(ascii: "=") } ?? itEnd
        if itEq > it && itEq < itEnd - 1 {
            let key = String(decoding: data[it..<itEq], as: UTF8.self)
            if txtKeys.contains(key) || key == "path" {
                res[key] = String(decoding: data[(itEq + 1)..<itEnd], as: UTF8.self)
            }
        }
        it = itEnd
    }
    return res
}

/// iOS: the TXT record the system's DNS-SD resolved a service with (Bonjour.swift), decoded as Orca decodes one of a reply.
func decodeTxtRecord(_ data: [UInt8], _ txtKeys: Set<String>) -> LinkedHashMap<String, String>? {
    decodeTxt(DnsResource(name: "", type: typeTxt, data: data, dataOffset: 0), txtKeys)
}

/// DnsSDPair: what a service's SRV and TXT records say.
final class DnsSdPair {
    var srv: DnsSrv?
    var txt: LinkedHashMap<String, String>?

    init(srv: DnsSrv? = nil, txt: LinkedHashMap<String, String>? = nil) {
        self.srv = srv
        self.txt = txt
    }
}

/// DnsMessage: the addresses and the services a datagram names.
final class DnsMessage {
    var a: InetAddress?
    var aaaa: InetAddress?

    /// DnsSDMap, a std::map, in the order of the names.
    private(set) var sdmap: [String: DnsSdPair] = [:]

    /// The names of [sdmap] in their order: String's compareTo(), by UTF-16 units.
    var sdmapNames: [String] { sdmap.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) } }

    private init() {}

    static let maxSize = 4096
    private static let maxAns = 30

    static func decode(_ buffer: [UInt8], _ txtKeys: Set<String>) -> DnsMessage? {
        let size = buffer.count
        if size < dnsHeaderSize + dnsQuestionMinSize || size > maxSize { return nil }
        let qdcount = buffer.u16(4)
        let ancount = buffer.u16(6)
        let rrcount = ancount + buffer.u16(8) + buffer.u16(10)
        if qdcount > 1 || ancount > maxAns { return nil }
        let res = DnsMessage()
        let cursor = Cursor(dnsHeaderSize)
        if qdcount == 1 {
            // DnsQuestion: its name, its type and its class, which the lookup does not look at.
            if decodeDnsName(buffer, cursor) != nil { cursor.offset += 4 }
        }
        for _ in 0..<rrcount {
            guard let rr = decodeResource(buffer, cursor) else { return nil }
            res.parse(buffer, rr, txtKeys)
        }
        return res
    }

    private func parse(_ buffer: [UInt8], _ rr: DnsResource, _ txtKeys: Set<String>) {
        switch rr.type {
        case typeA: if rr.data.count == ipv4Bytes { a = InetAddress.getByAddress(rr.data) }
        case typeAaaa: if rr.data.count == ipv6Bytes { aaaa = InetAddress.getByAddress(rr.data) }
        case typeSrv: if let srv = decodeSrv(buffer, rr) { pair(rr.name).srv = srv }
        case typeTxt: if let txt = decodeTxt(rr, txtKeys) { pair(rr.name).txt = txt }
        default: break
        }
    }

    /// getOrPut(): the pair of [name], made when there is none.
    private func pair(_ name: String) -> DnsSdPair {
        if let pair = sdmap[name] { return pair }
        let pair = DnsSdPair()
        sdmap[name] = pair
        return pair
    }
}

/// LookupSession::handle_receive(): the services of [serviceDn] a datagram
/// from [from] names with an SRV record, at the address its A record gives, or
/// its AAAA record, or the one it came from.
func lookupReplies(_ datagram: [UInt8], _ from: InetAddress, _ serviceDn: String, _ txtKeys: Set<String>) -> [BonjourReply] {
    guard let message = DnsMessage.decode(datagram, txtKeys) else { return [] }
    let ip = message.a ?? message.aaaa ?? from
    return message.sdmapNames.compactMap { name in
        guard let pair = message.sdmap[name], let srv = pair.srv else { return nil }
        let serviceName = stripServiceDn(name, serviceDn)
        if serviceName.isEmpty { return nil }
        return BonjourReply(ip: ip.hostAddress, port: srv.port, serviceName: serviceName, hostname: srv.hostname, txtData: pair.txt ?? [:])
    }
}

/// strip_service_dn(): the name of the service without the kind's domain, or nothing when it is not of that kind.
func stripServiceDn(_ serviceName: String, _ serviceDn: String) -> String {
    let name = Array(serviceName.utf16)
    let domain = Array(serviceDn.utf16)
    if name.count <= domain.count { return "" }
    // lastIndexOf() finds the domain at the end only when the name ends with it.
    let needle = name.count - domain.count
    if !name[needle...].elementsEqual(domain) { return "" }
    return String(decoding: name[..<(needle - 1)], as: UTF16.self)
}

/// BonjourRequest: the queries the lookup sends to the mDNS group.
enum BonjourRequest {
    static let mcastIp4 = InetAddress.getByAddress([224, 0, 0, 251])
    static let mcastIp6 = InetAddress.getByAddress([0xff, 0x02, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xfb])
    static let mcastPort = 5353

    /// make_PTR(): the services of _<service>._<protocol>.local, of any class.
    static func makePtr(_ service: String, _ protocolName: String) -> [UInt8]? {
        if service.utf16.count > 15 || protocolName.utf16.count > 15 { return nil }
        var data: [UInt8] = []
        // Query ID (zero for mDNS), flags, one question, no answer, authority or additional records.
        data += [0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0]
        data.append(UInt8(truncatingIfNeeded: service.utf16.count + 1))
        data.append(UInt8(ascii: "_"))
        data += usAscii(service)
        data.append(UInt8(truncatingIfNeeded: protocolName.utf16.count + 1))
        data.append(UInt8(ascii: "_"))
        data += usAscii(protocolName)
        // "local", its terminator, type PTR, class ANY.
        data += [5, UInt8(ascii: "l"), UInt8(ascii: "o"), UInt8(ascii: "c"), UInt8(ascii: "a"), UInt8(ascii: "l"), 0, 0, 0x0c, 0, 0xff]
        return data
    }

    /// toByteArray(US_ASCII): a character beyond ASCII becomes "?".
    private static func usAscii(_ text: String) -> [UInt8] {
        text.utf16.map { $0 < 0x80 ? UInt8($0) : UInt8(ascii: "?") }
    }
}

private let typeA = 0x1
private let typeAaaa = 0x1c
private let typeSrv = 0x21
private let typeTxt = 0x10
private let dnsMaxRecursion = 10
private let dnsHeaderSize = 12
private let dnsQuestionMinSize = 5
private let srvMinSize = 8
private let ipv4Bytes = 4
private let ipv6Bytes = 16
