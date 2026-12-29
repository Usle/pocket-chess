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

/// Graphics level. `lowest` turns every effect and motion off so the board is
/// drawn only when something changes; `balanced` lowers the effect frame rate;
/// `high` keeps every effect.
enum GraphicsQuality: String, CaseIterable, Identifiable, Codable {
    case lowest, balanced, high

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lowest: return "Lowest"
        case .balanced: return "Balanced"
        case .high: return "High"
        }
    }

    var detail: String {
        switch self {
        case .lowest: return "Lowest: no effects, no motion and no confetti. Fastest and smoothest."
        case .balanced: return "Balanced: board effects at 30 fps and no confetti."
        case .high: return "High: all board effects and confetti at 60 fps."
        }
    }

    /// True when the board effect overlay and the board shake may run.
    var allowsEffects: Bool { self != .lowest }
    /// True when pieces, check glow, screen changes and dialogs may animate.
    var allowsMotion: Bool { self != .lowest }
    /// True when the game over confetti may fall.
    var allowsConfetti: Bool { self == .high }
    /// Update rate for the board effect overlay. Zero means the overlay is not used.
    var effectUpdatesPerSecond: Double {
        switch self {
        case .lowest: return 0
        case .balanced: return 30
        case .high: return 60
        }
    }
    /// True when images use the high interpolation setting. The lowest level
    /// uses the cheaper low setting.
    var usesHighQualityImages: Bool { self != .lowest }

    var imageInterpolation: Image.Interpolation {
        usesHighQualityImages ? .high : .low
    }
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
        static let graphicsQuality = "pc.graphicsQuality"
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
    @Published var graphicsQuality: GraphicsQuality {
        didSet { defaults.set(graphicsQuality.rawValue, forKey: Keys.graphicsQuality) }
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
        let qualityRaw = defaults.string(forKey: Keys.graphicsQuality) ?? ""
        graphicsQuality = GraphicsQuality(rawValue: qualityRaw) ?? .high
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
        graphicsQuality = .high
        playerName = "You"
        hostPort = 8080
        customDeck = []
    }

    /// True when pieces, the check glow, screen changes and dialogs may animate.
    var motionEnabled: Bool { graphicsQuality.allowsMotion }

    /// True when the board effect overlay and shake may run.
    var effectsEnabled: Bool { graphicsQuality.allowsEffects && visualEffects }

    /// True when pieces may move with a short animation.
    var pieceAnimationEnabled: Bool { graphicsQuality.allowsMotion && animatePieces }

    /// True when the game over confetti may fall.
    var confettiEnabled: Bool { graphicsQuality.allowsConfetti }

    func refreshMusic() {
        let enabled = musicEnabled
        let volume = soundVolume
        Task { @MainActor in
            SoundManager.shared.refreshMusic(enabled: enabled, volume: volume)
        }
    }
}
