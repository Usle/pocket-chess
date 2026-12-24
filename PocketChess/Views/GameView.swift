import SwiftUI

/// The game screen for local pass-and-play, AI games and online hosting.
struct GameView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    @State private var showResignConfirm = false
    @State private var showLeaveConfirm = false

    var body: some View {
        ZStack {
            WalnutBackground()
            VStack(spacing: 5) {
                topBar
                PlayerStrip(color: session.topColor)
                    .padding(.horizontal, 12)
                BoardView()
                    .padding(.horizontal, 10)
                    .layoutPriority(1)
                PlayerStrip(color: session.bottomColor)
                    .padding(.horizontal, 12)
                infoArea
                controls
                if session.isPower {
                    PowerHandView()
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 6)

            if session.showPromotion {
                promotionOverlay
            }
            if let status = session.activeStatus, status.isOver {
                GameOverOverlay(status: status)
            }
            if let message = session.statusMessage {
                VStack {
                    Spacer()
                    Text(message)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.cream)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.danger.opacity(0.92)))
                        .padding(.horizontal, 24)
                        .padding(.bottom, session.isPower ? 150 : 70)
                    Spacer()
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .confirmationDialog("Resign this game?", isPresented: $showResignConfirm, titleVisibility: .visible) {
            Button("Resign", role: .destructive) { session.resign() }
            Button("Keep Playing", role: .cancel) { }
        }
        .confirmationDialog(leaveConfirmTitle, isPresented: $showLeaveConfirm, titleVisibility: .visible) {
            Button(leaveConfirmButton, role: .destructive) { session.leaveGame() }
            Button("Stay", role: .cancel) { }
        }
    }

    private var leaveConfirmTitle: String {
        session.isOnline ? "Close this room?" : "Leave this game?"
    }

    private var leaveConfirmButton: String {
        session.isOnline ? "Close Room" : "Leave Game"
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                showLeaveConfirm = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("Menu")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.gold)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.panel.opacity(0.92)))
            }
            .buttonStyle(.plain)
            Spacer(minLength: 4)
            VStack(spacing: 0) {
                Text(titleText)
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let subtitle = subtitleText {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if session.isOnline {
                HStack(spacing: 5) {
                    Circle()
                        .fill(session.guestConnected ? Theme.success : Theme.gold)
                        .frame(width: 7, height: 7)
                    Text(session.roomCode)
                        .font(.caption.weight(.bold).monospaced())
                        .foregroundStyle(Theme.gold)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.panel.opacity(0.92)))
            } else {
                Text(turnBadge)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.gold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.panel.opacity(0.92)))
            }
        }
        .padding(.horizontal, 12)
    }

    private var titleText: String {
        switch session.mode {
        case .idle:
            return "Pocket Chess"
        case .localStandard:
            return "Pass & Play"
        case .ai(let difficulty):
            return "vs \(difficulty.title) AI"
        case .localPower:
            return "Power Chess · Pass & Play"
        case .onlineStandard:
            return "Host Match"
        case .onlinePower:
            return "Power Chess · Host"
        }
    }

    private var subtitleText: String? {
        switch session.mode {
        case .ai(let difficulty):
            return "You play \(session.playerColor.name) · \(difficulty.stars) of 5 stars"
        case .onlineStandard, .onlinePower:
            if session.guestConnected {
                return "Guest joined from Safari"
            }
            return "Waiting for the guest to reconnect…"
        case .localPower:
            return "\(session.activeSide.name) to move · \(session.powerGame?.events.count ?? 0) turns played"
        case .localStandard:
            return "White and Black share this iPhone"
        case .idle:
            return nil
        }
    }

    private var turnBadge: String {
        if session.aiThinking {
            return "Thinking…"
        }
        if let status = session.activeStatus, status.isOver {
            return "Game over"
        }
        if session.isPower {
            return session.powerGame?.pending != nil ? "Card in play" : "\(session.activeSide.name) to move"
        }
        return "\(session.activeSide.name) to move"
    }

    // MARK: - Event ticker (standard games)

    private var hintText: String? {
        if session.hintThinking { return "Finding a hint…" }
        if let label = session.hintLabel { return "Hint: \(label)" }
        return nil
    }

    @ViewBuilder
    private var infoArea: some View {
        if !session.isPower {
            let log = session.moveLog
            let hint = hintText
            HStack(spacing: 6) {
                Image(systemName: hint == nil ? "list.number" : "lightbulb.fill")
                    .font(.caption2)
                    .foregroundStyle(hint == nil ? Theme.gold : Theme.hint)
                if let hint {
                    Text(hint)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.hint)
                        .lineLimit(1)
                } else if log.isEmpty {
                    Text("Tap a piece to see its legal moves, then tap a highlighted square.")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                } else {
                    Text(log.suffix(5).joined(separator: "   "))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(height: 20)
        }
    }

    // MARK: - Controls

    private var controls: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if session.canUndo {
                    controlButton("Undo", icon: "arrow.uturn.backward") {
                        session.undo()
                    }
                }
                if session.canHint {
                    controlButton(session.hintThinking ? "Hint…" : "Hint", icon: "lightbulb.fill", tint: Theme.hint) {
                        session.requestHint()
                    }
                }
                if session.activeStatus != nil {
                    controlButton("Flip", icon: "arrow.up.arrow.down") {
                        session.toggleBoardOrientation()
                    }
                }
                if let status = session.activeStatus, !status.isOver {
                    drawControls
                    controlButton("Resign", icon: "flag.fill") {
                        showResignConfirm = true
                    }
                }
                if session.isOnline && !session.guestConnected {
                    Text("Opponent offline — clocks paused")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.gold)
                }
            }
            .padding(.horizontal, 12)
        }
        .frame(minHeight: 34)
    }

    @ViewBuilder
    private var drawControls: some View {
        if session.isOnline {
            if session.drawOfferBy == .black {
                controlButton("Accept Draw", icon: "hand.thumbsup.fill", tint: Theme.success) {
                    session.requestOrAcceptDraw()
                }
                controlButton("Decline", icon: "hand.thumbsdown.fill") {
                    session.declineDrawOffer()
                }
            } else {
                controlButton(session.drawOfferBy == .white ? "Cancel Offer" : "Offer Draw", icon: "hand.raised.fill") {
                    session.requestOrAcceptDraw()
                }
            }
        } else {
            controlButton("Draw", icon: "hand.raised.fill") {
                session.requestOrAcceptDraw()
            }
        }
    }

    private func controlButton(_ title: String, icon: String, tint: Color = Theme.gold, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2.weight(.bold))
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(Capsule().fill(Theme.panel.opacity(0.92)))
            .overlay(Capsule().stroke(tint.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Promotion

    private var promotionOverlay: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture { session.cancelPromotion() }
            VStack(spacing: 12) {
                Text("Promote your pawn to")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.cream)
                HStack(spacing: 8) {
                    ForEach([PieceKind.queen, .rook, .bishop, .knight], id: \.self) { kind in
                        Button {
                            session.choosePromotion(kind)
                        } label: {
                            VStack(spacing: 4) {
                                Image(settings.pieceTheme.assetPrefix + promotionPrefix + promotionLetter(kind))
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 52, height: 52)
                                Text(kind.name)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Theme.cream)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.panelLight))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.gold.opacity(0.45), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Button("Cancel") {
                    session.cancelPromotion()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.muted)
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.gold.opacity(0.5), lineWidth: 1.2))
            .padding(20)
        }
    }

    private var promotionPrefix: String {
        session.activeSide == .white ? "w" : "b"
    }

    private func promotionLetter(_ kind: PieceKind) -> String {
        switch kind {
        case .king: return "K"
        case .queen: return "Q"
        case .rook: return "R"
        case .bishop: return "B"
        case .knight: return "N"
        case .pawn: return "P"
        }
    }
}

