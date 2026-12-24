import SwiftUI

/// Shared visual language: dark walnut, warm gold and cream.
enum Theme {
    static let bgTop = Color(red: 0.17, green: 0.105, blue: 0.07)
    static let bgBottom = Color(red: 0.07, green: 0.045, blue: 0.03)
    static let panel = Color(red: 0.22, green: 0.145, blue: 0.095)
    static let panelLight = Color(red: 0.31, green: 0.205, blue: 0.13)
    static let gold = Color(red: 0.94, green: 0.74, blue: 0.38)
    static let goldBright = Color(red: 0.99, green: 0.85, blue: 0.52)
    static let goldDeep = Color(red: 0.69, green: 0.48, blue: 0.20)
    static let cream = Color(red: 0.97, green: 0.93, blue: 0.84)
    static let muted = Color(red: 0.74, green: 0.65, blue: 0.54)
    static let danger = Color(red: 0.88, green: 0.33, blue: 0.28)
    static let success = Color(red: 0.44, green: 0.78, blue: 0.47)
    static let ink = Color(red: 0.16, green: 0.10, blue: 0.05)
    static let select = Color(red: 0.98, green: 0.83, blue: 0.28)
    static let lastMove = Color(red: 0.95, green: 0.78, blue: 0.35)
    static let target = Color(red: 0.36, green: 0.86, blue: 0.96)
    static let protect = Color(red: 0.47, green: 0.74, blue: 1.0)
    static let hint = Color(red: 0.42, green: 0.80, blue: 1.0)

    /// Warm gold fill used for primary buttons and badges.
    static let goldGradient = LinearGradient(
        colors: [Color(red: 0.99, green: 0.86, blue: 0.55), Color(red: 0.94, green: 0.74, blue: 0.38), Color(red: 0.69, green: 0.48, blue: 0.20)],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Soft raised surface used for panels and secondary buttons.
    static let panelGradient = LinearGradient(
        colors: [Color(red: 0.31, green: 0.205, blue: 0.13).opacity(0.92), Color(red: 0.22, green: 0.145, blue: 0.095).opacity(0.95)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

struct WalnutBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Theme.gold.opacity(0.10), Color.clear], center: .top, startRadius: 20, endRadius: 430)
            Image("bg_walnut")
                .resizable()
                .scaledToFill()
                .opacity(0.10)
                .blendMode(.screen)
        }
        .ignoresSafeArea()
    }
}

/// Gives every tappable card, tile and icon button a quick spring press feedback.
struct PressScaleButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

/// Primary and secondary call-to-action buttons with fill, border and press shadow.
struct GoldButtonStyle: ButtonStyle {
    var prominent = true
    var tint: Color = Theme.gold
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 16 : 20, style: .continuous)
        configuration.label
            .font(.system(compact ? .footnote : .subheadline, design: .rounded).weight(.bold))
            .foregroundStyle(prominent ? Theme.ink : Theme.cream)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.vertical, compact ? 7 : 10)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .frame(minHeight: compact ? 36 : 44)
            .background(
                shape.fill(
                    prominent
                        ? AnyShapeStyle(
                            LinearGradient(
                                colors: [Theme.goldBright, tint, Theme.goldDeep],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        : AnyShapeStyle(
                            LinearGradient(
                                colors: [Theme.panelLight, Theme.panel],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                )
            )
            .overlay(
                shape.stroke(
                    prominent ? Color.white.opacity(0.38) : Theme.gold.opacity(0.40),
                    lineWidth: 1
                )
            )
            .shadow(
                color: prominent ? Theme.goldDeep.opacity(0.38) : Color.black.opacity(0.28),
                radius: configuration.isPressed ? 2 : 8,
                y: configuration.isPressed ? 1 : 4
            )
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .animation(.spring(response: 0.24, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Small capsule button for quick picks and options.
struct ChipButton: View {
    let title: String
    var selected = false
    var tint: Color = Theme.gold
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Text(title)
                .font(.footnote.weight(.bold).monospacedDigit())
                .foregroundStyle(selected ? Theme.ink : Theme.cream)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(minHeight: 30)
                .background(
                    Capsule().fill(selected
                                   ? AnyShapeStyle(LinearGradient(colors: [Theme.goldBright, tint], startPoint: .top, endPoint: .bottom))
                                   : AnyShapeStyle(Theme.panelLight))
                )
                .overlay(Capsule().stroke(selected ? Color.clear : tint.opacity(0.32), lineWidth: 1))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.93))
    }
}

/// Compact capsule button with an icon and an optional short label.
struct PillButton: View {
    var title: String? = nil
    let icon: String
    var tint: Color = Theme.gold
    var height: CGFloat = 32
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.footnote.weight(.bold))
                if let title {
                    Text(title)
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(tint)
            .padding(.horizontal, title == nil ? 0 : 10)
            .frame(minWidth: height, minHeight: height)
            .background(Capsule().fill(Theme.panel.opacity(0.94)))
            .overlay(Capsule().stroke(tint.opacity(0.34), lineWidth: 1))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.93))
    }
}

struct MenuButton: View {
    let title: String
    var subtitle: String? = nil
    let icon: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(prominent
                              ? AnyShapeStyle(Color.black.opacity(0.14))
                              : AnyShapeStyle(LinearGradient(colors: [Theme.gold.opacity(0.26), Theme.goldDeep.opacity(0.16)], startPoint: .top, endPoint: .bottom)))
                        .frame(width: 36, height: 36)
                    Image(systemName: icon)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(prominent ? Theme.ink : Theme.gold)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .opacity(0.86)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .heavy))
                    .opacity(0.6)
                    .frame(width: 24, height: 24)
            }
            .foregroundStyle(prominent ? Theme.ink : Theme.cream)
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .frame(minHeight: 54)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(prominent
                          ? AnyShapeStyle(Theme.goldGradient)
                          : AnyShapeStyle(LinearGradient(colors: [Theme.panelLight.opacity(0.92), Theme.panel.opacity(0.94)], startPoint: .topLeading, endPoint: .bottomTrailing)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(prominent ? Color.white.opacity(0.34) : Theme.gold.opacity(0.30), lineWidth: 1)
            )
            .shadow(color: prominent ? Theme.goldDeep.opacity(0.32) : Color.black.opacity(0.22), radius: 6, y: 3)
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.975))
        .accessibilityElement(children: .combine)
    }
}

struct Panel<Content: View>: View {
    var padding: CGFloat = 14
    private let content: Content

    init(padding: CGFloat = 14, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Theme.panelGradient)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(
                        LinearGradient(colors: [Theme.gold.opacity(0.38), Theme.gold.opacity(0.12)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.22), radius: 10, y: 4)
    }
}

struct ScreenHeader: View {
    let title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.selection()
                onBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(Theme.gold)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.panel))
                    .overlay(Circle().stroke(Theme.gold.opacity(0.34), lineWidth: 1))
            }
            .buttonStyle(PressScaleButtonStyle(scale: 0.92))
            .accessibilityLabel("Back")
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing)
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.gold)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.panel))
                    .overlay(Capsule().stroke(Theme.gold.opacity(0.28), lineWidth: 1))
            }
        }
    }
}

struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.bold))
            .tracking(1.4)
            .foregroundStyle(Theme.gold)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StarRow: View {
    let count: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<5, id: \.self) { index in
                Image(systemName: index < count ? "star.fill" : "star")
                    .font(.caption2)
                    .foregroundStyle(index < count ? Theme.gold : Theme.muted.opacity(0.4))
            }
        }
    }
}

struct PieceImageView: View {
    let code: String
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        Image(settings.pieceTheme.assetPrefix + code)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
    }
}
