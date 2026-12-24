import Foundation
import AVFoundation

/// Plays the synthesized original sound effects and ambient music loop that
/// ship inside the WebAssets folder. Uses the ambient audio category, so the
/// ring/silent switch and other audio apps are respected.
@MainActor
final class SoundManager {
    static let shared = SoundManager()

    private var effectPlayers: [String: AVAudioPlayer] = [:]
    private var musicPlayer: AVAudioPlayer?
    private var musicWanted = false
    private var sessionConfigured = false

    private init() {}

    private func configureSessionIfNeeded() {
        guard !sessionConfigured else { return }
        sessionConfigured = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    private func url(for name: String) -> URL? {
        if let root = WebAssetsLocator.rootURL {
            let candidate = root.appendingPathComponent("audio/\(name).wav")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return Bundle.main.url(forResource: name, withExtension: "wav")
    }

    func play(_ name: String, volume: Double) {
        configureSessionIfNeeded()
        let level = Float(min(1, max(0, volume)))
        if let existing = effectPlayers[name] {
            existing.volume = level
            existing.currentTime = 0
            _ = existing.play()
            return
        }
        guard let fileURL = url(for: name), let player = try? AVAudioPlayer(contentsOf: fileURL) else { return }
        player.prepareToPlay()
        player.volume = level
        effectPlayers[name] = player
        _ = player.play()
    }

    /// Starts, updates or stops the looping ambient music track.
    func refreshMusic(enabled: Bool, volume: Double) {
        musicWanted = enabled
        let level = Float(min(1, max(0, volume))) * 0.45
        if enabled {
            configureSessionIfNeeded()
            if musicPlayer == nil, let fileURL = url(for: "music"), let player = try? AVAudioPlayer(contentsOf: fileURL) {
                player.numberOfLoops = -1
                player.volume = level
                player.prepareToPlay()
                musicPlayer = player
            }
            guard let music = musicPlayer else { return }
            music.volume = level
            if !music.isPlaying {
                music.currentTime = 0
                _ = music.play()
            }
        } else {
            musicPlayer?.stop()
            musicPlayer?.currentTime = 0
        }
    }

    /// Lowers the music while a game is on screen so sound effects stay clear.
    func duckMusic(_ ducked: Bool, volume: Double) {
        guard let music = musicPlayer, musicWanted else { return }
        let level = Float(min(1, max(0, volume))) * 0.45 * (ducked ? 0.35 : 1.0)
        music.volume = level
    }
}
