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
            GeometryReader { geometry in
                let pendingCard = session.powerGame?.pending != nil
                let metrics = GameLayoutMetrics(width: geometry.size.width, height: geometry.size.height,
                                                isPower: session.isPower, pendingCard: pendingCard)
                VStack(spacing: 4) {
                    topBar
                        .frame(height: metrics.compact ? GameLayoutMetrics.topBarHeight : GameLayoutMetrics.regularTopBarHeight)
                    Spacer(minLength: 0)
                    PlayerStrip(color: session.topColor, compact: metrics.compact)
                        .frame(height: metrics.stripHeight)
                        .padding(.horizontal, 12)
                    BoardView()
                        .frame(width: metrics.boardSide, height: metrics.boardSide)
                        .frame(maxWidth: .infinity)
                    PlayerStrip(color: session.bottomColor, compact: metrics.compact)
                        .frame(height: metrics.stripHeight)
                        .padding(.horizontal, 12)
                    Spacer(minLength: 0)
                    infoArea
                        .frame(height: metrics.infoHeight)
                    GameToolbar(items: controlItems, height: metrics.toolbarHeight)
                    if session.isPower {
                        PowerHandView(compact: metrics.compact, totalHeight: metrics.handHeight)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 4)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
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
        HStack(spacing: 6) {
            PillButton(title: "Menu", icon: "chevron.left") {
                showLeaveConfirm = true
            }
            .accessibilityLabel("Back to menu")
            Spacer(minLength: 2)
            VStack(spacing: 0) {
                Text(titleText)
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                if let subtitle = subtitleText {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 2)
            rightBadge
        }
        .padding(.horizontal, 12)
    }

    @ViewBuilder
    private var rightBadge: some View {
        if session.isOnline {
            HStack(spacing: 5) {
                Circle()
                    .fill(session.guestConnected ? Theme.success : Theme.gold)
                    .frame(width: 7, height: 7)
                Text(session.roomCode)
                    .font(.caption.weight(.bold).monospaced())
                    .foregroundStyle(Theme.gold)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(Capsule().fill(Theme.panel.opacity(0.94)))
            .overlay(Capsule().stroke(Theme.gold.opacity(0.32), lineWidth: 1))
        } else {
            Text(turnBadge)
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 10)
                .frame(height: 34)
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
            let offline = session.isOnline && !session.guestConnected
            HStack(spacing: 6) {
                Image(systemName: hint != nil ? "lightbulb.fill" : (offline ? "wifi.slash" : "list.number"))
                    .font(.caption2)
                    .foregroundStyle(hint != nil ? Theme.hint : (offline ? Theme.danger : Theme.gold))
                if offline {
                    Text("Opponent offline — clocks paused")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                } else if let hint {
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

    /// Every available action. The toolbar lays them out in equal widths, so all
    /// buttons stay visible on every screen without horizontal scrolling.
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
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.danger.opacity(0.94)))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.22), lineWidth: 1))
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
                    .padding(.horizontal, 24)
                    .padding(.bottom, metrics.toolbarHeight + metrics.handHeight + 18)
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
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.panelLight))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.gold.opacity(0.45), lineWidth: 1))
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
            .frame(maxWidth: 340)
            .padding(16)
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

/// Equal-width action buttons that always fit across the screen; no scrolling needed.
struct GameToolbar: View {
    let items: [GameControlItem]
    let height: CGFloat

