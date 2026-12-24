import Foundation
import CryptoKit

// MARK: - WebSocket framing (RFC 6455), independent of Network.framework for testing

struct WebSocketFrame: Equatable {
    let fin: Bool
    let opcode: UInt8
    let payload: Data

    var text: String? { String(data: payload, encoding: .utf8) }
    var isClose: Bool { opcode == 0x8 }
    var isPing: Bool { opcode == 0x9 }
    var isPong: Bool { opcode == 0xA }
    var isText: Bool { opcode == 0x1 }
    var isContinuation: Bool { opcode == 0x0 }
}

enum WebSocketCodec {
    static let handshakeGUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

    /// Sec-WebSocket-Accept value for a client's Sec-WebSocket-Key.
    static func acceptKey(for clientKey: String) -> String {
        let digest = Insecure.SHA1.hash(data: Data((clientKey + handshakeGUID).utf8))
        return Data(digest).base64EncodedString()
    }

    static func textFrame(_ text: String) -> Data {
        encode(opcode: 0x1, payload: Data(text.utf8))
    }

    static func closeFrame(code: UInt16 = 1000) -> Data {
        encode(opcode: 0x8, payload: Data([UInt8(code >> 8), UInt8(code & 0xFF)]))
    }

    static func pongFrame(_ payload: Data = Data()) -> Data {
        encode(opcode: 0xA, payload: payload)
    }

    /// Server-to-client frames are never masked.
    static func encode(opcode: UInt8, payload: Data) -> Data {
        var frame = Data()
        frame.append(0x80 | (opcode & 0x0F))
        let count = payload.count
        if count < 126 {
            frame.append(UInt8(count))
        } else if count <= 0xFFFF {
            frame.append(126)
            frame.append(UInt8((count >> 8) & 0xFF))
            frame.append(UInt8(count & 0xFF))
        } else {
            frame.append(127)
            var length = UInt64(count)
            var bytes: [UInt8] = []
            for _ in 0..<8 {
                bytes.append(UInt8(length & 0xFF))
                length >>= 8
            }
            frame.append(contentsOf: bytes.reversed())
        }
        frame.append(payload)
        return frame
    }

    /// Removes one complete frame from the front of `buffer`.
    /// Returns nil when more bytes are needed. Handles masked and unmasked frames.
    static func decodeOne(from buffer: inout Data) -> WebSocketFrame? {
        guard buffer.count >= 2 else { return nil }
        let bytes = [UInt8](buffer)
        let first = bytes[0]
        let second = bytes[1]
        let fin = (first & 0x80) != 0
        let opcode = first & 0x0F
        let masked = (second & 0x80) != 0
        var length = Int(second & 0x7F)
        var offset = 2
        if length == 126 {
            guard bytes.count >= 4 else { return nil }
            length = Int(bytes[2]) << 8 | Int(bytes[3])
            offset = 4
        } else if length == 127 {
            guard bytes.count >= 10 else { return nil }
            var value: UInt64 = 0
            for index in 0..<8 {
                value = (value << 8) | UInt64(bytes[2 + index])
            }
            guard value <= 2_000_000 else {
                buffer.removeAll()
                return nil
            }
            length = Int(value)
            offset = 10
        }
        let maskLength = masked ? 4 : 0
        let total = offset + maskLength + length
        guard bytes.count >= total else { return nil }
        var payload = Data(bytes[(offset + maskLength)..<total])
        if masked {
            let mask = [bytes[offset], bytes[offset + 1], bytes[offset + 2], bytes[offset + 3]]
            var unmasked = [UInt8](payload)
            for index in 0..<unmasked.count {
                unmasked[index] ^= mask[index % 4]
            }
            payload = Data(unmasked)
        }
        buffer.removeFirst(total)
        return WebSocketFrame(fin: fin, opcode: opcode, payload: payload)
    }

    /// Builds a masked client frame. Used by tests and local debugging tools.
    static func maskedFrame(opcode: UInt8, payload: Data, mask: [UInt8] = [0x37, 0xFA, 0x21, 0x3D]) -> Data {
        var frame = Data()
        frame.append(0x80 | (opcode & 0x0F))
        let count = payload.count
        if count < 126 {
            frame.append(0x80 | UInt8(count))
        } else if count <= 0xFFFF {
            frame.append(0x80 | 126)
            frame.append(UInt8((count >> 8) & 0xFF))
            frame.append(UInt8(count & 0xFF))
        } else {
            frame.append(0x80 | 127)
            var length = UInt64(count)
            var bytes: [UInt8] = []
            for _ in 0..<8 {
                bytes.append(UInt8(length & 0xFF))
                length >>= 8
            }
            frame.append(contentsOf: bytes.reversed())
        }
        frame.append(contentsOf: mask)
        var masked = [UInt8](payload)
        for index in 0..<masked.count {
            masked[index] ^= mask[index % 4]
        }
        frame.append(contentsOf: masked)
        return frame
    }
}