// MARK: - Player strip

struct PlayerStrip: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    let color: ChessColor

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(color == .white ? Theme.cream : Theme.bgBottom)
                    .frame(width: 26, height: 26)
                    .overlay(Circle().stroke(Theme.gold.opacity(0.5), lineWidth: 1))
                Text(color == .white ? "W" : "B")
                    .font(.caption.weight(.black))
                    .foregroundStyle(color == .white ? Theme.ink : Theme.gold)
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(name)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if isActive && !isOver {
                        Circle()
                            .fill(Theme.gold)
                            .frame(width: 5, height: 5)
                    }
                    if hasShield {
                        Label("Shielded", systemImage: "checkmark.shield.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.protect)
                    }
                }
                capturedRow
            }
            Spacer(minLength: 4)
            if material > 0 {
                Text("+\(material)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Theme.gold)
            }
            if session.isOnline {
                clockView
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.panel.opacity(isActive && !isOver ? 0.95 : 0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(isActive && !isOver ? Theme.gold.opacity(0.7) : Theme.gold.opacity(0.14), lineWidth: 1)
        )
    }

    private var isOver: Bool {
        session.activeStatus?.isOver ?? false
    }

    private var isActive: Bool {
        if session.isOnline {
            return session.guestConnected && session.activeSide == color
        }
        return session.activeSide == color
    }

    private var name: String {
        switch session.mode {
        case .onlineStandard, .onlinePower:
            return color == .white ? "White · Host (this iPhone)" : "Black · Guest (Safari)"
        case .ai(let difficulty):
            return color == session.playerColor
                ? "\(settings.playerName) · \(color.name)"
                : "AI (\(difficulty.title)) · \(color.name)"
        case .localPower:
            return "\(color.name) player"
        case .localStandard:
            return "\(color.name) player"
        case .idle:
            return color.name
        }
    }

    private var captured: [Piece] {
        color == .white ? session.capturedByWhite : session.capturedByBlack
    }

    private var material: Int {
        captured.reduce(0) { $0 + $1.kind.value } / 100
    }

    private var hasShield: Bool {
        session.powerGame?.hasRoyalShield(color) ?? false
    }

    private var capturedRow: some View {
        Group {
            if captured.isEmpty {
                Text("No captures yet")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.muted.opacity(0.85))
            } else {
                HStack(spacing: -3) {
                    ForEach(Array(captured.prefix(12).enumerated()), id: \.offset) { _, piece in
                        Image(settings.pieceTheme.assetPrefix + piece.code)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 17, height: 17)
                    }
                }
            }
        }
        .frame(height: 17, alignment: .leading)
    }

    private var clockView: some View {
        let ms = color == .white ? session.whiteMs : session.blackMs
        let seconds = max(0, ms) / 1000
        let text = String(format: "%d:%02d", seconds / 60, seconds % 60)
        let running = isActive && !isOver
        let low = ms < 30_000
        return Text(text)
            .font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit())
            .foregroundStyle(running ? Theme.ink : (low ? Theme.danger : Theme.cream))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(running ? Theme.gold : Theme.bgBottom.opacity(0.6))
            )
    }
}