    var body: some View {
        HStack(spacing: 8) {
            ForEach(items) { item in
                Button {
                    Haptics.selection()
                    item.action()
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: item.icon)
                            .font(.system(size: height < 46 ? 14 : 16, weight: .bold))
                        Text(item.title)
                            .font(.system(size: height < 46 ? 9.5 : 10.5, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(item.tint)
                    .frame(maxWidth: .infinity)
                    .frame(height: max(30, height - 2))
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(LinearGradient(colors: [Theme.panelLight.opacity(0.94), Theme.panel.opacity(0.96)], startPoint: .top, endPoint: .bottom))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(item.tint.opacity(0.34), lineWidth: 1)
                    )
                }
                .buttonStyle(PressScaleButtonStyle(scale: 0.93))
                .disabled(!item.enabled)
                .opacity(item.enabled ? 1 : 0.45)
                .accessibilityLabel(item.title)
            }
            if items.isEmpty {
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12)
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
        HStack(spacing: compact ? 6 : 8) {
            ZStack {
                Circle()
                    .fill(color == .white ? Theme.cream : Theme.bgBottom)
                    .frame(width: compact ? 22 : 26, height: compact ? 22 : 26)
                    .overlay(Circle().stroke(Theme.gold.opacity(0.5), lineWidth: 1))
                Text(color == .white ? "W" : "B")
                    .font((compact ? Font.caption2 : Font.caption).weight(.black))
                    .foregroundStyle(color == .white ? Theme.ink : Theme.gold)
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(name)
                        .font(.system(size: compact ? 11 : 12, weight: .bold))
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
        .padding(.horizontal, compact ? 8 : 10)
        .padding(.vertical, compact ? 2 : 4)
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
                    .font(.system(size: compact ? 8 : 9))
                    .foregroundStyle(Theme.muted.opacity(0.85))
            } else {
                HStack(spacing: -3) {
                    ForEach(Array(captured.prefix(12).enumerated()), id: \.offset) { _, piece in
                        Image(settings.pieceTheme.assetPrefix + piece.code)
                            .resizable()
                            .scaledToFit()
                            .frame(width: compact ? 14 : 17, height: compact ? 14 : 17)
                    }
                }
            }
        }
        .frame(height: compact ? 14 : 17, alignment: .leading)
    }

    private var clockView: some View {
        let ms = color == .white ? session.whiteMs : session.blackMs
        let seconds = max(0, ms) / 1000
        let text = String(format: "%d:%02d", seconds / 60, seconds % 60)
        let running = isActive && !isOver
        let low = ms < 30_000
        return Text(text)
            .font(.system(compact ? .footnote : .subheadline, design: .rounded).weight(.bold).monospacedDigit())
            .foregroundStyle(running ? Theme.ink : (low ? Theme.danger : Theme.cream))
            .padding(.horizontal, compact ? 7 : 9)
            .padding(.vertical, compact ? 3 : 4)
            .background(
                Capsule().fill(running ? Theme.gold : Theme.bgBottom.opacity(0.6))
            )
    }
}

// MARK: - Power hand panel

struct PowerHandView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    var compact = false
    var totalHeight: CGFloat = 0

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
                            .lineLimit(1)
                        if !canUse {
                            Text(blockedHint(actor: actor))
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        Spacer(minLength: 0)
                        if !compact {
                            Text("Each card works once per game")
                                .font(.system(size: 9))
                                .foregroundStyle(Theme.muted.opacity(0.8))
                                .lineLimit(1)
                        }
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
                .frame(height: compact ? 82 : 98)
            }
            .padding(.vertical, compact ? 2 : 4)
            .frame(height: totalHeight > 0 ? totalHeight : nil, alignment: .top)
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
                                    .frame(minHeight: compact ? 30 : 34)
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
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.ink)
                                .padding(.horizontal, 12)
                                .frame(minHeight: compact ? 30 : 34)
                                .background(Capsule().fill(LinearGradient(colors: [Theme.success, Theme.goldDeep], startPoint: .top, endPoint: .bottom)))
                        }
                        .buttonStyle(PressScaleButtonStyle(scale: 0.93))
                    }
                    Button {
                        session.powerCancelCard()
                    } label: {
                        Label("Cancel", systemImage: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.cream)
                            .padding(.horizontal, 12)
                            .frame(minHeight: compact ? 30 : 34)
                            .background(Capsule().fill(Theme.panelLight))
                            .overlay(Capsule().stroke(Theme.gold.opacity(0.35), lineWidth: 1))
                    }
                    .buttonStyle(PressScaleButtonStyle(scale: 0.93))
                }
                .padding(.horizontal, 16)
            }
            .frame(height: compact ? 32 : 34)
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
                    .frame(width: compact ? 46 : 54, height: compact ? 60 : 72)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(LinearGradient(colors: [Color.white.opacity(0.22), Color.clear, Color.black.opacity(0.30)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .blendMode(.screen)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(isPendingCard ? Theme.gold : Color.white.opacity(0.16), lineWidth: isPendingCard ? 2.5 : 1)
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
                    .shadow(color: .black.opacity(0.45), radius: 6, y: 4)
                    .shadow(color: isPendingCard ? Theme.gold.opacity(0.75) : Theme.gold.opacity(0.18), radius: isPendingCard ? 10 : 4)
                    .rotation3DEffect(.degrees(isPendingCard ? 10 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.7)
                    .scaleEffect(isPendingCard ? 1.06 : 1)
                Text(card.name)
                    .font(.system(size: compact ? 8 : 8.5, weight: .bold, design: .rounded))
                    .foregroundStyle(isPendingCard ? Theme.gold : Theme.cream.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .frame(width: compact ? 54 : 60)
            }
            .opacity(used ? 0.38 : (enabled ? 1 : 0.62))
            .saturation(used ? 0 : 1)
            .scaleEffect(isPendingCard ? 1.05 : 1)
            .animation(.easeOut(duration: 0.16), value: isPendingCard)
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.95))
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
            ViewThatFits(in: .vertical) {
                card
                ScrollView(showsIndicators: false) {
                    card
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.58)) {
                celebrate = true
            }
        }
    }

    private var card: some View {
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
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(status.title)
                .font(.headline)
                .foregroundStyle(Theme.gold)
                .multilineTextAlignment(.center)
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
