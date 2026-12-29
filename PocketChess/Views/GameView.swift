import SwiftUI

/// The game screen for local pass-and-play, AI games and online hosting.
/// The board, player strips, toolbar and Power hand form one centered column
/// that always fits the screen.
struct GameView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    @State private var showResignConfirm = false
    @State private var showLeaveConfirm = false

    var body: some View {
        ZStack {
            WalnutBackground()
            GeometryReader { geometry in
                let pendingCard = session.powerGame?.pending != nil
                let metrics = GameLayoutMetrics(width: min(geometry.size.width, 460), height: geometry.size.height,
                                                isPower: session.isPower, pendingCard: pendingCard)
                VStack(spacing: 2) {
                    topBar
                        .frame(height: metrics.topBarHeight)
                    Spacer(minLength: 0)
                    ScaledFit(width: metrics.boardSide,
                              maxHeight: max(120, geometry.size.height - metrics.topBarHeight - 10)) {
                        VStack(spacing: GameLayoutMetrics.gap) {
                            PlayerStrip(color: session.topColor, compact: metrics.compact)
                                .frame(height: metrics.stripHeight)
                            BoardView()
                                .frame(width: metrics.boardSide, height: metrics.boardSide)
                            PlayerStrip(color: session.bottomColor, compact: metrics.compact)
                                .frame(height: metrics.stripHeight)
                            infoArea
                                .frame(height: metrics.infoHeight)
                            GameToolbar(items: controlItems, height: metrics.toolbarHeight,
                                        availableWidth: metrics.boardSide)
                            if session.isPower {
                                PowerHandView(compact: metrics.compact, totalHeight: metrics.handHeight)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 2)
                .padding(.bottom, 2)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .overlay(alignment: .bottom) {
                    statusToast(metrics: metrics)
                }
            }

            if session.showPromotion {
                promotionOverlay
            }
            if let status = session.activeStatus, status.isOver {
                GameOverOverlay(status: status)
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
        HStack(spacing: 5) {
            PillButton(title: "Menu", icon: "chevron.left", height: 26) {
                showLeaveConfirm = true
            }
            .accessibilityLabel("Back to menu")
            Spacer(minLength: 2)
            VStack(spacing: 0) {
                Text(titleText)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                if let subtitle = subtitleText {
                    Text(subtitle)
                        .font(.system(size: 8.5))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 2)
            rightBadge
        }
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Theme.panel.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Theme.gold.opacity(0.20), lineWidth: 1)
        )
        .padding(.horizontal, 6)
    }

    @ViewBuilder
    private var rightBadge: some View {
        if session.isOnline {
            HStack(spacing: 4) {
                Circle()
                    .fill(session.guestConnected ? Theme.success : Theme.gold)
                    .frame(width: 6, height: 6)
                Text(session.roomCode)
                    .font(.caption2.weight(.bold).monospaced())
                    .foregroundStyle(Theme.gold)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(Capsule().fill(Theme.panel.opacity(0.94)))
            .overlay(Capsule().stroke(Theme.gold.opacity(0.32), lineWidth: 1))
        } else {
            Text(turnBadge)
                .font(.caption2.weight(.bold))
                .foregroundStyle(Theme.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(Capsule().fill(Theme.panel.opacity(0.94)))
                .overlay(Capsule().stroke(Theme.gold.opacity(0.32), lineWidth: 1))
        }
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
            return "Power Chess"
        case .onlineStandard:
            return session.isNearbyHost ? "Direct Match" : "Host Match"
        case .onlinePower:
            return session.isNearbyHost ? "Power Chess · Direct" : "Power Chess · Host"
        }
    }

    private var subtitleText: String? {
        switch session.mode {
        case .ai(let difficulty):
            return "You play \(session.playerColor.name) · \(difficulty.stars) of 5 stars"
        case .onlineStandard, .onlinePower:
            if session.guestConnected {
                return session.isNearbyHost ? "Guest joined from the other iPhone" : "Guest joined from Safari"
            }
            return session.isNearbyHost
                ? "Waiting for the other iPhone to reconnect…"
                : "Waiting for the guest to reconnect…"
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
            let offline = session.isOnline && !session.guestConnected
            HStack(spacing: 4) {
                Image(systemName: hint != nil ? "lightbulb.fill" : (offline ? "wifi.slash" : "list.number"))
                    .font(.system(size: 8))
                    .foregroundStyle(hint != nil ? Theme.hint : (offline ? Theme.danger : Theme.gold))
                if offline {
                    Text("Opponent offline — clocks paused")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Theme.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                } else if let hint {
                    Text(hint)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Theme.hint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                } else if log.isEmpty {
                    Text("Tap a piece, then tap a highlighted square.")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                } else {
                    Text(log.suffix(5).joined(separator: "  "))
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            .frame(height: 14)
        }
    }

    // MARK: - Controls

    /// Every available action, centered under the board in equal-width buttons.
    private var controlItems: [GameControlItem] {
        var items: [GameControlItem] = []
        if session.canUndo {
            items.append(GameControlItem(id: "undo", title: "Undo", icon: "arrow.uturn.backward") {
                session.undo()
            })
        }
        if session.canHint || session.hintThinking {
            items.append(GameControlItem(id: "hint", title: session.hintThinking ? "Hint…" : "Hint", icon: "lightbulb.fill",
                                         tint: Theme.hint, enabled: !session.hintThinking) {
                session.requestHint()
            })
        }
        if session.activeStatus != nil {
            items.append(GameControlItem(id: "flip", title: "Flip", icon: "arrow.up.arrow.down") {
                session.toggleBoardOrientation()
            })
        }
        if let status = session.activeStatus, !status.isOver {
            if session.isOnline {
                if session.drawOfferBy == .black {
                    items.append(GameControlItem(id: "accept", title: "Accept", icon: "hand.thumbsup.fill", tint: Theme.success) {
                        session.requestOrAcceptDraw()
                    })
                    items.append(GameControlItem(id: "decline", title: "Decline", icon: "hand.thumbsdown.fill") {
                        session.declineDrawOffer()
                    })
                } else {
                    items.append(GameControlItem(id: "draw", title: session.drawOfferBy == .white ? "Cancel" : "Draw", icon: "hand.raised.fill") {
                        session.requestOrAcceptDraw()
                    })
                }
            } else {
                items.append(GameControlItem(id: "draw", title: "Draw", icon: "hand.raised.fill") {
                    session.requestOrAcceptDraw()
                })
            }
            items.append(GameControlItem(id: "resign", title: "Resign", icon: "flag.fill", tint: Theme.danger) {
                showResignConfirm = true
            })
        }
        return items
    }

    private func statusToast(metrics: GameLayoutMetrics) -> some View {
        Group {
            if let message = session.statusMessage {
                Text(message)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.cream)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.danger.opacity(0.94)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.22), lineWidth: 1))
                    .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                    .padding(.horizontal, 20)
                    .padding(.bottom, metrics.handHeight + metrics.toolbarHeight + 14)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: session.statusMessage)
        .allowsHitTesting(false)
    }

    // MARK: - Promotion

    private var promotionOverlay: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture { session.cancelPromotion() }
            VStack(spacing: 7) {
                Text("Promote your pawn to")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.cream)
                HStack(spacing: 5) {
                    ForEach([PieceKind.queen, .rook, .bishop, .knight], id: \.self) { kind in
                        Button {
                            session.choosePromotion(kind)
                        } label: {
                            VStack(spacing: 2) {
                                PieceImageView(code: promotionPrefix + promotionLetter(kind))
                                    .frame(width: 40, height: 40)
                                Text(kind.name)
                                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(Theme.cream)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.panelLight))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.gold.opacity(0.45), lineWidth: 1))
                        }
                        .buttonStyle(PressScaleButtonStyle(scale: 0.94))
                    }
                }
                Button {
                    session.cancelPromotion()
                } label: {
                    Label("Cancel", systemImage: "xmark")
                }
                .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
            }
            .frame(maxWidth: 290)
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.gold.opacity(0.5), lineWidth: 1.2))
            .padding(16)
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