// MARK: - Power hand panel

struct PowerHandView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        if let game = session.powerGame {
            let actor = game.pending?.actor ?? game.sideToMove
            let pending = game.pending
            let hand = game.hands[actor]
            let canUse = session.canUseCards(for: actor)
            VStack(spacing: 4) {
                if let pending {
                    promptBar(pending)
                } else {
                    HStack(spacing: 6) {
                        Text("\(actor.name)'s Power Cards")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Theme.gold)
                        if !canUse {
                            Text(blockedHint(actor: actor))
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Text("Each card works once per game")
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.muted.opacity(0.8))
                    }
                    .padding(.horizontal, 16)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(hand) { state in
                            if let card = PowerCardCatalog.card(state.cardID) {
                                cardButton(card: card, used: state.used,
                                           isPendingCard: pending?.cardID == card.id,
                                           enabled: canUse && !state.used && pending == nil && !game.status.isOver)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 2)
                }
                .frame(height: 98)
            }
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.panel.opacity(0.8))
                    .padding(.horizontal, 8)
            )
        }
    }

    private func blockedHint(actor: ChessColor) -> String {
        if session.isOnline {
            if actor == .black {
                return "· The guest plays their cards in Safari"
            }
            return "· Waiting for the guest to reconnect"
        }
        return ""
    }

    @ViewBuilder
    private func promptBar(_ pending: PendingPowerAction) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.caption2)
                    .foregroundStyle(Theme.target)
                Text(pending.prompt)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if !pending.options.isEmpty {
                        ForEach(Array(pending.options.enumerated()), id: \.offset) { index, option in
                            let label = index < pending.optionLabels.count ? pending.optionLabels[index] : option
                            Button {
                                session.powerInputChoice(option)
                            } label: {
                                Text(label)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Theme.ink)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Capsule().fill(LinearGradient(colors: [Theme.gold, Theme.goldDeep], startPoint: .top, endPoint: .bottom)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if pending.allowsFinish {
                        Button {
                            session.powerFinishCard()
                        } label: {
                            Label("Finish", systemImage: "checkmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.ink)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(LinearGradient(colors: [Theme.success, Theme.goldDeep], startPoint: .top, endPoint: .bottom)))
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        session.powerCancelCard()
                    } label: {
                        Label("Cancel", systemImage: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.cream)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Theme.panelLight))
                            .overlay(Capsule().stroke(Theme.gold.opacity(0.35), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 34)
        }
    }

    private func cardButton(card: PowerCard, used: Bool, isPendingCard: Bool, enabled: Bool) -> some View {
        Button {
            session.beginCard(card.id)
            Haptics.impact(.medium)
        } label: {
            VStack(spacing: 3) {
                Image(card.assetName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 54, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(isPendingCard ? Theme.gold : Color.white.opacity(0.12), lineWidth: isPendingCard ? 2.5 : 1)
                    )
                    .overlay(alignment: .bottom) {
                        if used {
                            Text("USED")
                                .font(.system(size: 8, weight: .black))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.black.opacity(0.78)))
                                .padding(.bottom, 3)
                        }
                    }
                    .shadow(color: isPendingCard ? Theme.gold.opacity(0.7) : .clear, radius: 6)
                Text(card.name)
                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    .foregroundStyle(isPendingCard ? Theme.gold : Theme.cream.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .frame(width: 60)
            }
            .opacity(used ? 0.38 : (enabled ? 1 : 0.62))
            .saturation(used ? 0 : 1)
            .scaleEffect(isPendingCard ? 1.05 : 1)
            .animation(.easeOut(duration: 0.16), value: isPendingCard)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

// MARK: - Game over overlay

struct GameOverOverlay: View {
    @EnvironmentObject var session: GameSession
    let status: GameStatus
    @State private var celebrate = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
            GameOverConfetti(active: status.winner != nil)
            VStack(spacing: 12) {
                Image(systemName: iconName)
                    .font(.system(size: 42, weight: .bold))
                    .foregroundStyle(Theme.gold)
                    .shadow(color: Theme.gold.opacity(0.5), radius: 8)
                    .scaleEffect(celebrate ? 1.0 : 0.5)
                    .opacity(celebrate ? 1 : 0)
                Text(headline)
                    .font(.system(.title, design: .rounded).weight(.black))
                    .foregroundStyle(Theme.cream)
                    .multilineTextAlignment(.center)
                Text(status.title)
                    .font(.headline)
                    .foregroundStyle(Theme.gold)
                Text(status.detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 9) {
                    Button {
                        session.playAgain()
                    } label: {
                        Label(againTitle, systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(GoldButtonStyle())
                    Button {
                        session.leaveGame()
                    } label: {
                        Label(menuTitle, systemImage: "house.fill")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false))
                }
                .padding(.top, 6)
            }
            .padding(22)
            .frame(maxWidth: 340)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.gold.opacity(0.55), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
            .padding(22)
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.58)) {
                celebrate = true
            }
        }
    }

    private var againTitle: String {
        session.isOnline ? "Play Again (same room)" : "Play Again"
    }

    private var menuTitle: String {
        session.isOnline ? "Close Room" : "Main Menu"
    }

    private var viewpoint: ChessColor? {
        switch session.mode {
        case .ai:
            return session.playerColor
        case .onlineStandard, .onlinePower:
            return .white
        default:
            return nil
        }
    }

    private var headline: String {
        status.headline(for: viewpoint)
    }

    private var iconName: String {
        if status.winner == nil {
            return "equal.circle.fill"
        }
        if status.kind == .checkmate {
            return "crown.fill"
        }
        return "trophy.fill"
    }
}
