import Foundation
import Darwin
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// One reachable local address of this device.
struct NetworkAddress: Identifiable, Hashable {
    let interface: String
    let address: String
    let family: String

    var id: String { "\(interface)-\(address)" }

    /// Best-effort guess that this address belongs to a Personal Hotspot or
    /// another peer-to-peer link. Apple does not expose a public hotspot API.
    var isLikelyHotspot: Bool {
        interface.hasPrefix("bridge") || interface.hasPrefix("ap") || address.hasPrefix("172.20.10.")
    }

    var isWiFi: Bool { interface.hasPrefix("en") }

    /// Host part for use inside a URL (IPv6 needs brackets).
    var urlHost: String { family == "IPv6" ? "[\(address)]" : address }
}

enum NetworkInfo {
    /// Every active, non-loopback IPv4/IPv6 address, ordered with the most
    /// useful Wi-Fi IPv4 address first.
    static func addresses() -> [NetworkAddress] {
        var results: [NetworkAddress] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            let flags = Int32(current.pointee.ifa_flags)
            let name = String(cString: current.pointee.ifa_name)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            if isUp, !isLoopback, let address = current.pointee.ifa_addr {
                let family = Int32(address.pointee.sa_family)
                if family == AF_INET || family == AF_INET6 {
                    var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    let length = socklen_t(address.pointee.sa_len)
                    let code = getnameinfo(address, length, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
                    if code == 0 {
                        let text = String(cString: host)
                        let lower = text.lowercased()
                        let linkLocal = lower.hasPrefix("fe80")
                        if family == AF_INET || !linkLocal {
                            let familyName = family == AF_INET ? "IPv4" : "IPv6"
                            let entry = NetworkAddress(interface: name, address: text, family: familyName)
                            if !results.contains(entry) {
                                results.append(entry)
                            }
                        }
                    }
                }
            }
            cursor = current.pointee.ifa_next
        }
        return results.sorted { rank($0) < rank($1) }
    }

    private static func rank(_ entry: NetworkAddress) -> Int {
        var score = 50
        if entry.family == "IPv4" { score -= 12 }
        if entry.interface == "en0" {
            score -= 20
        } else if entry.interface.hasPrefix("en") {
            score -= 15
        } else if entry.isLikelyHotspot {
            score -= 8
        }
        return score
    }

    static func preferredIPv4() -> NetworkAddress? {
        addresses().first { $0.family == "IPv4" }
    }

    /// URL that opens the join page for a room on the given port.
    static func joinURL(for address: NetworkAddress, port: UInt16, room: String) -> String {
        "http://\(address.urlHost):\(port)/join/\(room)"
    }

    /// A Wi-Fi QR payload the iPhone Camera app understands.
    static func wifiQRPayload(ssid: String, password: String, security: String = "WPA") -> String {
        let escapedSSID = ssid.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: ":", with: "\\:")
        let escapedPassword = password.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: ":", with: "\\:")
        return "WIFI:T:\(security);S:\(escapedSSID);P:\(escapedPassword);;"
    }
}

enum QRCodeGenerator {
    static func image(from string: String, scale: CGFloat = 12) -> UIImage? {
        guard !string.isEmpty else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let transformed = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext()
        guard let cgImage = context.createCGImage(transformed, from: transformed.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
