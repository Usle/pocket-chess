import Foundation
import Network

/// Asks iOS for Local Network access by advertising and browsing a small
/// Bonjour service. iOS shows its permission alert the first time this runs
/// while the app is in the foreground. The same check then reports whether
/// access is allowed or denied.
///
/// Listening alone does not trigger the alert and can silently drop incoming
/// connections, so the host lobby runs this check every time a room opens.
final class LocalNetworkPermission {
    enum Status: Equatable {
        case checking
        case allowed
        case denied
        case unavailable

        var isAllowed: Bool { self == .allowed }
    }

    /// Must match the entry in Config/Info.plist under NSBonjourServices.
    static let serviceType = "_pocketchess._tcp"
    /// kDNSServiceErr_PolicyDenied, returned when Local Network is off.
    static let policyDeniedCode = -65_570

    private let queue = DispatchQueue(label: "gg.patch.pocketchess.local-network-permission")
    private let serviceName = "PocketChess-\(UUID().uuidString.prefix(6))"
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var completion: ((Status) -> Void)?
    private var finished = false
    private var timeoutWork: DispatchWorkItem?

    /// Starts the check. The callback runs on the main queue.
    func check(timeout: TimeInterval = 12, completion: @escaping (Status) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            self.stopInternal()
            self.completion = completion
            self.startOnQueue(timeout: timeout)
        }
    }

    func cancel() {
        queue.async { [weak self] in
            self?.stopInternal()
        }
    }

    // MARK: - Queue work

    private func startOnQueue(timeout: TimeInterval) {
        finished = false

        let listenerParameters = NWParameters(tls: nil, tcp: NWProtocolTCP.Options())
        listenerParameters.includePeerToPeer = false
        do {
            let listener = try NWListener(using: listenerParameters)
            listener.service = NWListener.Service(name: serviceName, type: Self.serviceType)
            listener.newConnectionHandler = { connection in connection.cancel() }
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .failed(let error), .waiting(let error):
                    if Self.isPolicyDenied(error) {
                        self.finish(.denied)
                    }
                default:
                    break
                }
            }
            self.listener = listener
            listener.start(queue: queue)
        } catch {
            finish(.unavailable)
            return
        }

        let browserParameters = NWParameters()
        browserParameters.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjour(type: Self.serviceType, domain: nil), using: browserParameters)
        browser.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .failed(let error), .waiting(let error):
                if Self.isPolicyDenied(error) {
                    self.finish(.denied)
                }
            default:
                break
            }
        }
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self else { return }
            if !results.isEmpty {
                self.finish(.allowed)
            }
        }
        self.browser = browser
        browser.start(queue: queue)

        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.finished else { return }
            self.finish(.unavailable)
        }
        timeoutWork = work
        queue.asyncAfter(deadline: .now() + timeout, execute: work)
    }

    private func finish(_ status: Status) {
        guard !finished else { return }
        finished = true
        timeoutWork?.cancel()
        timeoutWork = nil
        listener?.stateUpdateHandler = nil
        listener?.newConnectionHandler = nil
        listener?.cancel()
        listener = nil
        browser?.stateUpdateHandler = nil
        browser?.browseResultsChangedHandler = nil
        browser?.cancel()
        browser = nil
        let callback = completion
        completion = nil
        DispatchQueue.main.async {
            callback?(status)
        }
    }

    private func stopInternal() {
        finished = true
        timeoutWork?.cancel()
        timeoutWork = nil
        listener?.stateUpdateHandler = nil
        listener?.newConnectionHandler = nil
        listener?.cancel()
        listener = nil
        browser?.stateUpdateHandler = nil
        browser?.browseResultsChangedHandler = nil
        browser?.cancel()
        browser = nil
        completion = nil
    }

    private static func isPolicyDenied(_ error: NWError) -> Bool {
        if case .dns(let code) = error {
            return Int(code) == policyDeniedCode || "\(error)".contains("PolicyDenied")
        }
        return "\(error)".contains("PolicyDenied")
    }
}
