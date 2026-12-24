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
        let shape = RoundedRectangle(cornerRadius: compact ? 12 : 15, style: .continuous)
        configuration.label
            .font(.system(compact ? .caption : .footnote, design: .rounded).weight(.bold))
            .foregroundStyle(prominent ? Theme.ink : Theme.cream)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.vertical, compact ? 5 : 7)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(minHeight: compact ? 30 : 38)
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
                    prominent ? Color.white.opacity(0.34) : Theme.gold.opacity(0.38),
                    lineWidth: 1
                )
            )
            .shadow(
                color: prominent ? Theme.goldDeep.opacity(0.32) : Color.black.opacity(0.24),
                radius: configuration.isPressed ? 2 : 5,
                y: configuration.isPressed ? 1 : 2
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
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(selected ? Theme.ink : Theme.cream)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(minHeight: 26)
                .background(
                    Capsule().fill(selected
                                   ? AnyShapeStyle(LinearGradient(colors: [Theme.goldBright, tint], startPoint: .top, endPoint: .bottom))
                                   : AnyShapeStyle(Theme.panelLight))
                )
                .overlay(Capsule().stroke(selected ? Color.clear : tint.opacity(0.30), lineWidth: 1))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.93))
    }
}

/// Compact capsule button with an icon and an optional short label.
struct PillButton: View {
    var title: String? = nil
    let icon: String
    var tint: Color = Theme.gold
    var height: CGFloat = 28
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.caption2.weight(.bold))
                if let title {
                    Text(title)
                        .font(.caption2.weight(.bold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(tint)
            .padding(.horizontal, title == nil ? 0 : 8)
            .frame(minWidth: height, minHeight: height)
            .background(Capsule().fill(Theme.panel.opacity(0.94)))
            .overlay(Capsule().stroke(tint.opacity(0.32), lineWidth: 1))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.93))
    }
}

/// Compact menu row: icon, title, optional one-line subtitle and chevron.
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
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(prominent
                              ? AnyShapeStyle(Color.black.opacity(0.14))
                              : AnyShapeStyle(LinearGradient(colors: [Theme.gold.opacity(0.24), Theme.goldDeep.opacity(0.14)], startPoint: .top, endPoint: .bottom)))
                        .frame(width: 28, height: 28)
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(prominent ? Theme.ink : Theme.gold)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 10))
                            .opacity(0.82)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
                Spacer(minLength: 2)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .heavy))
                    .opacity(0.55)
            }
            .foregroundStyle(prominent ? Theme.ink : Theme.cream)
            .padding(.vertical, subtitle == nil ? 6 : 5)
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity)
            .frame(minHeight: subtitle == nil ? 40 : 44)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(prominent
                          ? AnyShapeStyle(Theme.goldGradient)
                          : AnyShapeStyle(LinearGradient(colors: [Theme.panelLight.opacity(0.92), Theme.panel.opacity(0.94)], startPoint: .topLeading, endPoint: .bottomTrailing)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(prominent ? Color.white.opacity(0.32) : Theme.gold.opacity(0.26), lineWidth: 1)
            )
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.975))
        .accessibilityElement(children: .combine)
    }
}

struct Panel<Content: View>: View {
    var padding: CGFloat = 10
    private let content: Content

    init(padding: CGFloat = 10, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.panelGradient)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        LinearGradient(colors: [Theme.gold.opacity(0.34), Theme.gold.opacity(0.10)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.20), radius: 6, y: 3)
    }
}

/// Compact back button, title, optional subtitle and optional trailing badge.
struct ScreenHeader: View {
    let title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button {
                Haptics.selection()
                onBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.gold)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Theme.panel))
                    .overlay(Circle().stroke(Theme.gold.opacity(0.32), lineWidth: 1))
            }
            .buttonStyle(PressScaleButtonStyle(scale: 0.92))
            .accessibilityLabel("Back")
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            Spacer(minLength: 2)
            if let trailing {
                Text(trailing)
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.gold)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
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
            .font(.caption2.weight(.bold))
            .tracking(1.0)
            .foregroundStyle(Theme.gold)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StarRow: View {
    let count: Int

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<5, id: \.self) { index in
                Image(systemName: index < count ? "star.fill" : "star")
                    .font(.system(size: 8))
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

/// Standard screen wrapper: centered content, compact padding and a scroll
/// fallback only when the content is taller than the screen.
struct CenteredScreen<Content: View>: View {
    var maxWidth: CGFloat = 480
    var spacing: CGFloat = 8
    private let content: Content

    init(maxWidth: CGFloat = 480, spacing: CGFloat = 8, @ViewBuilder content: () -> Content) {
        self.maxWidth = maxWidth
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        ZStack {
            WalnutBackground()
            GeometryReader { geometry in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: spacing) {
                        content
                    }
                    .frame(maxWidth: maxWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(minHeight: geometry.size.height, alignment: .center)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }
}