// MARK: - Action toolbar

/// One action shown in the game toolbar.
struct GameControlItem: Identifiable {
    let id: String
    let title: String
    let icon: String
    var tint: Color = Theme.gold
    var enabled: Bool = true
    let action: () -> Void
}

/// Centered row of compact action buttons that always fits under the board.
struct GameToolbar: View {
    let items: [GameControlItem]
    let height: CGFloat
    var availableWidth: CGFloat = 360

    var body: some View {
        let count = max(items.count, 1)
        let spacing: CGFloat = 5
        let itemWidth = min(74, max(40, (availableWidth - spacing * CGFloat(count - 1) - 4) / CGFloat(count)))
        HStack(spacing: spacing) {
            ForEach(items) { item in
                Button {
                    Haptics.selection()
                    item.action()
                } label: {
                    VStack(spacing: 0) {
                        Image(systemName: item.icon)
                            .font(.system(size: height < 36 ? 11 : 12, weight: .bold))
                        Text(item.title)
                            .font(.system(size: height < 36 ? 8 : 9, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(Theme.cream)
                    .frame(width: itemWidth, height: max(26, height - 2))
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(LinearGradient(colors: [Theme.panelLight.opacity(0.94), Theme.panel.opacity(0.96)], startPoint: .top, endPoint: .bottom))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(item.tint.opacity(0.32), lineWidth: 1)
                    )
                }
                .buttonStyle(PressScaleButtonStyle(scale: 0.93))
                .disabled(!item.enabled)
                .opacity(item.enabled ? 1 : 0.45)
                .accessibilityLabel(item.title)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
    }
}

// MARK: - Player strip

struct PlayerStrip: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    let color: ChessColor
    var compact = false

    var body: some View {
        let active = isActive && !isOver
        HStack(spacing: compact ? 5 : 7) {
            ZStack {
                Circle()
                    .fill(color == .white ? Theme.cream : Theme.bgBottom)
                    .frame(width: compact ? 19 : 21, height: compact ? 19 : 21)
                    .overlay(Circle().stroke(Theme.gold.opacity(0.55), lineWidth: 1))
                Text(color == .white ? "W" : "B")
                    .font(.system(size: compact ? 8 : 9, weight: .black))
                    .foregroundStyle(color == .white ? Theme.ink : Theme.gold)
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    Text(name)
                        .font(.system(size: compact ? 9.5 : 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(active ? Theme.goldBright : Theme.cream)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    if active {
                        Circle()
                            .fill(Theme.gold)
                            .frame(width: 4, height: 4)
                    }
                    if hasShield {
                        Label("Shield", systemImage: "checkmark.shield.fill")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(Theme.protect)
                            .lineLimit(1)
                    }
                }
                capturedRow
            }
            Spacer(minLength: 2)
            if material > 0 {
                Text("+\(material)")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.gold)
                    .padding(.horizontal, 4)
                    .frame(minHeight: 18)
                    .background(Capsule().fill(Theme.gold.opacity(0.16)))
            }
            if session.isOnline {
                clockView
            }
        }
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: active
                            ? [Theme.panelLight.opacity(0.98), Theme.panel.opacity(0.96)]
                            : [Theme.panel.opacity(0.68), Theme.panel.opacity(0.54)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(active ? Theme.gold.opacity(0.85) : Theme.gold.opacity(0.16), lineWidth: active ? 1.3 : 1)
        )
        .shadow(color: active ? Theme.gold.opacity(0.16) : .clear, radius: 4, y: 1)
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
            if color == .white { return "White · Host" }
            return session.isNearbyHost ? "Black · Guest iPhone" : "Black · Guest Safari"
        case .ai(let difficulty):
            return color == session.playerColor
                ? "\(settings.playerName) · \(color.name)"
                : "AI \(difficulty.title) · \(color.name)"
        case .localPower, .localStandard:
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
                    .font(.system(size: compact ? 7 : 8))
                    .foregroundStyle(Theme.muted.opacity(0.85))
            } else {
                HStack(spacing: -3) {
                    ForEach(Array(captured.prefix(12).enumerated()), id: \.offset) { _, piece in
                        Image(settings.pieceTheme.assetPrefix + piece.code)
                            .resizable()
                            .scaledToFit()
                            .frame(width: compact ? 11 : 13, height: compact ? 11 : 13)
                    }
                }
            }
        }
        .frame(height: compact ? 11 : 13, alignment: .leading)
    }

    private var clockView: some View {
        let ms = color == .white ? session.whiteMs : session.blackMs
        let seconds = max(0, ms) / 1000
        let text = String(format: "%d:%02d", seconds / 60, seconds % 60)
        let running = isActive && !isOver
        let low = ms < 30_000
        return Text(text)
            .font(.system(size: compact ? 10 : 11, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(running ? Theme.ink : (low ? Theme.danger : Theme.cream))
            .padding(.horizontal, compact ? 6 : 8)
            .frame(minHeight: compact ? 20 : 22)
            .background(
                Capsule().fill(
                    running
                        ? AnyShapeStyle(Theme.goldGradient)
                        : AnyShapeStyle(Theme.bgBottom.opacity(0.65))
                )
            )
            .overlay(Capsule().stroke(Theme.gold.opacity(running ? 0.0 : 0.20), lineWidth: 1))
    }
}

// MARK: - Power hand panel

struct PowerHandView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    var compact = false
    var totalHeight: CGFloat = 0
    @State private var inspectedCard: PowerCard?

    private var handCardHeight: CGFloat { compact ? 42 : 50 }

    var body: some View {
        if let game = session.powerGame {
            let actor = game.pending?.actor ?? game.sideToMove
            let pending = game.pending
            let hand = game.hands[actor]
            let canUse = session.canUseCards(for: actor)
            VStack(spacing: 2) {
                if let pending {
                    promptBar(pending)
                } else {
                    HStack(spacing: 4) {
                        Text(actor == .white ? "White's Power Cards" : "Black's Power Cards")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.gold)
                            .lineLimit(1)
                        if !canUse {
                            Text(blockedHint(actor: actor))
                                .font(.system(size: 8.5))
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }
                        Spacer(minLength: 2)
                        Text("Tap to play · \u{24D8} inspect")
                            .font(.system(size: 7.5, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 13)
                }
                HStack(spacing: compact ? 3 : 4) {
                    ForEach(hand) { state in
                        if let card = PowerCardCatalog.card(state.cardID) {
                            cardSlot(card: card, used: state.used,
                                     isPendingCard: pending?.cardID == card.id,
                                     enabled: canUse && !state.used && pending == nil && !game.status.isOver)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: handCardHeight + (compact ? 14 : 16))
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .frame(height: totalHeight > 0 ? totalHeight : nil, alignment: .top)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.panel.opacity(0.82))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.gold.opacity(0.22), lineWidth: 1)
            )
            .sheet(item: $inspectedCard) { card in
                CardDetailSheet(card: card)
            }
        }
    }

    private func blockedHint(actor: ChessColor) -> String {
        if session.isOnline {
            if actor == .black {
                return session.isNearbyHost
                    ? "· Guest plays their cards on their iPhone"
                    : "· Guest plays their cards in Safari"
            }
            return session.isNearbyHost
                ? "· Waiting for the guest iPhone"
                : "· Waiting for the guest to reconnect"
        }
        return ""
    }

    @ViewBuilder
    private func promptBar(_ pending: PendingPowerAction) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 8))
                    .foregroundStyle(Theme.target)
                Text(pending.prompt)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            HStack(spacing: 4) {
                if !pending.options.isEmpty {
                    ForEach(Array(pending.options.enumerated()), id: \.offset) { index, option in
                        let label = index < pending.optionLabels.count ? pending.optionLabels[index] : option
                        Button {
                            session.powerInputChoice(option)
                        } label: {
                            Text(label)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                                .padding(.horizontal, 8)
                                .frame(minHeight: 24)
                                .frame(maxWidth: .infinity)
                                .background(Capsule().fill(Theme.goldGradient))
                        }
                        .buttonStyle(PressScaleButtonStyle(scale: 0.93))
                    }
                }
                if pending.allowsFinish {
                    Button {
                        session.powerFinishCard()
                    } label: {
                        Label("Finish", systemImage: "checkmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .frame(minHeight: 24)
                            .background(Capsule().fill(LinearGradient(colors: [Theme.success, Theme.goldDeep], startPoint: .top, endPoint: .bottom)))
                    }
                    .buttonStyle(PressScaleButtonStyle(scale: 0.93))
                }
                Button {
                    session.powerCancelCard()
                } label: {
                    Label("Cancel", systemImage: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 24)
                        .background(Capsule().fill(Theme.panelLight))
                        .overlay(Capsule().stroke(Theme.gold.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(PressScaleButtonStyle(scale: 0.93))
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
        }
    }

    private func cardSlot(card: PowerCard, used: Bool, isPendingCard: Bool, enabled: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            Button {
                session.beginCard(card.id)
                Haptics.impact(.medium)
            } label: {
                VStack(spacing: 2) {
                    Image(card.assetName)
                        .resizable()
                        .interpolation(settings.graphicsQuality.usesHighQualityImages ? .high : .low)
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .frame(height: handCardHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(isPendingCard ? Theme.gold : Color.white.opacity(0.18), lineWidth: isPendingCard ? 2 : 1)
                        )
                        .overlay(alignment: .bottom) {
                            if used {
                                Text("USED")
                                    .font(.system(size: 6, weight: .black))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 3)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.black.opacity(0.80)))
                                    .padding(.bottom, 2)
                            }
                        }
                        .shadow(color: isPendingCard ? Theme.gold.opacity(0.55) : Color.black.opacity(0.30),
                                radius: isPendingCard ? 5 : 2, y: 1)
                    Text(card.name)
                        .font(.system(size: 7, weight: .bold, design: .rounded))
                        .foregroundStyle(isPendingCard ? Theme.gold : Theme.cream.opacity(0.92))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity)
                .opacity(used ? 0.42 : (enabled ? 1 : 0.78))
                .saturation(used ? 0 : 1)
                .scaleEffect(isPendingCard ? 1.04 : 1)
                .animation(settings.motionEnabled ? .easeOut(duration: 0.16) : nil, value: isPendingCard)
            }
            .buttonStyle(PressScaleButtonStyle(scale: 0.95))
            .disabled(!enabled)
            Button {
                Haptics.selection()
                inspectedCard = card
            } label: {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: compact ? 11 : 12, weight: .bold))
                    .foregroundStyle(Theme.goldBright)
                    .frame(width: compact ? 19 : 21, height: compact ? 19 : 21)
                    .background(Circle().fill(Theme.bgBottom.opacity(0.84)))
                    .overlay(Circle().stroke(Theme.gold.opacity(0.5), lineWidth: 1))
            }
            .buttonStyle(PressScaleButtonStyle(scale: 0.9))
            .accessibilityLabel("Inspect \(card.name)")
            .offset(x: 1, y: -3)
        }
    }
}

