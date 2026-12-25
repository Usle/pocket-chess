import Foundation
import SwiftUI

/// Drives the guest iPhone in Direct Match: owns the nearby link, feeds
/// snapshots into `NearbyGuestGame`, plays sounds and sends guest actions.
@MainActor
final class NearbyGuestController: ObservableObject {
    @Published var linkState: NearbyLinkState = .idle
    @Published var game = NearbyGuestGame()
    @Published var pairedDevices: [String] = []
    @Published var statusMessage: String?
    @Published var unsupportedReason: String?

    private var link: (any NearbyJoining)?
    private var lastEventKey = ""
    private var toastTask: Task<Void, Never>?

    var snapshot: MatchSnapshot? { game.snapshot }
    var isConnected: Bool { linkState == .connected }
    var isSupported: Bool { NearbyLinkFactory.isSupported }

    /// Human-readable status for the lobby and the reconnect banner.
    var linkMessage: String {
        switch linkState {
        case .idle:
            return "Not connected."
        case .starting:
            return "Starting the direct link. No Wi-Fi router or mobile data is used."
        case .waiting(let message):
            return message
        case .ready:
            return pairedDevices.isEmpty
                ? "No paired iPhone yet. Tap Pair Host iPhone first."
                : "Searching for the host iPhone… Keep the host's Direct Match screen open."
        case .connecting:
            return "Connecting to the host iPhone…"
        case .connected:
            return "Connected to the host iPhone."
        case .failed(let message):
            return message
        }
    }

    // MARK: - Lifecycle

    func start() {
        guard link == nil else { return }
        guard NearbyLinkFactory.isSupported, let link = NearbyLinkFactory.makeGuest() else {
            unsupportedReason = "Direct Match needs iPhone 12 or newer with iOS 26, and both iPhones need this app."
            linkState = .failed(unsupportedReason ?? "")
            return
        }
        self.link = link
        link.onStateChange = { [weak self] state in self?.handleState(state) }
        link.onEnvelope = { [weak self] envelope in self?.handle(envelope) }
        link.onDevicesChanged = { [weak self] names in self?.pairedDevices = names }
        link.start()
    }

    func retry() {
        guard let link else {
            start()
            return
        }
        link.retry()
    }

    func leave() {
        link?.onStateChange = nil
        link?.onEnvelope = nil
        link?.onDevicesChanged = nil
        link?.stop()
        link = nil
        linkState = .idle
        game = NearbyGuestGame()
        pairedDevices = []
        statusMessage = nil
        unsupportedReason = nil
        lastEventKey = ""
        toastTask?.cancel()
        toastTask = nil
    }

    private func handleState(_ state: NearbyLinkState) {
        linkState = state
        if case .failed(let message) = state {
            showToast(message)
        }
    }

    // MARK: - Host messages

    private func handle(_ envelope: ServerEnvelope) {
        switch envelope.type {
        case "snapshot":
            guard let snapshot = envelope.snapshot else { return }
            let hadSnapshot = game.snapshot != nil
            game.apply(snapshot)
            announce(previous: hadSnapshot, current: snapshot)
        case "error":
            if let message = envelope.message { showToast(message) }
        default:
            break
        }
    }

    private func announce(previous: Bool, current: MatchSnapshot) {
        guard let last = current.events.last else { return }
        let key = "\(current.gameNumber)|\(current.events.count)|\(last.notation)|\(last.title)|\(current.status.kind)"
        guard key != lastEventKey else { return }
        lastEventKey = key
        guard previous else { return }
        let settings = AppSettings.shared
        guard current.soundEnabled, settings.soundEnabled else { return }
        let name: String
        if current.status.isOver {
            name = current.status.kind == "checkmate" ? "checkmate" : "draw"
        } else if last.isCard {
            name = GameSession.soundName(forCard: last.cardID ?? "")
        } else if last.isCheck {
            name = "check"
        } else if last.notation.contains("x") {
            name = "capture"
        } else {
            name = "move"
        }
        SoundManager.shared.play(name, volume: settings.soundVolume)
    }

    private func showToast(_ message: String) {
        statusMessage = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            if self?.statusMessage == message { self?.statusMessage = nil }
        }
    }

    // MARK: - Guest actions

    func tap(_ square: Square) {
        guard isConnected else { return }
        let beforeSelected = game.selectedSquare
        let beforePromotion = game.showPromotion
        if let message = game.tap(square) {
            send(message)
            Haptics.impact(.light)
        } else if game.selectedSquare != beforeSelected || game.showPromotion != beforePromotion {
            Haptics.selection()
        }
    }

    func toggleFlip() {
        game.toggleFlip()
        Haptics.selection()
    }

    func choosePromotion(_ kind: PieceKind) {
        guard let message = game.choosePromotion(kind) else { return }
        send(message)
        Haptics.impact(.medium)
    }

    func cancelPromotion() {
        game.cancelPromotion()
        Haptics.selection()
    }

    func beginCard(_ cardID: String) {
        guard let message = game.beginCard(cardID) else { return }
        send(message)
        Haptics.impact(.medium)
    }

    func inputChoice(_ choice: String) {
        guard let message = game.inputChoice(choice) else { return }
        send(message)
        Haptics.selection()
    }

    func finishCard() {
        guard let message = game.finishCard() else { return }
        send(message)
        Haptics.selection()
    }

    func cancelCard() {
        guard let message = game.cancelCard() else { return }
        send(message)
        Haptics.selection()
    }

    func offerDraw() {
        guard let message = game.offerDraw() else { return }
        send(message)
        Haptics.selection()
    }

    func acceptDraw() {
        guard let message = game.acceptDraw() else { return }
        send(message)
        Haptics.selection()
    }

    func declineDraw() {
        guard let message = game.declineDraw() else { return }
        send(message)
        Haptics.selection()
    }

    func resign() {
        guard let message = game.resign() else { return }
        send(message)
        Haptics.notify(.warning)
    }

    private func send(_ message: ClientMessage) {
        guard isConnected else {
            showToast("Not connected to the host iPhone yet.")
            return
        }
        link?.send(message)
    }

    #if DEBUG
    /// Debug-only helpers used by the simulator screenshot workflow.
    func loadPreview(snapshot: MatchSnapshot, linkState: NearbyLinkState) {
        self.linkState = linkState
        lastEventKey = ""
        game.apply(snapshot)
    }

    func loadPreview(linkState: NearbyLinkState, devices: [String]) {
        self.linkState = linkState
        pairedDevices = devices
        unsupportedReason = nil
    }
    #endif
}
