import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    @State private var showResetConfirm = false

    var body: some View {
        CenteredScreen(maxWidth: 460, spacing: 7) {
            ScreenHeader(title: "Settings", subtitle: "Stored on this iPhone only") {
                session.backToMenu()
            }
            Panel(padding: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    SectionTitle(text: "Board theme")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 5)], spacing: 5) {
                        ForEach(BoardTheme.allCases) { theme in
                            boardThemeButton(theme)
                        }
                    }
                }
            }
            Panel(padding: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    SectionTitle(text: "Piece theme")
                    HStack(spacing: 6) {
                        ForEach(PieceTheme.allCases) { theme in
                            pieceThemeButton(theme)
                        }
                    }
                }
            }
            Panel(padding: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    SectionTitle(text: "Audio")
                    Toggle(isOn: $settings.soundEnabled) {
                        settingLabel("Sound effects", icon: "speaker.wave.2.fill")
                    }
                    .tint(Theme.gold)
                    HStack(spacing: 6) {
                        Image(systemName: "speaker.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.muted)
                        Slider(value: $settings.soundVolume, in: 0...1)
                            .tint(Theme.gold)
                        Image(systemName: "speaker.wave.3.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.muted)
                        Button {
                            if settings.soundEnabled {
                                SoundManager.shared.play("card", volume: settings.soundVolume)
                            }
                        } label: {
                            Image(systemName: "play.circle.fill")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(settings.soundEnabled ? Theme.gold : Theme.muted)
                                .frame(width: 28, height: 26)
                                .background(Capsule().fill(Theme.panelLight))
                                .overlay(Capsule().stroke(Theme.gold.opacity(0.3), lineWidth: 1))
                        }
                        .buttonStyle(PressScaleButtonStyle(scale: 0.93))
                        .disabled(!settings.soundEnabled)
                        .accessibilityLabel("Play test sound")
                    }
                    Toggle(isOn: $settings.musicEnabled) {
                        settingLabel("Ambient music loop", icon: "music.note")
                    }
                    .tint(Theme.gold)
                }
            }
            Panel(padding: 8) {
                VStack(alignment: .leading, spacing: 4) {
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
                    HStack(spacing: 6) {
                        settingLabel("Display name", icon: "person.fill")
                        Spacer(minLength: 2)
                        TextField("You", text: $settings.playerName)
                            .multilineTextAlignment(.trailing)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.gold)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.words)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.bgBottom.opacity(0.7)))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.gold.opacity(0.25), lineWidth: 1))
                            .frame(maxWidth: 120)
                    }
                }
            }
            Panel(padding: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    SectionTitle(text: "Online hosting")
                    HStack(spacing: 6) {
                        settingLabel("Host port", icon: "network")
                        Spacer(minLength: 2)
                        Text("\(settings.hostPort)")
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundStyle(Theme.gold)
                        Stepper("", value: $settings.hostPort, in: 1024...65_535)
                            .labelsHidden()
                            .tint(Theme.gold)
                    }
                    HStack(spacing: 5) {
                        Text("Quick pick")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                        Spacer(minLength: 2)
                        ForEach([8080, 8081, 8000], id: \.self) { port in
                            ChipButton(title: "\(port)", selected: settings.hostPort == port) {
                                settings.hostPort = port
                            }
                        }
                    }
                    Text("Default 8080. If the port is busy, Pocket Chess tries the next ports and shows the port it uses in the lobby.")
                        .font(.system(size: 8.5))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Panel(padding: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    SectionTitle(text: "About")
                    aboutRow("Version", "1.3.0 (5)")
                    aboutRow("Direct Match", "Wi-Fi Aware · iOS 26 · iPhone 12 or newer")
                    aboutRow("Engine", "Original Swift engine, verified with perft")
                    aboutRow("Assets", "24 Power Cards · original art and audio")
                    aboutRow("Dependencies", "Apple frameworks only")
                }
            }
            Button(role: .destructive) {
                showResetConfirm = true
            } label: {
                Label("Reset to Defaults", systemImage: "arrow.counterclockwise")
            }
            .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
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
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 10))
                .foregroundStyle(Theme.gold)
                .frame(width: 16)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func aboutRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .frame(width: 70, alignment: .leading)
            Text(value)
                .font(.system(size: 9.5))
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
            HStack(spacing: 5) {
                Image(theme.assetName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 26, height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 1))
                Text(theme.title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.gold)
                }
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 4)
            .frame(minHeight: 34)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panelLight.opacity(selected ? 0.95 : 0.45)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(selected ? Theme.gold : Theme.gold.opacity(0.14), lineWidth: selected ? 1.3 : 1))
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
            HStack(spacing: 4) {
                Image(theme.assetPrefix + "wK")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 24)
                Image(theme.assetPrefix + "bQ")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 24)
                Text(theme.title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.gold)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panelLight.opacity(selected ? 0.95 : 0.45)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(selected ? Theme.gold : Theme.gold.opacity(0.14), lineWidth: selected ? 1.3 : 1))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.96))
        .animation(.easeOut(duration: 0.15), value: selected)
    }
}
