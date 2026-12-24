import SwiftUI

/// Shared visual language: dark walnut, warm gold and cream.
enum Theme {
    static let bgTop = Color(red: 0.17, green: 0.105, blue: 0.07)
    static let bgBottom = Color(red: 0.07, green: 0.045, blue: 0.03)
    static let panel = Color(red: 0.22, green: 0.145, blue: 0.095)
    static let panelLight = Color(red: 0.31, green: 0.205, blue: 0.13)
    static let gold = Color(red: 0.94, green: 0.74, blue: 0.38)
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
}

struct WalnutBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            Image("bg_walnut")
                .resizable()
                .scaledToFill()
                .opacity(0.10)
                .blendMode(.screen)
        }
        .ignoresSafeArea()
    }
}

struct GoldButtonStyle: ButtonStyle {
    var prominent = true
    var tint: Color = Theme.gold

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded).weight(.semibold))
            .foregroundStyle(prominent ? Theme.ink : Theme.cream)
            .padding(.vertical, 13)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(prominent
                          ? AnyShapeStyle(LinearGradient(colors: [tint, Theme.goldDeep], startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(LinearGradient(colors: [Theme.panelLight, Theme.panel], startPoint: .top, endPoint: .bottom)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Theme.gold.opacity(prominent ? 0.0 : 0.45), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct MenuButton: View {
    let title: String
    var subtitle: String? = nil
    let icon: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(.headline, design: .rounded).weight(.semibold))
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .opacity(0.88)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .opacity(0.55)
            }
            .foregroundStyle(prominent ? Theme.ink : Theme.cream)
            .padding(.vertical, 13)
            .padding(.horizontal, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(prominent
                          ? AnyShapeStyle(LinearGradient(colors: [Theme.gold, Theme.goldDeep], startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(LinearGradient(colors: [Theme.panelLight.opacity(0.9), Theme.panel.opacity(0.9)], startPoint: .topLeading, endPoint: .bottomTrailing)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Theme.gold.opacity(prominent ? 0 : 0.32), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct Panel<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.panel.opacity(0.86))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.gold.opacity(0.22), lineWidth: 1)
            )
    }
}

struct ScreenHeader: View {
    let title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(Theme.gold)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.panel))
                    .overlay(Circle().stroke(Theme.gold.opacity(0.3), lineWidth: 1))
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.cream)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing)
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.gold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.panel))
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
