import SwiftUI
import UIKit

enum SessionError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

/// The single source of truth for navigation and the active game. It drives
/// local games, the AI opponent and the authoritative online host, and keeps
/// the browser guest synchronized through snapshots.
@MainActor
final class GameSession: ObservableObject {
    enum Screen: Equatable {
        case menu
        case aiSetup
        case powerSetup
        case hostLobby
        case nearbySetup
        case nearbyHostLobby
        case nearbyGuest
        case game
        case cards
        case deck
        case settings
    }

    enum PlayMode: Equatable {
        case idle
        case localStandard
        case ai(AIDifficulty)
        case localPower
        case onlineStandard
        case onlinePower
    }

    // MARK: - Published state

    @Published var screen: Screen = .menu
    @Published var mode: PlayMode = .idle
    @Published var standardGame: ChessGame?
    @Published var powerGame: PowerChessGame?

    // Board interaction
    @Published var selectedSquare: Square?
    @Published var legalTargets: [Move] = []
    @Published var promotionChoices: [Move] = []
    @Published var showPromotion = false
    @Published var lastMoveSquares: [Square] = []
    @Published var statusMessage: String?
    @Published var aiThinking = false
    @Published var playerColor: ChessColor = .white

    // Hosting and online match
    @Published var roomCode = ""
    @Published var joinURLs: [String] = []
    @Published var primaryJoinURL: String?
    @Published var qrImage: UIImage?
    @Published var wifiQRImage: UIImage?
    @Published var wifiQRMessage: String?
    @Published var hostAddresses: [NetworkAddress] = []
    /// Debug preview hook: when set, the card collection opens the inspector for this card.
    @Published var previewInspectedCard: PowerCard?
    @Published var guestConnected = false
    @Published var serverRunning = false
    @Published var serverError: String?
    @Published var serverNotice: String?
    @Published var localNetworkStatus: LocalNetworkPermission.Status = .unavailable
    @Published var selectedJoinAddressID: String?
    @Published var hostPort: UInt16 = 0
    @Published var whiteMs = 600_000
    @Published var blackMs = 600_000
    @Published var hostGameNumber = 1
    @Published var drawOfferBy: ChessColor?

    // Direct Match (Wi-Fi Aware, no network needed)
    @Published var nearbyHostLinkState: NearbyLinkState = .idle
    @Published var nearbyHostDevices: [String] = []
    @Published private(set) var isNearbyHost = false

    // Visual effects, hints and board view
    @Published private(set) var effect: BoardEffect?
    @Published private(set) var hintMove: Move?
    @Published private(set) var hintLabel: String?
    @Published private(set) var hintThinking = false
    @Published private(set) var manualFlip = false

    private(set) var hostingMode: MatchMode?
    private var matchStarted = false
    private var snapshotRevision = 0
    private var qrURL: String?
    private var server: MatchServer?
    private var nearbyServer: (any NearbyHosting)?
    let nearbyGuest = NearbyGuestController()
    private let localNetworkPermission = LocalNetworkPermission()
    private var clockTimer: Timer?
    private var lastClockDate: Date?
    private var aiTask: Task<Void, Never>?
    private var effectCounter = 0
    private var hintTask: Task<Void, Never>?

    // MARK: - Derived state

    var activeStatus: GameStatus? {
        standardGame?.status ?? powerGame?.status
    }

    var activeSide: ChessColor {
        standardGame?.sideToMove ?? powerGame?.sideToMove ?? .white
    }

    var isOnline: Bool {
        switch mode {
        case .onlineStandard, .onlinePower: return true
        default: return false
        }
    }

    var isPower: Bool {
        powerGame != nil
    }

    /// True when this iPhone can host or join a Direct Match (Wi-Fi Aware).
    var nearbySupported: Bool { NearbyLinkFactory.isSupported }

    /// Name the host shows for the opponent in snapshots and player strips.
    var guestDisplayName: String { isNearbyHost ? "Guest (iPhone)" : "Guest (Safari)" }

    /// True when the active host link can carry messages to the guest.
    private var onlineLinkReady: Bool { isNearbyHost ? nearbyServer != nil : serverRunning }

    /// Colour shown at the bottom of the board. The AI game starts with the player below;
    /// the Flip button rotates the view for every mode.
    var boardOrientation: ChessColor {
        let base: ChessColor
        if case .ai = mode {
            base = playerColor
        } else {
            base = .white
        }
        return manualFlip ? base.opposite : base
    }

    var bottomColor: ChessColor { boardOrientation }
    var topColor: ChessColor { boardOrientation.opposite }

    var canUndo: Bool {
        guard let game = standardGame, !game.status.isOver else { return false }
        switch mode {
        case .localStandard:
            return !game.records.isEmpty
        case .ai:
            return !game.records.isEmpty && !aiThinking
        default:
            return false
        }
    }

    /// True when the Hint button can find a move for the side to play on this iPhone.
    var canHint: Bool {
        guard let game = standardGame, !game.status.isOver, !isOnline, !isPower,
              !aiThinking, !hintThinking else { return false }
        switch mode {
        case .localStandard:
            return true
        case .ai:
            return game.sideToMove == playerColor
        default:
            return false
        }
    }

    var capturedByWhite: [Piece] {
        if let game = standardGame { return game.capturedByWhite }
        if let game = powerGame { return game.capturedByWhite }
        return []
    }

    var capturedByBlack: [Piece] {
        if let game = standardGame { return game.capturedByBlack }
        if let game = powerGame { return game.capturedByBlack }
        return []
    }

    var moveLog: [String] {
        if let game = standardGame {
            return game.records.map { "\($0.moveNumber).\($0.color == .white ? " " : "…") \($0.san)" }
        }
        if let game = powerGame {
            return game.events.map { event in
                let prefix = "\(event.moveNumber).\(event.color == .white ? " " : "…")"
                return event.isCard ? "\(prefix) \(event.title) · \(event.displayNotation)" : "\(prefix) \(event.displayNotation)"
            }
        }
        return []
    }

    // MARK: - Navigation

    func open(_ target: Screen) {
        sound("select")
        screen = target
    }

    func backToMenu() {
        if isOnline || server != nil || nearbyServer != nil {
            stopHosting()
        } else if screen == .nearbySetup || screen == .nearbyGuest {
            leaveNearby()
        } else {
            screen = .menu
        }
    }

    func leaveGame() {
        aiTask?.cancel()
        aiTask = nil
        aiThinking = false
        if isOnline || server != nil || nearbyServer != nil {
            stopHosting()
        } else {
            stopClockTimer()
            mode = .idle
            standardGame = nil
            powerGame = nil
            resetInteraction()
            screen = .menu
        }
    }

