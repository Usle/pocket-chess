import Foundation
import Network
#if canImport(WiFiAware) && !targetEnvironment(simulator)
import WiFiAware
#endif

/// State of the direct iPhone-to-iPhone link used by Direct Match.
enum NearbyLinkState: Equatable {
    case idle
    case starting
    /// Not ready yet; the message tells the user what to do (for example: pair first).
    case waiting(String)
    /// Host: publishing the service. Guest: browsing for paired host iPhones.
    case ready
    case connecting
    case connected
    case failed(String)
}

enum NearbyService {
    /// Fully qualified Wi-Fi Aware service name. It must match the key under
    /// WiFiAwareServices in Config/Info.plist exactly.
    static let serviceName = "_pocketchess._tcp"
}

/// Host side of a direct match: publishes the Wi-Fi Aware service and moves
/// JSON messages to and from one paired iPhone. All members run on the main actor.
@MainActor
protocol NearbyHosting: AnyObject {
    var onStateChange: (@MainActor (NearbyLinkState) -> Void)? { get set }
    var onGuestJoined: (@MainActor () -> Void)? { get set }
    var onGuestLeft: (@MainActor () -> Void)? { get set }
    var onMessage: (@MainActor (String) -> Void)? { get set }
    var onDevicesChanged: (@MainActor ([String]) -> Void)? { get set }
    func start(roomCode: String)
    func stop()
    func retry()
    func send(_ text: String)
    func sendError(_ message: String)
}

/// Guest side of a direct match: discovers the paired host iPhone and keeps
/// a typed message connection to it. All members run on the main actor.
@MainActor
protocol NearbyJoining: AnyObject {
    var onStateChange: (@MainActor (NearbyLinkState) -> Void)? { get set }
    var onEnvelope: (@MainActor (ServerEnvelope) -> Void)? { get set }
    var onDevicesChanged: (@MainActor ([String]) -> Void)? { get set }
    func start()
    func stop()
    func retry()
    func send(_ message: ClientMessage)
}

enum NearbyLinkFactory {
    /// True only on an iPhone 12 or newer with iOS 26 where Wi-Fi Aware works.
    /// The simulator has no Wi-Fi Aware radio.
    static var isSupported: Bool {
        #if canImport(WiFiAware) && !targetEnvironment(simulator)
        if #available(iOS 26.0, *) {
            return WACapabilities.supportedFeatures.contains(.wifiAware)
        }
        #endif
        return false
    }

    @MainActor
    static func makeHost() -> (any NearbyHosting)? {
        #if canImport(WiFiAware) && !targetEnvironment(simulator)
        if #available(iOS 26.0, *) {
            return NearbyHostTransport()
        }
        #endif
        return nil
    }

    @MainActor
    static func makeGuest() -> (any NearbyJoining)? {
        #if canImport(WiFiAware) && !targetEnvironment(simulator)
        if #available(iOS 26.0, *) {
            return NearbyGuestLink()
        }
        #endif
        return nil
    }
}

extension ClientMessage {
    /// Short factory for guest messages on the direct link (no room code needed).
    static func nearby(_ type: String, from: Int? = nil, to: Int? = nil, promotion: String? = nil,
                       square: Int? = nil, choice: String? = nil, cardID: String? = nil) -> ClientMessage {
        ClientMessage(type: type, room: nil, from: from, to: to, promotion: promotion, square: square,
                      choice: choice, cardID: cardID)
    }
}

#if canImport(WiFiAware) && !targetEnvironment(simulator)

/// Turns Wi-Fi Aware and Network errors into short, plain messages for the lobby.
@available(iOS 26.0, *)
struct NearbyErrorInfo {
    let message: String
    let retryable: Bool

    init(_ error: Error) {
        let wa: WAError?
        if let direct = error as? WAError {
            wa = direct
        } else if let network = error as? NWError {
            wa = network.wifiAware
        } else {
            wa = nil
        }
        guard let wa else {
            message = error.localizedDescription
            retryable = true
            return
        }
        switch wa {
        case .noPairedDevices:
            message = "Pair the two iPhones first. Keep both apps open and close together."
            retryable = true
        case .entitlementMissing:
            message = "This app copy is not signed with the Wi-Fi Aware permission. Sign it with the Wi-Fi Aware capability, or use Host Match on Wi-Fi or hotspot."
            retryable = false
        case .wifiAwareUnsupported:
            message = "This iPhone does not support Wi-Fi Aware. Direct Match needs iPhone 12 or newer with iOS 26."
            retryable = false
        case .publisherTimeout, .subscriberTimeout:
            message = "The other iPhone did not answer yet. Keep both apps open and close together."
            retryable = true
        case .serviceAlreadyPublishing, .serviceAlreadySubscribing:
            message = "The direct link is restarting…"
            retryable = true
        case .connectionFailed, .connectionTerminated, .connectionIdleTimeout:
            message = "The direct link closed. Trying again…"
            retryable = true
        case .noRadioResources:
            message = "Wi-Fi is busy right now. Turn Wi-Fi on and try again."
            retryable = true
        default:
            message = "Direct link error: \(wa.localizedDescription)"
            retryable = true
        }
    }
}

@available(iOS 26.0, *)
extension WAPublishableService {
    static var pocketChessPublishable: WAPublishableService {
        allServices[NearbyService.serviceName]!
    }
}

@available(iOS 26.0, *)
extension WASubscribableService {
    static var pocketChessSubscribable: WASubscribableService {
        allServices[NearbyService.serviceName]!
    }
}

#endif
