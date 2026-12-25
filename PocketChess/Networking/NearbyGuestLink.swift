#if canImport(WiFiAware) && !targetEnvironment(simulator)
import Foundation
import Network
import WiFiAware

/// Guest side of Direct Match. Browses for the paired host iPhone over
/// Wi-Fi Aware, opens a typed JSON connection and exchanges the same
/// hello/snapshot/error and intent messages as the Safari guest.
@available(iOS 26.0, *)
@MainActor
final class NearbyGuestLink: NearbyJoining {
    var onStateChange: (@MainActor (NearbyLinkState) -> Void)?
    var onEnvelope: (@MainActor (ServerEnvelope) -> Void)?
    var onDevicesChanged: (@MainActor ([String]) -> Void)?

    private typealias GuestConnection = NetworkConnection<Coder<ClientMessage, ServerEnvelope, NetworkJSONCoder>>

    private var running = false
    private var generation = 0
    private var browserTask: Task<Void, Never>?
    private var receiveTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var pairedTask: Task<Void, Never>?
    private var connection: GuestConnection?
    private var pairedNames: [String] = []
    private var outbox: [ClientMessage] = []
    private var sending = false

    // MARK: - Lifecycle

    func start() {
        stopInternal()
        running = true
        publish(.starting)
        startPairedObserver()
        startBrowser()
    }

    func stop() {
        stopInternal()
        publish(.idle)
    }

    func retry() {
        guard running else { return }
        generation += 1
        browserTask?.cancel()
        browserTask = nil
        dropConnection()
        publish(.starting)
        scheduleBrowse(after: 0.05)
    }

    private func stopInternal() {
        running = false
        generation += 1
        retryTask?.cancel()
        retryTask = nil
        browserTask?.cancel()
        browserTask = nil
        pairedTask?.cancel()
        pairedTask = nil
        dropConnection()
    }

    private func dropConnection() {
        receiveTask?.cancel()
        receiveTask = nil
        outbox.removeAll()
        sending = false
        connection = nil
    }

    private func publish(_ state: NearbyLinkState) {
        onStateChange?(state)
    }

    // MARK: - Paired devices

    private func startPairedObserver() {
        pairedTask?.cancel()
        pairedTask = Task { [weak self] in
            do {
                for try await devices in WAPairedDevice.allDevices {
                    guard !Task.isCancelled, let self, self.running else { return }
                    let names = devices.values.map(Self.deviceName).sorted()
                    let changed = names != self.pairedNames
                    self.pairedNames = names
                    self.onDevicesChanged?(names)
                    if changed, self.connection == nil {
                        // A host iPhone is paired now. Look for it again.
                        self.scheduleBrowse(after: 0.4)
                    }
                }
            } catch {
                // The browser reports errors when Wi-Fi Aware is not available.
            }
        }
    }

    private nonisolated static func deviceName(_ device: WAPairedDevice) -> String {
        if let name = device.name, !name.isEmpty { return name }
        if let pairing = device.pairingInfo {
            if let name = pairing.pairingName, !name.isEmpty { return name }
            if let vendor = pairing.vendorName, !vendor.isEmpty { return vendor }
        }
        return "iPhone"
    }

    // MARK: - Browse and connect

    private func startBrowser() {
        guard running, connection == nil else { return }
        browserTask?.cancel()
        generation += 1
        let gen = generation
        publish(.ready)
        browserTask = Task { [weak self] in
            guard let self else { return }
            let browser = NetworkBrowser(
                for: .wifiAware(.connecting(to: .allPairedDevices, from: .pocketChessSubscribable))
            )
            .onStateUpdate { [weak self] _, state in
                Task { @MainActor in
                    guard let self, gen == self.generation else { return }
                    if case .failed(let error) = state {
                        self.handleBrowseFailure(error, generation: gen)
                    }
                }
            }
            do {
                let endpoint = try await browser.run { endpoints in
                    if let first = endpoints.first {
                        return .finish(first)
                    }
                    return .continue
                }
                guard !Task.isCancelled, gen == self.generation, self.running else { return }
                self.connect(to: endpoint)
            } catch {
                guard !Task.isCancelled else { return }
                self.handleBrowseFailure(error, generation: gen)
            }
        }
    }

    private func handleBrowseFailure(_ error: Error, generation gen: Int) {
        guard running, gen == generation else { return }
        browserTask?.cancel()
        browserTask = nil
        let info = NearbyErrorInfo(error)
        if info.retryable {
            publish(.waiting(info.message))
            scheduleBrowse(after: 2.5)
        } else {
            publish(.failed(info.message))
        }
    }

    private func scheduleBrowse(after delay: Double) {
        guard running else { return }
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            guard !Task.isCancelled, let self, self.running, self.connection == nil else { return }
            self.startBrowser()
        }
    }

    private func connect(to endpoint: WAEndpoint) {
        publish(.connecting)
        dropConnection()
        let newConnection = NetworkConnection(
            to: endpoint,
            using: .parameters {
                Coder(receiving: ServerEnvelope.self, sending: ClientMessage.self, using: NetworkJSONCoder()) {
                    TCP()
                }
            }
            .wifiAware { $0.performanceMode = .bulk }
            .serviceClass(.bestEffort)
        )
        .onStateUpdate { [weak self] changed, state in
            Task { @MainActor in
                self?.connectionStateChanged(state, for: changed)
            }
        }
        connection = newConnection
        // send() queues the message until the connection is ready.
        enqueue(ClientMessage.nearby("join"))
        receiveTask = Task { [weak self] in
            do {
                for try await (envelope, _) in newConnection.messages {
                    guard !Task.isCancelled else { return }
                    self?.onEnvelope?(envelope)
                }
            } catch {
                // The host left or the link closed.
            }
            self?.connectionClosed(newConnection)
        }
    }

    private func connectionStateChanged(_ state: GuestConnection.State, for changed: GuestConnection) {
        guard let active = connection, active === changed else { return }
        switch state {
        case .ready:
            publish(.connected)
        case .failed(let error):
            failConnection(error, for: changed)
        case .cancelled:
            connectionClosed(changed)
        default:
            break
        }
    }

    private func failConnection(_ error: Error, for changed: GuestConnection) {
        guard let active = connection, active === changed else { return }
        let info = NearbyErrorInfo(error)
        dropConnection()
        if info.retryable {
            publish(.waiting(info.message))
            scheduleBrowse(after: 2.0)
        } else {
            publish(.failed(info.message))
        }
    }

    private func connectionClosed(_ changed: GuestConnection) {
        guard let active = connection, active === changed else { return }
        dropConnection()
        if running {
            publish(.waiting("Connection lost. Searching for the host iPhone again…"))
            scheduleBrowse(after: 2.0)
        }
    }

    // MARK: - Sending

    func send(_ message: ClientMessage) {
        enqueue(message)
    }

    private func enqueue(_ message: ClientMessage) {
        guard running, connection != nil else { return }
        outbox.append(message)
        pumpOutbox()
    }

    private func pumpOutbox() {
        guard !sending, let active = connection, !outbox.isEmpty else { return }
        let next = outbox.removeFirst()
        sending = true
        Task { [weak self] in
            do {
                try await active.send(next)
            } catch {
                if let self, let current = self.connection, current === active {
                    self.outbox.removeAll()
                }
            }
            guard let self else { return }
            self.sending = false
            if let current = self.connection, current === active {
                self.pumpOutbox()
            }
        }
    }
}

#endif
