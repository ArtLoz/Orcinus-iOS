// Port of :network:printhost PrintHostDiscoveryTest.kt of the Android version.

import CoreModel
@testable import NetworkPrintHost
import Testing

@Suite struct PrintHostDiscoveryTests {
    @Test func bonjourFindsAnOctoPrintServiceWithItsAddressPortHostAndVersion() throws {
        let reply = header(answers: 1, additional: 3) +
            record(name("_octoprint", "_tcp", "local"), type: 12, data: name("octopi", "_octoprint", "_tcp", "local")) +
            record(
                name("octopi", "_octoprint", "_tcp", "local"),
                type: 0x21,
                data: bytes(0, 0, 0, 0, 0x13, 0x88) + name("octopi", "local")
            ) +
            record(name("octopi", "_octoprint", "_tcp", "local"), type: 0x10, data: txt("path=/octo", "version=1.9.3", "api=0.1")) +
            record(name("octopi", "local"), type: 1, data: bytes(192, 168, 8, 50))

        let replies = lookupReplies(reply, try #require(InetAddress.getByName("192.168.8.2")), "_octoprint._tcp.local", ["version", "model"])

        #expect(replies == [BonjourReply(ip: "192.168.8.50", port: 5000, serviceName: "octopi", hostname: "octopi.local", txtData: ["path": "/octo", "version": "1.9.3"])])
        #expect(replies.first?.fullAddress == "192.168.8.50:5000/octo")
        // A service of another kind is not one of OctoPrint's.
        #expect(lookupReplies(reply, try #require(InetAddress.getByName("192.168.8.2")), "_http._tcp.local", []).isEmpty)
    }

    @Test func theCrealityScanAsksWhatCxmdnsAsks() {
        // mdns_services_query: _services._dns-sd._udp.local., PTR, the unicast-response bit, class IN.
        #expect(
            CrealityHostDiscovery.servicesQuery.map { String(format: "%02x", $0) }.joined()
                == "000000000001000000000000095f7365727669636573075f646e732d7364045f756470056c6f63616c00000c8001"
        )
    }

    /// iOS: the addresses a scan asks one by one, without the multicast entitlement.
    @Test func aScanAsksEveryOtherAddressOfTheNetwork() throws {
        func neighbours(_ address: String, _ mask: UInt32) throws -> [String] {
            Ipv4Network(address: try #require(InetAddress.getByName(address)), mask: mask).neighbours.map(\.hostAddress)
        }
        let home = try neighbours("192.168.1.66", 0xffff_ff00)
        #expect(home.count == 253)
        #expect(home.first == "192.168.1.1" && home.last == "192.168.1.254")
        #expect(!home.contains("192.168.1.66"))
        #expect(try neighbours("172.20.10.2", 0xffff_fff0).count == 13)
        #expect(try neighbours("10.0.2.5", 0xffff_fc00).count == 1021)
        // A larger network: the addresses near the device's own.
        let large = try neighbours("10.1.2.3", 0xff00_0000)
        #expect(large.count == 253 && large.first == "10.1.2.1")
        #expect(try neighbours("10.1.2.3", 0xffff_ffff).isEmpty)
    }

    @Test func theCrealityScanReadsTheServiceTypeAK2PlusAnswersWith() throws {
        // What the K2 Plus at 192.168.8.186 answered the query of the scan.
        let reply = hex(
            "000084000001000100000000095f7365727669636573075f646e732d7364045f756470056c6f63616c00000c8001" +
                "c00c000c00010000000a001b185f437265616c6974792d3333373231373238303644463844c01e"
        )
        var found: [CrealityHostDiscovery.Found] = []

        CrealityHostDiscovery.machineInfo(reply, try #require(InetAddress.getByName("192.168.8.186")), CrealityHostDiscovery.prefixes, &found)

        #expect(found.map { "\($0.ip) \($0.type)" } == ["192.168.8.186 _Creality-3372172806DF8D._udp.local."])
        #expect(CrealityHostDiscovery.hostnameFromService(try #require(found.first).type) == "K2-DF8D")
        // Another device's reply lists its own types, which are not Creality's.
        let other = hex(
            "000084000001000200000000095f7365727669636573075f646e732d7364045f756470056c6f63616c00000c8001" +
                "c00c000c00010000000a00160e5f6170706c652d6d6f6264657632045f746370c023c00c000c00010000000a00110e5f72656d6f746570616972696e67c049"
        )
        CrealityHostDiscovery.machineInfo(other, try #require(InetAddress.getByName("192.168.8.5")), CrealityHostDiscovery.prefixes, &found)
        #expect(found.count == 1)
    }

    private func bytes(_ values: Int...) -> [UInt8] { values.map { UInt8(truncatingIfNeeded: $0) } }

    private func hex(_ text: String) -> [UInt8] {
        let digits = Array(text.utf8)
        return stride(from: 0, to: digits.count, by: 2).map { UInt8(String(decoding: digits[$0..<($0 + 2)], as: UTF8.self), radix: 16)! }
    }

    private func header(answers: Int, additional: Int) -> [UInt8] { bytes(0, 0, 0x84, 0, 0, 0, 0, answers, 0, 0, 0, additional) }

    private func name(_ labels: String...) -> [UInt8] {
        labels.reduce([UInt8]()) { out, label in out + [UInt8(label.utf8.count)] + Array(label.utf8) } + [0]
    }

    private func txt(_ entries: String...) -> [UInt8] {
        entries.reduce([UInt8]()) { out, entry in out + [UInt8(entry.utf8.count)] + Array(entry.utf8) }
    }

    private func record(_ name: [UInt8], type: Int, data: [UInt8]) -> [UInt8] {
        name + bytes(0, type, 0x80, 1, 0, 0, 0, 120, data.count >> 8, data.count & 0xff) + data
    }
}
