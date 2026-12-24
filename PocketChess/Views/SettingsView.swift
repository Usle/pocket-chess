import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    @State private var showResetConfirm = false

    var body: some View {
        ZStack {
            WalnutBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    ScreenHeader(title: "Settings", subtitle: "Stored on this iPhone only") {
                        session.backToMenu()
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(text: "Board theme")
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                                ForEach(BoardTheme.allCases) { theme in
                                    boardThemeButton(theme)
                                }
                            }
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(text: "Piece theme")
                            HStack(spacing: 10) {
                                ForEach(PieceTheme.allCases) { theme in
                                    pieceThemeButton(theme)
                                }
                            }
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionTitle(text: "Audio")
                            Toggle(isOn: $settings.soundEnabled) {
                                settingLabel("Sound effects", icon: "speaker.wave.2.fill")
                            }
                            .tint(Theme.gold)
                            HStack(spacing: 10) {
                                Image(systemName: "speaker.fill")
                                    .font(.caption)
                                    .foregroundStyle(Theme.muted)
                                Slider(value: $settings.soundVolume, in: 0...1)
                                    .tint(Theme.gold)
                                    .frame(minHeight: 32)
                                Image(systemName: "speaker.wave.3.fill")
                                    .font(.caption)
                                    .foregroundStyle(Theme.muted)
                            }
                            Toggle(isOn: $settings.musicEnabled) {
                                settingLabel("Ambient music loop", icon: "music.note")
                            }
                            .tint(Theme.gold)
                            Button {
                                if settings.soundEnabled {
                                    SoundManager.shared.play("card", volume: settings.soundVolume)
                                }
                            } label: {
                                Label("Play Test Sound", systemImage: "play.circle.fill")
                            }
                            .buttonStyle(GoldButtonStyle(prominent: false))
                            .disabled(!settings.soundEnabled)
                            .opacity(settings.soundEnabled ? 1 : 0.45)
                            Text("All sounds are original and synthesized for Pocket Chess. Volume follows the silent switch.")
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionTitle(text: "Gameplay")
                            Toggle(isOn: $settings.hapticsEnabled) {
                                settingLabel("Haptics", icon: "iphone.radiowaves.left.and.right")
                            }
                            .tint(Theme.gold)
                            Toggle(isOn: $settings.showLegalMoves) {
                                settingLabel("Show legal moves", icon: "circle.dotted")
                            }
                            .tint(Theme.gold)
                            Toggle(isOn: $settings.showCoordinates) {
                                settingLabel("Show board coordinates", icon: "number")
                            }
                            .tint(Theme.gold)
                            Toggle(isOn: $settings.animatePieces) {
                                settingLabel("Animate pieces", icon: "sparkles")
                            }
                            .tint(Theme.gold)
                            Toggle(isOn: $settings.visualEffects) {
                                settingLabel("Visual effects and screen shake", icon: "wand.and.stars")
                            }
                            .tint(Theme.gold)
                            HStack(spacing: 10) {
                                settingLabel("Display name", icon: "person.fill")
                                Spacer(minLength: 4)
                                TextField("You", text: $settings.playerName)
                                    .multilineTextAlignment(.trailing)
                                    .foregroundStyle(Theme.gold)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.words)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.bgBottom.opacity(0.7)))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.gold.opacity(0.25), lineWidth: 1))
                                    .frame(maxWidth: 160)
                            }
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionTitle(text: "Online hosting")
                            Stepper(value: $settings.hostPort, in: 1024...65_535) {
                                HStack {
                                    settingLabel("Host port", icon: "network")
                                    Spacer()
                                    Text("\(settings.hostPort)")
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .foregroundStyle(Theme.gold)
                                }
                            }
                            .tint(Theme.gold)
                            HStack(spacing: 8) {
                                Text("Quick pick")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.muted)
                                Spacer(minLength: 4)
                                ForEach([8080, 8081, 8000], id: \.self) { port in
                                    ChipButton(title: "\(port)", selected: settings.hostPort == port) {
                                        settings.hostPort = port
                                    }
                                }
                            }
                            Text("Default 8080. If the port is busy, Pocket Chess tries the next ports automatically and shows the port it actually uses in the lobby.")
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionTitle(text: "About Pocket Chess")
                            aboutRow("Version", "1.2.0 (3)")
                            aboutRow("Chess engine", "Original Swift engine, verified with perft")
                            aboutRow("Power Cards", "24 cards from the supplied reference sheet")
                            aboutRow("Art and audio", "Original generated assets")
                            aboutRow("Dependencies", "Apple frameworks only")
                        }
                    }
                    Button(role: .destructive) {
                        showResetConfirm = true
                    } label: {
                        Label("Reset to Defaults", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false))
                }
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 30)
            }
        }
        .confirmationDialog("Reset all settings?", isPresented: $showResetConfirm, titleVisibility: .visible) {
            Button("Reset", role: .destructive) {
                settings.resetToDefaults()
                settings.refreshMusic()
                Haptics.notify(.success)
            }
            Button("Cancel", role: .cancel) { }
        }
    }

    private func settingLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(Theme.gold)
                .frame(width: 20)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.cream)
        }
    }

    private func aboutRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .frame(width: 96, alignment: .leading)
            Text(value)
                .font(.caption)
                .foregroundStyle(Theme.cream)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func boardThemeButton(_ theme: BoardTheme) -> some View {
        let selected = settings.boardTheme == theme
        return Button {
            settings.boardTheme = theme
            Haptics.selection()
        } label: {
            HStack(spacing: 8) {
                Image(theme.assetName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 42, height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 1))
                Text(theme.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Spacer(minLength: 2)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.gold)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(7)
            .frame(minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panelLight.opacity(selected ? 0.95 : 0.45)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(selected ? Theme.gold : Theme.gold.opacity(0.15), lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.96))
        .animation(.easeOut(duration: 0.15), value: selected)
    }

    private func pieceThemeButton(_ theme: PieceTheme) -> some View {
        let selected = settings.pieceTheme == theme
        return Button {
            settings.pieceTheme = theme
            Haptics.selection()
        } label: {
            VStack(spacing: 6) {
                HStack(spacing: 2) {
                    Image(theme.assetPrefix + "wK").resizable().scaledToFit().frame(height: 44)
                    Image(theme.assetPrefix + "bQ").resizable().scaledToFit().frame(height: 44)
                }
                Text(theme.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.cream)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.panelLight.opacity(selected ? 0.95 : 0.45)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(selected ? Theme.gold : Theme.gold.opacity(0.15), lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.96))
        .animation(.easeOut(duration: 0.15), value: selected)
    }
}