    // MARK: - Local games

    func startAIGame(difficulty: AIDifficulty, playerColor: ChessColor) {
        aiTask?.cancel()
        aiTask = nil
        self.mode = .ai(difficulty)
        self.playerColor = playerColor
        standardGame = ChessGame()
        powerGame = nil
        drawOfferBy = nil
        resetInteraction()
        screen = .game
        sound("select")
        scheduleAIMoveIfNeeded()
    }

    func startLocalStandard() {
        mode = .localStandard
        playerColor = .white
        standardGame = ChessGame()
        powerGame = nil
        drawOfferBy = nil
        resetInteraction()
        screen = .game
        sound("select")
    }

    func startLocalPower(whiteDeck: [String], blackDeck: [String]) {
        let white = PowerDeckBuilder.isValid(whiteDeck) ? whiteDeck : PowerDeckBuilder.quickDeck()
        let black = PowerDeckBuilder.isValid(blackDeck) ? blackDeck : PowerDeckBuilder.quickDeck(excluding: Set(white))
        mode = .localPower
        playerColor = .white
        standardGame = nil
        powerGame = PowerChessGame(whiteDeck: white, blackDeck: black)
        drawOfferBy = nil
        resetInteraction()
        screen = .game
        sound("select")
    }

    /// Starts a pass-and-play Power Chess game. Pass a valid custom deck to use
    /// it for White; otherwise White gets a balanced Quick Play hand.
    func startLocalPower(customDeck: [String]?) {
        let white: [String]
        if let customDeck, PowerDeckBuilder.isValid(customDeck) {
            white = customDeck
        } else {
            white = PowerDeckBuilder.quickDeck()
        }
        let black = PowerDeckBuilder.quickDeck(excluding: Set(white))
        startLocalPower(whiteDeck: white, blackDeck: black)
    }

    // MARK: - Hosting