// MARK: - HTTP request head parsing

struct HTTPRequestHead: Equatable {
    let method: String
    let path: String
    let headers: [String: String]

    var isWebSocketUpgrade: Bool {
        (headers["upgrade"] ?? "").lowercased().contains("websocket")
    }

    var webSocketKey: String? { headers["sec-websocket-key"] }
}

enum HTTPParser {
    static let headerSeparator = Data([13, 10, 13, 10])
    static let maxHeadSize = 16_384

    static func headerTerminator(in data: Data) -> Range<Data.Index>? {
        data.range(of: headerSeparator)
    }

    static func parseHead(_ data: Data) -> HTTPRequestHead? {
        guard let range = headerTerminator(in: data),
              let text = String(data: data.subdata(in: 0..<range.lowerBound), encoding: .utf8) else {
            return nil
        }
        let lines = text.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[key] = value
        }
        let rawTarget = String(parts[1])
        let path = rawTarget.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? rawTarget
        return HTTPRequestHead(method: String(parts[0]).uppercased(), path: path, headers: headers)
    }
}

// MARK: - Static web asset serving

struct StaticResponse: Equatable {
    let status: Int
    let reason: String
    let contentType: String
    let body: Data

    var isSuccess: Bool { (200..<300).contains(status) }
}

enum StaticWebServer {
    static let allowedAssetFolders: Set<String> = ["audio", "board", "cards", "pieces", "ui"]

    static let mimeTypes: [String: String] = [
        "html": "text/html; charset=utf-8",
        "css": "text/css; charset=utf-8",
        "js": "application/javascript; charset=utf-8",
        "json": "application/json; charset=utf-8",
        "png": "image/png",
        "jpg": "image/jpeg",
        "jpeg": "image/jpeg",
        "svg": "image/svg+xml",
        "ico": "image/x-icon",
        "wav": "audio/wav",
        "mp3": "audio/mpeg",
    ]

    static func contentType(forPath path: String) -> String {
        let ext = (path as NSString).pathExtension.lowercased()
        return mimeTypes[ext] ?? "application/octet-stream"
    }

    static func response(forMethod method: String, path rawPath: String, webRoot: URL?) -> StaticResponse {
        if method != "GET" && method != "HEAD" {
            return StaticResponse(status: 405, reason: "Method Not Allowed", contentType: "text/plain; charset=utf-8",
                                  body: Data("Method not allowed".utf8))
        }
        let decoded = rawPath.removingPercentEncoding ?? rawPath
        if decoded.contains("..") || decoded.contains("\\") || decoded.contains("\0") {
            return notFound()
        }
        if decoded == "/" || decoded.hasPrefix("/join/") || decoded == "/index.html" || decoded == "/opponent.html" {
            return serve(relativePath: "opponent.html", webRoot: webRoot)
        }
        if decoded == "/healthz" {
            return StaticResponse(status: 200, reason: "OK", contentType: "text/plain; charset=utf-8",
                                  body: Data("ok".utf8))
        }
        if decoded == "/favicon.ico" {
            return StaticResponse(status: 204, reason: "No Content", contentType: "image/x-icon", body: Data())
        }
        if decoded.hasPrefix("/assets/") {
            let relative = String(decoded.dropFirst("/assets/".count))
            let parts = relative.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
            guard parts.count == 2, allowedAssetFolders.contains(parts[0]) else {
                return notFound()
            }
            let fileName = parts[1]
            let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
            guard !fileName.isEmpty, fileName.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
                return notFound()
            }
            return serve(relativePath: "\(parts[0])/\(fileName)", webRoot: webRoot)
        }
        return notFound()
    }

    private static func serve(relativePath: String, webRoot: URL?) -> StaticResponse {
        guard let webRoot else { return notFound() }
        let fileURL = webRoot.appendingPathComponent(relativePath)
        guard let data = try? Data(contentsOf: fileURL) else { return notFound() }
        return StaticResponse(status: 200, reason: "OK", contentType: contentType(forPath: relativePath), body: data)
    }

    private static func notFound() -> StaticResponse {
        StaticResponse(status: 404, reason: "Not Found", contentType: "text/plain; charset=utf-8",
                       body: Data("Not found".utf8))
    }
}

// MARK: - Web root lookup

enum WebAssetsLocator {
    /// The WebAssets folder reference is copied into the app bundle as a folder.
    static var rootURL: URL? {
        if let url = Bundle.main.url(forResource: "WebAssets", withExtension: nil) {
            return url
        }
        if let url = Bundle.main.resourceURL?.appendingPathComponent("WebAssets"),
           FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        return nil
    }
}
