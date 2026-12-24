import SwiftUI

enum BoardTheme: String, CaseIterable, Identifiable, Codable {
    case walnut, green, slate, burgundy, obsidian, jade

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var assetName: String { "board_\(rawValue)" }
}

enum PieceTheme: String, CaseIterable, Identifiable, Codable {
    case classic, gilded

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var assetPrefix: String { "piece_\(rawValue)_" }
}

/// Persistent user preferences, stored in UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private enum Keys {
        static let boardTheme = "pc.boardTheme"
        static let pieceTheme = "pc.pieceTheme"
        static let soundEnabled = "pc.soundEnabled"
        static let musicEnabled = "pc.musicEnabled"
        static let soundVolume = "pc.soundVolume"
        static let hapticsEnabled = "pc.hapticsEnabled"
        static let showLegalMoves = "pc.showLegalMoves"
        static let showCoordinates = "pc.showCoordinates"
        static let animatePieces = "pc.animatePieces"
        static let visualEffects = "pc.visualEffects"
        static let playerName = "pc.playerName"
        static let hostPort = "pc.hostPort"
        static let customDeck = "pc.customDeck"
    }

    private let defaults: UserDefaults

    @Published var boardTheme: BoardTheme {
        didSet { defaults.set(boardTheme.rawValue, forKey: Keys.boardTheme) }
    }
    @Published var pieceTheme: PieceTheme {
        didSet { defaults.set(pieceTheme.rawValue, forKey: Keys.pieceTheme) }
    }
    @Published var soundEnabled: Bool {
        didSet { defaults.set(soundEnabled, forKey: Keys.soundEnabled) }
    }
    @Published var musicEnabled: Bool {
        didSet { defaults.set(musicEnabled, forKey: Keys.musicEnabled) }
    }
    @Published var soundVolume: Double {
        didSet {
            let clamped = min(1, max(0, soundVolume))
            if clamped != soundVolume { soundVolume = clamped; return }
            defaults.set(soundVolume, forKey: Keys.soundVolume)
        }
    }
    @Published var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Keys.hapticsEnabled) }
    }
    @Published var showLegalMoves: Bool {
        didSet { defaults.set(showLegalMoves, forKey: Keys.showLegalMoves) }
    }
    @Published var showCoordinates: Bool {
        didSet { defaults.set(showCoordinates, forKey: Keys.showCoordinates) }
    }
    @Published var animatePieces: Bool {
        didSet { defaults.set(animatePieces, forKey: Keys.animatePieces) }
    }
    @Published var visualEffects: Bool {
        didSet { defaults.set(visualEffects, forKey: Keys.visualEffects) }
    }
    @Published var playerName: String {
        didSet { defaults.set(playerName, forKey: Keys.playerName) }
    }
    @Published var hostPort: Int {
        didSet {
            let clamped = min(65_535, max(1024, hostPort))
            if clamped != hostPort { hostPort = clamped; return }
            defaults.set(hostPort, forKey: Keys.hostPort)
        }
    }
    /// Six unique card IDs, or empty when the player has not saved a deck yet.
    @Published var customDeck: [String] {
        didSet { defaults.set(customDeck, forKey: Keys.customDeck) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let boardRaw = defaults.string(forKey: Keys.boardTheme) ?? ""
        boardTheme = BoardTheme(rawValue: boardRaw) ?? .walnut
        let pieceRaw = defaults.string(forKey: Keys.pieceTheme) ?? ""
        pieceTheme = PieceTheme(rawValue: pieceRaw) ?? .gilded
        soundEnabled = defaults.object(forKey: Keys.soundEnabled) as? Bool ?? true
        musicEnabled = defaults.object(forKey: Keys.musicEnabled) as? Bool ?? true
        let storedVolume = defaults.object(forKey: Keys.soundVolume) as? Double ?? 0.7
        soundVolume = min(1, max(0, storedVolume))
        hapticsEnabled = defaults.object(forKey: Keys.hapticsEnabled) as? Bool ?? true
        showLegalMoves = defaults.object(forKey: Keys.showLegalMoves) as? Bool ?? true
        showCoordinates = defaults.object(forKey: Keys.showCoordinates) as? Bool ?? true
        animatePieces = defaults.object(forKey: Keys.animatePieces) as? Bool ?? true
        visualEffects = defaults.object(forKey: Keys.visualEffects) as? Bool ?? true
        let storedName = defaults.string(forKey: Keys.playerName) ?? ""
        playerName = storedName.isEmpty ? "You" : storedName
        let storedPort = defaults.object(forKey: Keys.hostPort) as? Int ?? 8080
        hostPort = min(65_535, max(1024, storedPort))
        let deck = defaults.stringArray(forKey: Keys.customDeck) ?? []
        customDeck = PowerDeckBuilder.isValid(deck) ? deck : []
    }

    var hasCustomDeck: Bool { PowerDeckBuilder.isValid(customDeck) }

    func resetToDefaults() {
        boardTheme = .walnut
        pieceTheme = .gilded
        soundEnabled = true
        musicEnabled = true
        soundVolume = 0.7
        hapticsEnabled = true
        showLegalMoves = true
        showCoordinates = true
        animatePieces = true
        visualEffects = true
        playerName = "You"
        hostPort = 8080
        customDeck = []
    }

    func refreshMusic() {
        let enabled = musicEnabled
        let volume = soundVolume
        Task { @MainActor in
            SoundManager.shared.refreshMusic(enabled: enabled, volume: volume)
        }
    }
}