    static func makeRoomCode(length: Int = 4) -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ")
        return String((0..<length).map { _ in alphabet.randomElement() ?? "A" })
    }

    func startHosting(mode hostingMode: MatchMode, whiteDeck: [String]? = nil) {
        isNearbyHost = false
        prepareHostGame(hostingMode: hostingMode, whiteDeck: whiteDeck)
        hostPort = UInt16(clamping: AppSettings.shared.hostPort)
        selectedJoinAddressID = nil
        refreshNetworkInfo()

        let server = MatchServer()
        server.onStateChange = { [weak self] state in
            Task { @MainActor in self?.handleServerState(state) }
        }
        server.onGuestJoined = { [weak self] _ in
            Task { @MainActor in self?.guestJoined() }
        }
        server.onGuestLeft = { [weak self] in
            Task { @MainActor in self?.guestLeft() }
        }
        server.onMessage = { [weak self] text in
            Task { @MainActor in self?.handleGuestMessage(text) }
        }
        server.onLog = { message in
            #if DEBUG
            print("[MatchServer] \(message)")
            #endif
        }
        self.server = server
        let requested = UInt16(clamping: AppSettings.shared.hostPort)
        server.start(port: requested, roomCode: roomCode, webRoot: WebAssetsLocator.rootURL)
        screen = .hostLobby
        setWakeLock(true)
        sound("card")
        checkLocalNetwork()
    }

    /// Opens a Direct Match room on this iPhone. Both iPhones need this app;
    /// Wi-Fi Aware connects them with no Wi-Fi router and no cellular signal.
    func startDirectHosting(mode hostingMode: MatchMode, whiteDeck: [String]? = nil) {
        guard NearbyLinkFactory.isSupported, let host = NearbyLinkFactory.makeHost() else {
            statusMessage = "Direct Match needs iPhone 12 or newer with iOS 26."
            return
        }
        isNearbyHost = true
        prepareHostGame(hostingMode: hostingMode, whiteDeck: whiteDeck)
        hostPort = 0
        hostAddresses = []
        joinURLs = []
        primaryJoinURL = nil
        qrImage = nil
        wifiQRImage = nil
        wifiQRMessage = nil
        nearbyHostLinkState = .starting
        nearbyHostDevices = []
        host.onStateChange = { [weak self] state in self?.handleNearbyHostState(state) }
        host.onGuestJoined = { [weak self] in self?.guestJoined() }
        host.onGuestLeft = { [weak self] in self?.guestLeft() }
        host.onMessage = { [weak self] text in self?.handleGuestMessage(text) }
        host.onDevicesChanged = { [weak self] names in self?.nearbyHostDevices = names }
        nearbyServer = host
        host.start(roomCode: roomCode)
        screen = .nearbyHostLobby
        setWakeLock(true)
        sound("card")
    }

    /// Resets all host state and builds the White game for the chosen mode.
    private func prepareHostGame(hostingMode: MatchMode, whiteDeck: [String]?) {
        teardownServer()
        stopClockTimer()
        self.hostingMode = hostingMode
        hostGameNumber = 1
        matchStarted = false
        snapshotRevision = 0
        whiteMs = 600_000
        blackMs = 600_000
        drawOfferBy = nil
        guestConnected = false
        serverRunning = false
        serverError = nil
        serverNotice = nil
        selectedJoinAddressID = nil
        localNetworkStatus = .checking

        switch hostingMode {
        case .standard:
            standardGame = ChessGame()
            powerGame = nil
            self.mode = .onlineStandard
        case .power:
            standardGame = nil
            let white: [String]
            if let whiteDeck, PowerDeckBuilder.isValid(whiteDeck) {
                white = whiteDeck
            } else {
                white = PowerDeckBuilder.quickDeck()
            }
            let black = PowerDeckBuilder.quickDeck(excluding: Set(white))
            powerGame = PowerChessGame(whiteDeck: white, blackDeck: black)
            self.mode = .onlinePower
        }
        resetInteraction()
        roomCode = Self.makeRoomCode()
    }

    func openNearbySetup() {
        sound("select")
        screen = .nearbySetup
    }

    func startNearbyGuest() {
        guard NearbyLinkFactory.isSupported else { return }
        stopClockTimer()
        sound("select")
        setWakeLock(true)
        nearbyGuest.start()
        screen = .nearbyGuest
    }

    /// Leaves the Direct Match setup or guest lobby (or closes a direct room).
    func leaveNearby() {
        if isNearbyHost || nearbyServer != nil {
            stopHosting()
            return
        }
        nearbyGuest.leave()
        localNetworkPermission.cancel()
        setWakeLock(false)
        stopClockTimer()
        screen = .menu
    }

    func retryNearbyHost() {
        nearbyServer?.retry()
    }

    func cancelHosting() {
        stopHosting()
    }

    private func teardownServer() {
        server?.onStateChange = nil
        server?.onGuestJoined = nil
        server?.onGuestLeft = nil
        server?.onMessage = nil
        server?.stop()
        nearbyServer?.onStateChange = nil
        nearbyServer?.onGuestJoined = nil
        nearbyServer?.onGuestLeft = nil
        nearbyServer?.onMessage = nil
        nearbyServer?.onDevicesChanged = nil
        nearbyServer?.stop()
    }

    private func stopHosting() {
        teardownServer()
        localNetworkPermission.cancel()
        nearbyGuest.leave()
        server = nil
        nearbyServer = nil
        serverRunning = false
        guestConnected = false
        serverError = nil
        serverNotice = nil
        localNetworkStatus = .unavailable
        selectedJoinAddressID = nil
        stopClockTimer()
        setWakeLock(false)
        roomCode = ""
        joinURLs = []
        primaryJoinURL = nil
        qrImage = nil
        qrURL = nil
        wifiQRImage = nil
        wifiQRMessage = nil
        hostAddresses = []
        hostingMode = nil
        matchStarted = false
        drawOfferBy = nil
        hostGameNumber = 1
        snapshotRevision = 0
        isNearbyHost = false
        nearbyHostLinkState = .idle
        nearbyHostDevices = []
        mode = .idle
        standardGame = nil
        powerGame = nil
        resetInteraction()
        screen = .menu
    }

    private func handleNearbyHostState(_ state: NearbyLinkState) {
        nearbyHostLinkState = state
    }

    private func handleServerState(_ state: MatchServer.State) {
        switch state {
        case .idle:
            serverRunning = false
        case .starting:
            serverRunning = false
            serverError = nil
            serverNotice = nil
        case .running(let port):
            serverRunning = true
            hostPort = port
            serverError = nil
            serverNotice = nil
            refreshNetworkInfo()
        case .waiting(let message):
            serverRunning = false
            serverError = nil
            serverNotice = message
        case .failed(let message):
            serverRunning = false
            serverError = message
            serverNotice = nil
        }
    }

    private func guestJoined() {
        guestConnected = true
        if !matchStarted {
            matchStarted = true
            whiteMs = 600_000
            blackMs = 600_000
        }
        drawOfferBy = nil
        lastClockDate = Date()
        startClockTimer()
        sound("select")
        Haptics.notify(.success)
        refreshLastMove()
        if screen == .hostLobby || screen == .nearbyHostLobby {
            screen = .game
        }
        publishSnapshot()
    }

    private func guestLeft() {
        guestConnected = false
        lastClockDate = Date()
        publishSnapshot()
    }

    /// True while this iPhone is sharing its connection through Personal Hotspot
    /// (or another peer-to-peer hotspot interface).
    var hotspotDetected: Bool {
        hostAddresses.contains { $0.isLikelyHotspot }
    }

    /// Reads the current Wi-Fi and Personal Hotspot addresses. Safe to call
    /// often: it only publishes when the address list, the chosen link or the
    /// QR code actually changes. The lobby calls it every two seconds so a
    /// hotspot that is switched on while the lobby is open appears by itself.
    func refreshNetworkInfo() {
        let addresses = NetworkInfo.addresses()
        if addresses != hostAddresses {
            hostAddresses = addresses
        }
        let port = hostPort == 0 ? UInt16(clamping: AppSettings.shared.hostPort) : hostPort
        var targets: [(address: NetworkAddress, url: String)] = []
        if !roomCode.isEmpty {
            for address in addresses {
                let url = NetworkInfo.joinURL(for: address, port: port, room: roomCode)
                if !targets.contains(where: { $0.url == url }) {
                    targets.append((address, url))
                }
            }
        }
        let urls = targets.map { $0.url }
        if joinURLs != urls {
            joinURLs = urls
        }
        let chosen: (address: NetworkAddress, url: String)?
        if let selected = selectedJoinAddressID,
           let match = targets.first(where: { $0.address.id == selected }) {
            chosen = match
        } else {
            chosen = targets.first
        }
        let newSelectedID = chosen?.address.id
        if selectedJoinAddressID != newSelectedID {
            selectedJoinAddressID = newSelectedID
        }
        let newPrimary = chosen?.url
        if primaryJoinURL != newPrimary {
            primaryJoinURL = newPrimary
        }
        if let primary = newPrimary {
            if qrImage == nil || qrURL != primary {
                qrImage = QRCodeGenerator.image(from: primary)
                qrURL = primary
            }
        } else if qrImage != nil {
            qrImage = nil
            qrURL = nil
        }
    }

    /// Switches the QR code and join link to another network address shown in
    /// the lobby, for example from Wi-Fi to Personal Hotspot.
    func selectJoinAddress(_ address: NetworkAddress) {
        selectedJoinAddressID = address.id
        refreshNetworkInfo()
        Haptics.selection()
    }

    /// Runs the Bonjour preflight that makes iOS show its Local Network alert
    /// and tells the lobby whether access is allowed or denied.
    func checkLocalNetwork() {
        guard hostingMode != nil else { return }
        localNetworkStatus = .checking
        localNetworkPermission.check { [weak self] status in
            Task { @MainActor in
                guard let self, self.hostingMode != nil else { return }
                self.localNetworkStatus = status
                if status == .allowed {
                    self.refreshNetworkInfo()
                }
            }
        }
    }

    func makeWiFiQR(ssid: String, password: String) {
        let trimmed = ssid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            wifiQRImage = nil
            wifiQRMessage = "Enter the hotspot or Wi-Fi name first."
            return
        }
        let payload = NetworkInfo.wifiQRPayload(ssid: trimmed, password: password)
        wifiQRImage = QRCodeGenerator.image(from: payload, scale: 8)
        wifiQRMessage = wifiQRImage == nil
            ? "Could not create the Wi-Fi QR code."
            : "Scan this code with the opponent's Camera app to join your Wi-Fi or Personal Hotspot."
    }

    private func setWakeLock(_ enabled: Bool) {
        UIApplication.shared.isIdleTimerDisabled = enabled
    }

    // MARK: - Snapshot publishing

    private func currentClockSnapshot() -> SnapshotClock {
        guard isOnline else {
            return SnapshotClock(enabled: false, whiteMs: whiteMs, blackMs: blackMs, running: nil)
        }
        let over = activeStatus?.isOver ?? true
        let running: ChessColor? = (guestConnected && !over) ? activeSide : nil
        return SnapshotClock(enabled: true, whiteMs: whiteMs, blackMs: blackMs, running: running)
    }

    func makeSnapshot() -> MatchSnapshot? {
        let settings = AppSettings.shared
        let theme = SnapshotTheme(board: settings.boardTheme.rawValue, piece: settings.pieceTheme.rawValue)
        let clock = currentClockSnapshot()
        switch mode {
        case .onlineStandard:
            guard let game = standardGame else { return nil }
            return SnapshotBuilder.standard(game: game, room: roomCode, revision: snapshotRevision,
                                            gameNumber: hostGameNumber, clock: clock, drawOfferBy: drawOfferBy,
                                            opponentConnected: guestConnected, whiteName: "Host (iPhone)",
                                            blackName: guestDisplayName, theme: theme,
                                            soundEnabled: settings.soundEnabled)
        case .onlinePower:
            guard let game = powerGame else { return nil }
            return SnapshotBuilder.power(game: game, room: roomCode, revision: snapshotRevision,
                                         gameNumber: hostGameNumber, clock: clock, drawOfferBy: drawOfferBy,
                                         opponentConnected: guestConnected, whiteName: "Host (iPhone)",
                                         blackName: guestDisplayName, theme: theme,
                                         soundEnabled: settings.soundEnabled)
        default:
            return nil
        }
    }

    func publishSnapshot() {
        guard isOnline, onlineLinkReady else { return }
        snapshotRevision += 1
        guard let snapshot = makeSnapshot() else { return }
        sendToGuest(WireCodec.snapshotMessage(snapshot))
    }

    private func sendToGuest(_ text: String) {
        if let nearbyServer {
            nearbyServer.send(text)
        } else {
            server?.send(text)
        }
    }

    private func sendErrorToGuest(_ message: String) {
        if let nearbyServer {
            nearbyServer.sendError(message)
        } else {
            server?.sendError(message)
        }
    }

    private func startClockTimer() {
        clockTimer?.invalidate()
        lastClockDate = Date()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.clockTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        clockTimer = timer
    }

    private func stopClockTimer() {
        clockTimer?.invalidate()
        clockTimer = nil
    }

    private func clockTick() {
        guard isOnline, onlineLinkReady, guestConnected, let status = activeStatus, !status.isOver else {
            lastClockDate = Date()
            return
        }
        let now = Date()
        guard let last = lastClockDate else {
            lastClockDate = now
            return
        }
        let elapsed = Int(now.timeIntervalSince(last) * 1000)
        guard elapsed > 0 else { return }
        lastClockDate = now
        if activeSide == .white {
            whiteMs = max(0, whiteMs - elapsed)
        } else {
            blackMs = max(0, blackMs - elapsed)
        }
        if whiteMs <= 0 || blackMs <= 0 {
            let loser: ChessColor = whiteMs <= 0 ? .white : .black
            switch mode {
            case .onlineStandard: standardGame?.claimTimeout(loser: loser)
            case .onlinePower: powerGame?.claimTimeout(loser: loser)
            default: break
            }
            finishOnline()
        } else {
            publishSnapshot()
        }
    }

    // MARK: - Guest messages (host is authoritative)

    func handleGuestMessage(_ text: String) {
        guard isOnline, guestConnected, let message = WireCodec.decode(ClientMessage.self, from: text) else { return }
        do {
            switch message.type {
            case "move":
                try applyGuestMove(message)
            case "beginCard":
                guard mode == .onlinePower, let cardID = message.cardID,
                      let game = powerGame, game.sideToMove == .black, game.pending == nil else { return }
                try applyGuestPowerAction { try $0.beginCard(cardID) }
            case "inputSquare":
                guard mode == .onlinePower, let square = message.square,
                      powerGame?.pending?.actor == .black else { return }
                try applyGuestPowerAction { try $0.inputSquare(square) }
            case "inputChoice":
                guard mode == .onlinePower, let choice = message.choice,
                      powerGame?.pending?.actor == .black else { return }
                try applyGuestPowerAction { try $0.inputChoice(choice) }
            case "finishCard":
                guard mode == .onlinePower, powerGame?.pending?.actor == .black else { return }
                try applyGuestPowerAction { try $0.finishCard() }
            case "cancelCard":
                guard mode == .onlinePower, powerGame?.pending?.actor == .black else { return }
                try applyGuestPowerAction { try $0.cancelCard() }
            case "offerDraw":
                guard let status = activeStatus, !status.isOver else { return }
                if drawOfferBy == nil {
                    drawOfferBy = .black
                    sound("select")
                    publishSnapshot()
                }
            case "acceptDraw":
                guard drawOfferBy == .white else { return }
                drawOfferBy = nil
                agreeDrawNow()
            case "declineDraw":
                guard drawOfferBy == .white else { return }
                drawOfferBy = nil
                publishSnapshot()
            case "resign":
                guard let status = activeStatus, !status.isOver else { return }
                if mode == .onlinePower {
                    powerGame?.resign(by: .black)
                } else {
                    standardGame?.resign(by: .black)
                }
                selectedSquare = nil
                legalTargets = []
                finishOnline()
            default:
                break
            }
        } catch {
            sendErrorToGuest(error.localizedDescription)
        }
    }

    private func applyGuestMove(_ message: ClientMessage) throws {
        guard activeSide == .black, let from = message.from, let to = message.to else { return }
        let promotion = message.promotion.flatMap { PieceKind(rawValue: $0) }
        switch mode {
        case .onlineStandard:
            guard var game = standardGame else { return }
            guard let record = game.make(from: from, to: to, promotion: promotion) else {
                throw SessionError.message("That move is not legal.")
            }
            standardGame = game
            selectedSquare = nil
            legalTargets = []
            lastMoveSquares = [record.move.from, record.move.to]
            emitStandardEffect(record)
            playSound(for: record)
            Haptics.impact(record.captured != nil ? .medium : .light)
            finishOnline()
        case .onlinePower:
            guard var game = powerGame, game.pending == nil else { return }
            let event = try game.makeMove(from: from, to: to, promotion: promotion)
            powerGame = game
            lastMoveSquares = event.squares
            emitPowerEffect(event)
            playPowerEventSound(event)
            Haptics.impact(.light)
            finishOnline()
        default:
            break
        }
    }

    private func applyGuestPowerAction(_ action: (inout PowerChessGame) throws -> Void) throws {
        guard var game = powerGame else { return }
        try action(&game)
        powerGame = game
        if game.pending == nil, let event = game.lastEvent, event.id != lastSoundEventID {
            lastSoundEventID = event.id
            lastMoveSquares = event.squares
            emitPowerEffect(event)
            playPowerEventSound(event)
        } else {
            sound("select")
        }
        Haptics.selection()
        finishOnline()
    }

    private var lastSoundEventID = -1

    private func agreeDrawNow() {
        switch mode {
        case .onlineStandard: standardGame?.agreeDraw()
        case .onlinePower: powerGame?.agreeDraw()
        case .localStandard, .ai: standardGame?.agreeDraw()
        case .localPower: powerGame?.agreeDraw()
        case .idle: break
        }
        selectedSquare = nil
        legalTargets = []
        promotionChoices = []
        showPromotion = false
        if isOnline {
            finishOnline()
        } else {
            afterLocalGameEnded()
        }
    }

    private func finishOnline() {
        if let status = activeStatus, status.isOver {
            drawOfferBy = nil
            stopClockTimer()
            playGameOver(status)
            Haptics.notify(status.winner == nil ? .warning : .success)
        }
        lastClockDate = Date()
        publishSnapshot()
    }

    private func afterLocalGameEnded() {
        drawOfferBy = nil
        selectedSquare = nil
        legalTargets = []
        promotionChoices = []
        showPromotion = false
        if let status = activeStatus, status.isOver {
            playGameOver(status)
            Haptics.notify(status.winner == nil ? .warning : .success)
        }
    }

    // MARK: - Board interaction

    func tapSquare(_ square: Square) {
        guard square.isValidSquare else { return }
        statusMessage = nil
        switch mode {
        case .ai, .localStandard, .onlineStandard:
            tapStandard(square)
        case .localPower, .onlinePower:
            tapPower(square)
        case .idle:
            break
        }
    }

    func handleDrag(from: Square, to: Square) {
        guard from != to, from.isValidSquare, to.isValidSquare else { return }
        if let game = powerGame, game.pending != nil { return }
        if selectedSquare != from {
            tapSquare(from)
        }
        guard selectedSquare == from,
              legalTargets.contains(where: { $0.from == from && $0.to == to }) else { return }
        tapSquare(to)
    }

    private func isHumanSide(_ color: ChessColor) -> Bool {
        switch mode {
        case .ai:
            return color == playerColor
        case .localStandard, .localPower:
            return true
        case .onlineStandard, .onlinePower:
            return color == .white
        case .idle:
            return false
        }
    }

    private func canActStandard(_ game: ChessGame) -> Bool {
        switch mode {
        case .ai:
            return game.sideToMove == playerColor && !aiThinking
        case .localStandard:
            return true
        case .onlineStandard:
            return guestConnected && game.sideToMove == .white
        default:
            return false
        }
    }

    private func tapStandard(_ square: Square) {
        guard let game = standardGame, canActStandard(game) else { return }
        if let selected = selectedSquare,
           legalTargets.contains(where: { $0.from == selected && $0.to == square }) {
            let candidates = legalTargets.filter { $0.from == selected && $0.to == square }
            if candidates.count > 1, candidates.contains(where: { $0.promotion != nil }) {
                promotionChoices = candidates
                showPromotion = true
                return
            }
            if let move = candidates.first {
                performStandardMove(move)
            }
            return
        }
        if let piece = game.board[square], piece.color == game.sideToMove, isHumanSide(piece.color) {
            selectedSquare = square
            legalTargets = game.legalMoves.filter { $0.from == square }
            sound("select")
            Haptics.selection()
        } else {
            selectedSquare = nil
            legalTargets = []
        }
    }

    private func performStandardMove(_ move: Move) {
        guard var game = standardGame, let record = game.make(move: move) else { return }
        standardGame = game
        selectedSquare = nil
        legalTargets = []
        promotionChoices = []
        showPromotion = false
        lastMoveSquares = [record.move.from, record.move.to]
        emitStandardEffect(record)
        playSound(for: record)
        Haptics.impact(record.captured != nil ? .medium : .light)
        if game.status.isOver {
            playGameOver(game.status)
            Haptics.notify(game.status.winner == nil ? .warning : .success)
        }
        if isOnline {
            if game.status.isOver {
                stopClockTimer()
                drawOfferBy = nil
            }
            lastClockDate = Date()
            publishSnapshot()
        }
        if case .ai = mode {
            scheduleAIMoveIfNeeded()
        }
    }

    func choosePromotion(_ kind: PieceKind) {
        guard let move = promotionChoices.first(where: { $0.promotion == kind }) else { return }
        showPromotion = false
        promotionChoices = []
        switch mode {
        case .localPower, .onlinePower:
            performPowerMove(move)
        default:
            performStandardMove(move)
        }
    }

    func cancelPromotion() {
        showPromotion = false
        promotionChoices = []
        selectedSquare = nil
        legalTargets = []
    }

    // MARK: - AI

    private func scheduleAIMoveIfNeeded() {
        guard case .ai(let difficulty) = mode, let game = standardGame,
              !game.status.isOver, game.sideToMove != playerColor else {
            aiThinking = false
            return
        }
        aiThinking = true
        hintTask?.cancel()
        hintTask = nil
        hintMove = nil
        hintLabel = nil
        hintThinking = false
        selectedSquare = nil
        legalTargets = []
        aiTask?.cancel()
        let snapshotGame = game
        aiTask = Task { [weak self] in
            let outcome = await Task.detached(priority: .userInitiated) {
                ChessAI.bestMove(in: snapshotGame, difficulty: difficulty)
            }.value
            guard !Task.isCancelled else { return }
            self?.applyAIMove(outcome?.move)
        }
    }

    private func applyAIMove(_ move: Move?) {
        aiThinking = false
        guard let move, case .ai = mode, var game = standardGame,
              let record = game.make(move: move) else { return }
        standardGame = game
        selectedSquare = nil
        legalTargets = []
        lastMoveSquares = [record.move.from, record.move.to]
        emitStandardEffect(record)
        playSound(for: record)
        Haptics.impact(.light)
        if game.status.isOver {
            playGameOver(game.status)
            Haptics.notify(game.status.winner == nil ? .warning : .success)
        }
    }

    // MARK: - Power Chess actions

    private func tapPower(_ square: Square) {
        guard var game = powerGame else { return }
        if let pending = game.pending {
            if case .onlinePower = mode {
                guard guestConnected, pending.actor == .white else { return }
            }
            do {
                try game.inputSquare(square)
                powerGame = game
                if game.pending == nil, let event = game.lastEvent {
                    lastSoundEventID = event.id
                    lastMoveSquares = event.squares
                    emitPowerEffect(event)
            playPowerEventSound(event)
                } else {
                    sound("select")
                }
                Haptics.impact(.light)
                finishPowerAction()
            } catch {
                showError(error)
            }
            return
        }
        guard isHumanSide(game.sideToMove) else { return }
        if case .onlinePower = mode {
            guard guestConnected, game.sideToMove == .white else { return }
        }
        if let selected = selectedSquare,
           legalTargets.contains(where: { $0.from == selected && $0.to == square }) {
            let candidates = legalTargets.filter { $0.from == selected && $0.to == square }
            if candidates.count > 1, candidates.contains(where: { $0.promotion != nil }) {
                promotionChoices = candidates
                showPromotion = true
                return
            }
            if let move = candidates.first {
                performPowerMove(move)
            }
            return
        }
        if let piece = game.board[square], piece.color == game.sideToMove {
            selectedSquare = square
            legalTargets = game.legalMoves.filter { $0.from == square }
            sound("select")
            Haptics.selection()
        } else {
            selectedSquare = nil
            legalTargets = []
        }
    }

    private func performPowerMove(_ move: Move) {
        guard var game = powerGame else { return }
        do {
            let event = try game.makeMove(from: move.from, to: move.to, promotion: move.promotion)
            powerGame = game
            selectedSquare = nil
            legalTargets = []
            promotionChoices = []
            showPromotion = false
            lastSoundEventID = event.id
            lastMoveSquares = event.squares
            emitPowerEffect(event)
            playPowerEventSound(event)
            Haptics.impact(event.isCheckmate ? .heavy : .light)
            finishPowerAction()
        } catch {
            showError(error)
        }
    }

    func canUseCards(for color: ChessColor) -> Bool {
        guard let game = powerGame, !game.status.isOver, game.pending == nil,
              game.sideToMove == color else { return false }
        switch mode {
        case .localPower:
            return true
        case .onlinePower:
            return guestConnected && color == .white
        default:
            return false
        }
    }

    func beginCard(_ cardID: String) {
        guard var game = powerGame, !game.status.isOver, game.pending == nil else { return }
        if case .onlinePower = mode {
            guard guestConnected, game.sideToMove == .white else { return }
        } else if mode != .localPower {
            return
        }
        do {
            try game.beginCard(cardID)
            powerGame = game
            selectedSquare = nil
            legalTargets = []
            if game.pending != nil {
                sound("card")
            } else if let event = game.lastEvent {
                lastSoundEventID = event.id
                lastMoveSquares = event.squares
                emitPowerEffect(event)
            playPowerEventSound(event)
            }
            Haptics.impact(.medium)
            finishPowerAction()
        } catch {
            showError(error)
        }
    }

    func powerInputChoice(_ choice: String) {
        guard var game = powerGame, let pending = game.pending else { return }
        if case .onlinePower = mode {
            guard guestConnected, pending.actor == .white else { return }
        }
        do {
            try game.inputChoice(choice)
            powerGame = game
            if game.pending == nil, let event = game.lastEvent {
                lastSoundEventID = event.id
                lastMoveSquares = event.squares
                emitPowerEffect(event)
            playPowerEventSound(event)
            } else {
                sound("select")
            }
            Haptics.selection()
            finishPowerAction()
        } catch {
            showError(error)
        }
    }

    func powerFinishCard() {
        guard var game = powerGame, let pending = game.pending else { return }
        if case .onlinePower = mode {
            guard guestConnected, pending.actor == .white else { return }
        }
        do {
            try game.finishCard()
            powerGame = game
            if let event = game.lastEvent {
                lastSoundEventID = event.id
                lastMoveSquares = event.squares
                emitPowerEffect(event)
            playPowerEventSound(event)
            }
            Haptics.selection()
            finishPowerAction()
        } catch {
            showError(error)
        }
    }

    func powerCancelCard() {
        guard var game = powerGame, let pending = game.pending else { return }
        if case .onlinePower = mode {
            guard guestConnected, pending.actor == .white else { return }
        }
        do {
            try game.cancelCard()
            powerGame = game
            selectedSquare = nil
            legalTargets = []
            sound("select")
            finishPowerAction()
        } catch {
            showError(error)
        }
    }

    private func finishPowerAction() {
        selectedSquare = nil
        legalTargets = []
        promotionChoices = []
        showPromotion = false
        if let game = powerGame, game.status.isOver {
            playGameOver(game.status)
            Haptics.notify(game.status.winner == nil ? .warning : .success)
        }
        if isOnline {
            if let game = powerGame, game.status.isOver {
                stopClockTimer()
                drawOfferBy = nil
            }
            lastClockDate = Date()
            publishSnapshot()
        }
    }

    // MARK: - Game controls

    func undo() {
        guard canUndo, var game = standardGame else { return }
        sound("select")
        switch mode {
        case .localStandard:
            _ = game.undo()
        case .ai:
            _ = game.undo()
            if game.sideToMove != playerColor, !game.records.isEmpty {
                _ = game.undo()
            }
        default:
            break
        }
        standardGame = game
        selectedSquare = nil
        legalTargets = []
        promotionChoices = []
        showPromotion = false
        lastMoveSquares = game.records.last.map { [$0.move.from, $0.move.to] } ?? []
        hintTask?.cancel()
        hintTask = nil
        hintMove = nil
        hintLabel = nil
        hintThinking = false
        effect = nil
        Haptics.selection()
        if case .ai = mode {
            scheduleAIMoveIfNeeded()
        }
    }

    /// Asks the engine for a quick suggestion and draws an arrow on the board.
    func requestHint() {
        guard canHint, let game = standardGame else { return }
        hintTask?.cancel()
        hintMove = nil
        hintLabel = nil
        hintThinking = true
        sound("select")
        Haptics.selection()
        let snapshot = game
        let actor = game.sideToMove
        hintTask = Task { [weak self] in
            let outcome = await Task.detached(priority: .userInitiated) {
                ChessAI.bestMove(in: snapshot, difficulty: .beginner, timeLimitOverride: 0.35)
            }.value
            guard !Task.isCancelled, let self else { return }
            self.hintThinking = false
            guard let current = self.standardGame, !current.status.isOver,
                  current.position.fen == snapshot.position.fen else { return }
            guard let outcome else { return }
            var probe = snapshot
            let san = probe.make(move: outcome.move)?.san ?? "\(outcome.move.from)–\(outcome.move.to)"
            self.hintMove = outcome.move
            self.hintLabel = san
            self.emitEffect(.hint, squares: [outcome.move.from, outcome.move.to], actor: actor,
                            cardID: nil, title: "Hint · \(san)")
        }
    }

    /// Rotates the board view for the player who holds the iPhone.
    func toggleBoardOrientation() {
        guard screen == .game else { return }
        manualFlip.toggle()
        sound("select")
        Haptics.selection()
    }

    func requestOrAcceptDraw() {
        guard let status = activeStatus, !status.isOver else { return }
        switch mode {
        case .ai, .localStandard:
            standardGame?.agreeDraw()
            afterLocalGameEnded()
        case .localPower:
            powerGame?.agreeDraw()
            afterLocalGameEnded()
        case .onlineStandard, .onlinePower:
            if drawOfferBy == .black {
                drawOfferBy = nil
                agreeDrawNow()
            } else if drawOfferBy == .white {
                drawOfferBy = nil
                sound("select")
                publishSnapshot()
            } else {
                drawOfferBy = .white
                sound("select")
                publishSnapshot()
            }
        case .idle:
            break
        }
    }

    func declineDrawOffer() {
        guard drawOfferBy == .black else { return }
        drawOfferBy = nil
        sound("select")
        publishSnapshot()
    }

    func resign() {
        guard let status = activeStatus, !status.isOver else { return }
        let resigning: ChessColor
        switch mode {
        case .ai:
            resigning = playerColor
        case .localStandard, .localPower:
            resigning = activeSide
        case .onlineStandard, .onlinePower:
            resigning = .white
        case .idle:
            return
        }
        switch mode {
        case .localPower, .onlinePower:
            powerGame?.resign(by: resigning)
        default:
            standardGame?.resign(by: resigning)
        }
        selectedSquare = nil
        legalTargets = []
        promotionChoices = []
        showPromotion = false
        if isOnline {
            finishOnline()
        } else {
            afterLocalGameEnded()
        }
    }

    func playAgain() {
        switch mode {
        case .ai(let difficulty):
            startAIGame(difficulty: difficulty, playerColor: playerColor)
        case .localStandard:
            startLocalStandard()
        case .localPower:
            startLocalPower(customDeck: nil)
        case .onlineStandard, .onlinePower:
            onlineRematch()
        case .idle:
            break
        }
    }

    func onlineRematch() {
        guard isOnline, let hostingMode else { return }
        hostGameNumber += 1
        drawOfferBy = nil
        whiteMs = 600_000
        blackMs = 600_000
        lastClockDate = Date()
        switch hostingMode {
        case .standard:
            standardGame = ChessGame()
        case .power:
            let white = powerGame?.hands.white.map(\.cardID) ?? PowerDeckBuilder.quickDeck()
            var black = powerGame?.hands.black.map(\.cardID) ?? []
            if !PowerDeckBuilder.isValid(black) {
                black = PowerDeckBuilder.quickDeck(excluding: Set(white))
            }
            powerGame = PowerChessGame(whiteDeck: white, blackDeck: black)
        }
        resetInteraction()
        sound("select")
        Haptics.impact(.medium)
        publishSnapshot()
    }

    // MARK: - Helpers

    private func resetInteraction() {
        selectedSquare = nil
        legalTargets = []
        promotionChoices = []
        showPromotion = false
        statusMessage = nil
        aiThinking = false
        hintTask?.cancel()
        hintTask = nil
        hintMove = nil
        hintLabel = nil
        hintThinking = false
        effect = nil
        manualFlip = false
        lastSoundEventID = -1
        refreshLastMove()
    }

    // MARK: - Effects

    private func emitEffect(_ kind: BoardEffectKind, squares: [Square], actor: ChessColor,
                            cardID: String? = nil, title: String? = nil) {
        effectCounter += 1
        let newEffect = BoardEffect(id: effectCounter, kind: kind, squares: squares, actor: actor,
                                    cardID: cardID, title: title)
        effect = newEffect
        let id = newEffect.id
        let lifetime = kind.duration + 0.15
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(lifetime * 1_000_000_000))
            if let self, self.effect?.id == id {
                self.effect = nil
            }
        }
    }

    private func emitStandardEffect(_ record: MoveRecord) {
        hintMove = nil
        hintLabel = nil
        emitEffect(BoardEffectKind.standard(record), squares: [record.move.from, record.move.to],
                   actor: record.color, cardID: nil, title: record.san)
    }

    private func emitPowerEffect(_ event: PowerEvent) {
        let kind = BoardEffectKind.power(event)
        let title = event.isCard ? event.title : event.displayNotation
        emitEffect(kind, squares: event.squares, actor: event.color, cardID: event.cardID, title: title)
    }

    private func refreshLastMove() {
        if let game = standardGame {
            lastMoveSquares = game.records.last.map { [$0.move.from, $0.move.to] } ?? []
        } else if let game = powerGame {
            lastMoveSquares = game.events.last(where: { $0.squares.count >= 2 })?.squares ?? []
        } else {
            lastMoveSquares = []
        }
    }

    private func sound(_ name: String) {
        let settings = AppSettings.shared
        guard settings.soundEnabled else { return }
        SoundManager.shared.play(name, volume: settings.soundVolume)
    }

    private func showError(_ error: Error) {
        let message = error.localizedDescription
        statusMessage = message
        emitEffect(.invalid, squares: [], actor: activeSide, cardID: nil, title: nil)
        sound("error")
        Haptics.notify(.error)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if self.statusMessage == message {
                self.statusMessage = nil
            }
        }
    }

    private func playSound(for record: MoveRecord) {
        if record.isCheckmate { return }
        if record.isCheck {
            sound("check")
        } else if record.captured != nil {
            sound("capture")
        } else if record.move.isCastle {
            sound("castle")
        } else if record.move.promotion != nil {
            sound("promotion")
        } else {
            sound("move")
        }
    }

    private func playPowerEventSound(_ event: PowerEvent) {
        if event.isCheckmate { return }
        if let cardID = event.cardID {
            sound(Self.soundName(forCard: cardID))
            return
        }
        if event.isCheck {
            sound("check")
        } else if event.notation.contains("x") || event.notation.contains("captured") {
            sound("capture")
        } else {
            sound("move")
        }
    }

    static func soundName(forCard cardID: String) -> String {
        switch cardID {
        case "rook_cannon":
            return "cannon"
        case "queen_sniper", "bishop_long_shot", "bishop_diagonal_barrage", "queen_royal_dominance", "knight_fork":
            return "sniper"
        case "king_royal_shield", "bishop_color_control", "rook_castle_wall", "knight_swap":
            return "shield"
        case "king_royal_retreat", "rook_teleport", "queen_queens_gambit", "queen_chaos_move",
             "bishop_portal", "knight_knight_jump", "knight_double_jump", "pawn_pawn_rush":
            return "teleport"
        default:
            return "card"
        }
    }

    private func playGameOver(_ status: GameStatus) {
        if status.kind == .checkmate {
            sound("checkmate")
        } else {
            sound("draw")
        }
        let kind: BoardEffectKind
        if status.isDraw {
            kind = .draw
        } else if let winner = status.winner {
            switch mode {
            case .ai:
                kind = winner == playerColor ? .victory : .defeat
            case .onlineStandard, .onlinePower:
                kind = winner == .white ? .victory : .defeat
            default:
                kind = .victory
            }
        } else {
            kind = .draw
        }
        emitEffect(kind, squares: [], actor: status.winner ?? .white, cardID: nil, title: status.title)
    }
}