// MARK: - Game over overlay

struct GameOverOverlay: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    let status: GameStatus
    @State private var celebrate = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
            if settings.confettiEnabled, status.winner != nil {
                GameOverConfetti(active: true)
            }
            GeometryReader { geometry in
                let width = min(320, max(220, geometry.size.width - 32))
                ScaledFit(width: width, maxHeight: max(160, geometry.size.height - 32)) {
                    card
                        .frame(maxWidth: .infinity)
                }
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .center)
            }
        }
        .onAppear {
            withAnimation(settings.motionEnabled ? .spring(response: 0.5, dampingFraction: 0.58) : nil) {
                celebrate = true
            }
        }
    }

    private var card: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Theme.gold.opacity(0.32), Theme.goldDeep.opacity(0.18)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 46, height: 46)
                Image(systemName: iconName)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(Theme.gold)
            }
            .scaleEffect(celebrate ? 1.0 : 0.5)
            .opacity(celebrate ? 1 : 0)
            Text(headline)
                .font(.system(size: 17, weight: .black, design: .rounded))
                .foregroundStyle(Theme.cream)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(status.title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Theme.gold)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            Text(status.detail)
                .font(.system(size: 10))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 5) {
                Button {
                    session.playAgain()
                } label: {
                    Label(againTitle, systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(GoldButtonStyle(compact: true))
                Button {
                    session.leaveGame()
                } label: {
                    Label(menuTitle, systemImage: "house.fill")
                }
                .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
            }
            .padding(.top, 1)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [Theme.panelLight.opacity(0.96), Theme.panel], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.gold.opacity(0.55), lineWidth: 1.2))
        .shadow(color: .black.opacity(0.5), radius: 12, y: 5)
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