#if DEBUG
extension GameSession {
    /// Deterministic state for simulator GUI screenshots. Debug builds only.
    func applyPreviewScreen(_ name: String) {
        let previewDeck = ["king_royal_shield", "rook_cannon", "queen_sniper", "bishop_portal", "knight_double_jump", "pawn_pawn_rush"]
        let previewTheme = SnapshotTheme(board: "walnut", piece: "gilded")
        switch name {
        case "aiSetup":
            open(.aiSetup)
        case "powerSetup":
            open(.powerSetup)
        case "cards", "cardsInspect":
            open(.cards)
            if name == "cardsInspect", let card = PowerCardCatalog.card("rook_cannon") {
                previewInspectedCard = card
            }
        case "deck":
            open(.deck)
        case "settings":
            open(.settings)
        case "hostLobby":
            hostingMode = .standard
            roomCode = "ABCD"
            hostPort = 8080
            serverRunning = true
            localNetworkStatus = .allowed
            let wifi = NetworkAddress(interface: "en0", address: "192.168.1.20", family: "IPv4")
            let hotspot = NetworkAddress(interface: "bridge100", address: "172.20.10.1", family: "IPv4")
            hostAddresses = [wifi, hotspot]
            selectedJoinAddressID = wifi.id
            let urls = [wifi, hotspot].map { NetworkInfo.joinURL(for: $0, port: 8080, room: roomCode) }
            joinURLs = urls
            primaryJoinURL = urls.first
            qrImage = urls.first.flatMap { QRCodeGenerator.image(from: $0) }
            screen = .hostLobby
        case "nearbySetup":
            screen = .nearbySetup
        case "nearbyHostLobby":
            hostingMode = .standard
            roomCode = "ABCD"
            isNearbyHost = true
            nearbyHostLinkState = .waiting("Pair the two iPhones first. Keep both apps open and close together.")
            nearbyHostDevices = []
            screen = .nearbyHostLobby
        case "nearbyHostLobbyPaired":
            hostingMode = .power
            roomCode = "ABCD"
            isNearbyHost = true
            nearbyHostLinkState = .ready
            nearbyHostDevices = ["Sam's iPhone"]
            screen = .nearbyHostLobby
        case "nearbyGuestLobby":
            nearbyGuest.loadPreview(linkState: .ready, devices: ["Sam's iPhone"])
            screen = .nearbyGuest
        case "nearbyGuestUnsupported":
            nearbyGuest.start()
            screen = .nearbyGuest
        case "gameStandard":
            startLocalStandard()
            tapSquare(sq(4, 1)); tapSquare(sq(4, 3))
            tapSquare(sq(4, 6)); tapSquare(sq(4, 4))
            tapSquare(sq(6, 0)); tapSquare(sq(5, 2))
            tapSquare(sq(1, 7)); tapSquare(sq(2, 5))
            tapSquare(sq(3, 1))
        case "gameAI":
            startAIGame(difficulty: .intermediate, playerColor: .white)
        case "gamePower":
            startLocalPower(customDeck: previewDeck)
            tapSquare(sq(4, 1)); tapSquare(sq(4, 3))
            beginCard("king_royal_shield")
        case "gamePowerPrompt":
            startLocalPower(customDeck: previewDeck)
            tapSquare(sq(4, 1)); tapSquare(sq(4, 3))
            beginCard("rook_cannon")
        case "gameOver":
            startLocalStandard()
            tapSquare(sq(5, 1)); tapSquare(sq(5, 2))
            tapSquare(sq(4, 6)); tapSquare(sq(4, 4))
            tapSquare(sq(6, 1)); tapSquare(sq(6, 3))
            tapSquare(sq(3, 7)); tapSquare(sq(7, 3))
        case "guestStandard":
            var game = ChessGame()
            _ = game.make(from: sq(4, 1), to: sq(4, 3))
            _ = game.make(from: sq(4, 6), to: sq(4, 4))
            _ = game.make(from: sq(6, 0), to: sq(5, 2))
            _ = game.make(from: sq(1, 7), to: sq(2, 5))
            let clock = SnapshotClock(enabled: true, whiteMs: 512_000, blackMs: 587_000, running: .black)
            let snapshot = SnapshotBuilder.standard(game: game, room: "DEMO", revision: 4, gameNumber: 1,
                                                    clock: clock, drawOfferBy: nil, opponentConnected: true,
                                                    whiteName: "Host (iPhone)", blackName: "Guest (iPhone)",
                                                    theme: previewTheme, soundEnabled: false)
            nearbyGuest.loadPreview(snapshot: snapshot, linkState: .connected)
            screen = .nearbyGuest
        case "guestPower":
            var game = PowerChessGame(whiteDeck: previewDeck, blackDeck: previewDeck, fen: ChessPosition.startFEN)
            _ = try? game.makeMove(from: sq(4, 1), to: sq(4, 3))
            _ = try? game.beginCard("rook_cannon")
            let clock = SnapshotClock(enabled: true, whiteMs: 545_000, blackMs: 572_000, running: .black)
            let snapshot = SnapshotBuilder.power(game: game, room: "DEMO", revision: 3, gameNumber: 1,
                                                 clock: clock, drawOfferBy: nil, opponentConnected: true,
                                                 whiteName: "Host (iPhone)", blackName: "Guest (iPhone)",
                                                 theme: previewTheme, soundEnabled: false)
            nearbyGuest.loadPreview(snapshot: snapshot, linkState: .connected)
            screen = .nearbyGuest
        case "guestGameOver":
            var game = ChessGame()
            _ = game.make(from: sq(5, 1), to: sq(5, 2))
            _ = game.make(from: sq(4, 6), to: sq(4, 4))
            _ = game.make(from: sq(6, 1), to: sq(6, 3))
            _ = game.make(from: sq(3, 7), to: sq(7, 3))
            let clock = SnapshotClock(enabled: true, whiteMs: 598_000, blackMs: 596_000, running: nil)
            let snapshot = SnapshotBuilder.standard(game: game, room: "DEMO", revision: 8, gameNumber: 1,
                                                    clock: clock, drawOfferBy: nil, opponentConnected: true,
                                                    whiteName: "Host (iPhone)", blackName: "Guest (iPhone)",
                                                    theme: previewTheme, soundEnabled: false)
            nearbyGuest.loadPreview(snapshot: snapshot, linkState: .connected)
            screen = .nearbyGuest
        default:
            break
        }
    }
}
#endif
