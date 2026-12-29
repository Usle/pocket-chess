import SwiftUI

/// Guest screen for Direct Match. Before the first snapshot arrives it shows
/// a small lobby; after that it renders the host's snapshots on the same
/// board layout as the host, with Black at the bottom.
struct NearbyGuestView: View {
    @EnvironmentObject var session: GameSession
    @ObservedObject var guest: NearbyGuestController

    var body: some View {
        if let snapshot = guest.snapshot {
            NearbyGuestBoardScreen(guest: guest, snapshot: snapshot)
        } else {
            lobby
        }
    }

    // MARK: - Lobby (no snapshot yet)

    private var lobby: some View {
        CenteredScreen(maxWidth: 440, spacing: 8) {
            ScreenHeader(title: "Join Direct Match", subtitle: "Guest · No Wi-Fi or data needed") {
                session.leaveNearby()
            }
            if let reason = guest.unsupportedReason {
                Panel(padding: 8) {
                    VStack(spacing: 4) {
                        Label("Not available on this device", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.gold)
                        Text(reason)
                            .font(.system(size: 9.5))
                            .foregroundStyle(Theme.cream.opacity(0.9))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                }
                Button {
                    session.leaveNearby()
                } label: {
                    Label("Back to Menu", systemImage: "chevron.left")
                }
                .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
            } else {
                Panel(padding: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Join with no network", systemImage: "iphone.radiowaves.left.and.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.gold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        step("1", "On the host iPhone, choose Direct Match and Host.")
                        step("2", "Tap Pair Host iPhone below. Pick the host iPhone in the list.")
                        step("3", "Confirm the pairing on both iPhones. The game starts by itself.")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                NearbyPairingButton(role: .guest)
                Panel(padding: 8) {
                    VStack(spacing: 5) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(lobbyStatusColor)
                                .frame(width: 6, height: 6)
                            Text(lobbyStatusTitle)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.cream)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Spacer(minLength: 2)
                            if lobbyBusy {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(Theme.gold)
                            }
                        }
                        Text(guest.linkMessage)
                            .font(.system(size: 9.5))
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        if !guest.pairedDevices.isEmpty {
                            Text("Paired with: \(guest.pairedDevices.joined(separator: ", "))")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Theme.gold)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                HStack(spacing: 6) {
                    Button {
                        guest.retry()
                    } label: {
                        Label("Try Again", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
                    Button {
                        session.leaveNearby()
                    } label: {
                        Label("Cancel", systemImage: "xmark")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
                }
            }
        }
    }

    private func step(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 5) {
            Text(number)
                .font(.system(size: 8, weight: .black))
                .foregroundStyle(Theme.ink)
                .frame(width: 13, height: 13)
                .background(Circle().fill(Theme.gold))
            Text(text)
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.cream.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var lobbyStatusTitle: String {
        switch guest.linkState {
        case .idle:
            return "Not started"
        case .starting:
            return "Starting the direct link…"
        case .ready:
            return guest.pairedDevices.isEmpty ? "Pair the host iPhone first" : "Searching for the host…"
        case .waiting:
            return "Looking for the host iPhone"
        case .connecting:
            return "Connecting to the host iPhone…"
        case .connected:
            return "Connected · loading the board…"
        case .failed:
            return "Direct link stopped"
        }
    }

    private var lobbyBusy: Bool {
        switch guest.linkState {
        case .starting, .ready, .connecting, .waiting, .connected:
            return true
        case .idle, .failed:
            return false
        }
    }

    private var lobbyStatusColor: Color {
        switch guest.linkState {
        case .failed:
            return Theme.danger
        case .idle:
            return Theme.muted
        default:
            return Theme.gold
        }
    }
}

// MARK: - Board screen (snapshot driven)

private struct NearbyGuestBoardScreen: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    @ObservedObject var guest: NearbyGuestController
    let snapshot: MatchSnapshot
    @State private var showResignConfirm = false
    @State private var showLeaveConfirm = false

    private var isPower: Bool { snapshot.mode == .power }

    var body: some View {
        ZStack {
            WalnutBackground()
            GeometryReader { geometry in
                let metrics = GameLayoutMetrics(width: min(geometry.size.width, 460), height: geometry.size.height,
                                                isPower: isPower, pendingCard: snapshot.pending != nil)
                VStack(spacing: 2) {
                    topBar
                        .frame(height: metrics.topBarHeight)
                    Spacer(minLength: 0)
                    ScaledFit(width: metrics.boardSide,
                              maxHeight: max(120, geometry.size.height - metrics.topBarHeight - 10)) {
                        VStack(spacing: GameLayoutMetrics.gap) {
                            NearbyPlayerStrip(snapshot: snapshot, color: guest.game.orientation.opposite, compact: metrics.compact)
                                .frame(height: metrics.stripHeight)
                            NearbyBoardView(guest: guest, snapshot: snapshot)
                                .frame(width: metrics.boardSide, height: metrics.boardSide)
                            NearbyPlayerStrip(snapshot: snapshot, color: guest.game.orientation, compact: metrics.compact)
                                .frame(height: metrics.stripHeight)
                            infoArea
                                .frame(height: metrics.infoHeight)
                            GameToolbar(items: controlItems, height: metrics.toolbarHeight,
                                        availableWidth: metrics.boardSide)
                            if isPower {
                                NearbyPowerHandView(guest: guest, snapshot: snapshot, compact: metrics.compact,
                                                    totalHeight: metrics.handHeight)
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
                .overlay(alignment: .top) {
                    reconnectBanner
                        .padding(.top, metrics.topBarHeight + 4)
                }
            }

            if guest.game.showPromotion {
                promotionOverlay
            }
            if snapshot.status.isOver {
                NearbyGameOverOverlay(status: snapshot.status, connected: guest.isConnected,
                                      confettiEnabled: settings.confettiEnabled,
                                      motionEnabled: settings.motionEnabled) {
                    session.leaveNearby()
                }
            }
        }
        .confirmationDialog("Resign this game?", isPresented: $showResignConfirm, titleVisibility: .visible) {
            Button("Resign", role: .destructive) { guest.resign() }
            Button("Keep Playing", role: .cancel) { }
        }
        .confirmationDialog("Leave this direct match?", isPresented: $showLeaveConfirm, titleVisibility: .visible) {
            Button("Leave Match", role: .destructive) { session.leaveNearby() }
            Button("Stay", role: .cancel) { }
        }
    }

    private var topBar: some View {
        HStack(spacing: 5) {
            PillButton(title: "Menu", icon: "chevron.left", height: 26) {
                showLeaveConfirm = true
            }
            .accessibilityLabel("Leave match")
            Spacer(minLength: 2)
            VStack(spacing: 0) {
                Text(isPower ? "Power Chess · Direct" : "Direct Match")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Text("Guest · Black · \(formatClock(snapshot.clock.blackMs))")
                    .font(.system(size: 8.5))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .layoutPriority(1)
            Spacer(minLength: 2)
            HStack(spacing: 4) {
                Circle()
                    .fill(guest.isConnected ? Theme.success : Theme.gold)
                    .frame(width: 6, height: 6)
                Text(guest.isConnected ? "LIVE" : "WAIT")
                    .font(.caption2.weight(.bold).monospaced())
                    .foregroundStyle(Theme.gold)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(Capsule().fill(Theme.panel.opacity(0.94)))
            .overlay(Capsule().stroke(Theme.gold.opacity(0.32), lineWidth: 1))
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

    private var infoArea: some View {
        HStack(spacing: 4) {
            Image(systemName: infoIcon)
                .font(.system(size: 8))
                .foregroundStyle(infoTint)
            Text(infoText)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(Theme.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }

    private var infoIcon: String {
        if snapshot.status.isOver { return "flag.checkered" }
        if snapshot.pending != nil { return "sparkles" }
        if !guest.isConnected { return "wifi.slash" }
        if snapshot.sideToMove == .black { return "hand.tap.fill" }
        return "list.number"
    }

    private var infoTint: Color {
        if snapshot.pending != nil { return Theme.target }
        if !guest.isConnected && !snapshot.status.isOver { return Theme.danger }
        return snapshot.sideToMove == .black && !snapshot.status.isOver ? Theme.gold : Theme.muted
    }

    private var infoText: String {
        if snapshot.status.isOver { return snapshot.status.title }
        if let pending = snapshot.pending {
            if pending.actor == .black {
                return pending.prompt.isEmpty ? "Choose a target on the board." : pending.prompt
            }
            return "White is using a Power Card…"
        }
        if snapshot.drawOfferBy == .white { return "White offers a draw. Accept or decline below." }
        if snapshot.drawOfferBy == .black { return "Draw offer sent. Waiting for White." }
        if !guest.isConnected { return "Connection lost — trying to reconnect…" }
        if snapshot.sideToMove == .black { return "Your move · tap a piece, then a highlighted square." }
        if snapshot.events.isEmpty { return "White is moving…" }
        return snapshot.events.suffix(4).map { event in
            "\(event.moveNumber)\(event.color == .white ? "." : "…") \(event.notation)"
        }.joined(separator: "  ")
    }

    private var controlItems: [GameControlItem] {
        var items: [GameControlItem] = []
        items.append(GameControlItem(id: "flip", title: "Flip", icon: "arrow.up.arrow.down") {
            guest.toggleFlip()
        })
        if !snapshot.status.isOver {
            if snapshot.drawOfferBy == .white {
                items.append(GameControlItem(id: "accept", title: "Accept", icon: "hand.thumbsup.fill", tint: Theme.success) {
                    guest.acceptDraw()
                })
                items.append(GameControlItem(id: "decline", title: "Decline", icon: "hand.thumbsdown.fill") {
                    guest.declineDraw()
                })
            } else {
                let sent = snapshot.drawOfferBy == .black
                items.append(GameControlItem(id: "draw", title: sent ? "Draw sent" : "Draw", icon: "hand.raised.fill",
                                             enabled: !sent && guest.isConnected) {
                    guest.offerDraw()
                })
            }
            items.append(GameControlItem(id: "resign", title: "Resign", icon: "flag.fill", tint: Theme.danger,
                                         enabled: guest.isConnected) {
                showResignConfirm = true
            })
        }
        return items
    }

    private func statusToast(metrics: GameLayoutMetrics) -> some View {
        Group {
            if let message = guest.statusMessage {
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
        .animation(.easeInOut(duration: 0.2), value: guest.statusMessage)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var reconnectBanner: some View {
        if !guest.isConnected && !snapshot.status.isOver {
            HStack(spacing: 5) {
                ProgressView()
                    .controlSize(.small)
                    .tint(Theme.gold)
                Text(guest.linkMessage)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.panel.opacity(0.96)))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.gold.opacity(0.4), lineWidth: 1))
            .padding(.horizontal, 16)
            .allowsHitTesting(false)
        }
    }

    private var promotionOverlay: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture { guest.cancelPromotion() }
            VStack(spacing: 7) {
                Text("Promote your pawn to")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.cream)
                HStack(spacing: 5) {
                    ForEach([PieceKind.queen, .rook, .bishop, .knight], id: \.self) { kind in
                        Button {
                            guest.choosePromotion(kind)
                        } label: {
                            VStack(spacing: 2) {
                                PieceImageView(code: promotionCode(kind))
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
                    guest.cancelPromotion()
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

    private func promotionCode(_ kind: PieceKind) -> String {
        switch kind {
        case .king: return "bK"
        case .queen: return "bQ"
        case .rook: return "bR"
        case .bishop: return "bB"
        case .knight: return "bN"
        case .pawn: return "bP"
        }
    }

    private func formatClock(_ ms: Int) -> String {
        let seconds = max(0, ms) / 1000
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

// MARK: - Snapshot board

private struct NearbyBoardView: View {
    @ObservedObject var guest: NearbyGuestController
    let snapshot: MatchSnapshot
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        GeometryReader { geometry in
            let size = max(0, min(geometry.size.width, geometry.size.height))
            let cell = size / 8
            ZStack {
                Image(settings.boardTheme.assetName)
                    .resizable()
                    .interpolation(settings.graphicsQuality.imageInterpolation)
                    .frame(width: size, height: size)
                VStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(0..<8, id: \.self) { column in
                                NearbySquareCell(guest: guest, snapshot: snapshot,
                                                 square: squareAt(row: row, column: column), size: cell)
                            }
                        }
                    }
                }
                .frame(width: size, height: size)
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.gold.opacity(0.55), lineWidth: 1.3))
            .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 12, coordinateSpace: .local)
                    .onEnded { value in
                        let from = square(at: value.startLocation, cell: cell, size: size)
                        let to = square(at: value.location, cell: cell, size: size)
                        guard from >= 0, to >= 0, from != to else { return }
                        if guest.game.selectedSquare != from {
                            guest.tap(from)
                        }
                        if guest.game.legalTargets.contains(where: { $0.from == from && $0.to == to }) {
                            guest.tap(to)
                        }
                    }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func squareAt(row: Int, column: Int) -> Square {
        if guest.game.orientation == .white {
            return sq(column, 7 - row)
        }
        return sq(7 - column, row)
    }

    private func square(at point: CGPoint, cell: CGFloat, size: CGFloat) -> Square {
        guard cell > 0, point.x >= 0, point.y >= 0, point.x < size, point.y < size else { return -1 }
        let column = max(0, min(7, Int(point.x / cell)))
        let row = max(0, min(7, Int(point.y / cell)))
        return squareAt(row: row, column: column)
    }
}

private struct NearbySquareCell: View {
    @ObservedObject var guest: NearbyGuestController
    let snapshot: MatchSnapshot
    let square: Square
    let size: CGFloat
    @EnvironmentObject var settings: AppSettings

    private static let files = ["a", "b", "c", "d", "e", "f", "g", "h"]

    var body: some View {
        ZStack {
            if isLastMove {
                Rectangle().fill(Theme.lastMove.opacity(0.30))
            }
            if isSelected {
                Rectangle().fill(Theme.select.opacity(0.50))
                RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
                    .stroke(Theme.select, lineWidth: max(2, size * 0.06))
                    .padding(size * 0.04)
            }
            if isChecked {
                Circle()
                    .fill(RadialGradient(colors: [Color.red.opacity(0.95), Color.red.opacity(0.0)],
                                         center: .center, startRadius: 1, endRadius: size * 0.66))
                    .padding(size * 0.02)
                    .allowsHitTesting(false)
            }
            if isPendingChosen {
                Rectangle().fill(Theme.gold.opacity(0.22))
            }
            if let legal = legalMove, settings.showLegalMoves {
                if isCaptureTarget {
                    Circle()
                        .stroke(Theme.gold.opacity(0.95), lineWidth: max(2.5, size * 0.08))
                        .padding(size * 0.07)
                } else {
                    Circle()
                        .fill(Color.black.opacity(0.30))
                        .frame(width: size * 0.28, height: size * 0.28)
                }
                if legal.isCastle {
                    Image(systemName: "crown.fill")
                        .font(.system(size: size * 0.2, weight: .bold))
                        .foregroundStyle(Theme.gold)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(size * 0.06)
                }
            }
            if isPendingTarget {
                RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
                    .fill(Theme.target.opacity(0.20))
                    .padding(size * 0.05)
                RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
                    .stroke(Theme.target, lineWidth: max(2, size * 0.065))
                    .padding(size * 0.06)
            }
            if let code = pieceCode {
                Image(settings.pieceTheme.assetPrefix + code)
                    .resizable()
                    .interpolation(settings.graphicsQuality.imageInterpolation)
                    .scaledToFit()
                    .frame(width: size * 0.88, height: size * 0.88)
                    .shadow(color: .black.opacity(0.40), radius: size * 0.035, y: size * 0.025)
                    .allowsHitTesting(false)
                    .animation(settings.pieceAnimationEnabled ? .easeInOut(duration: 0.16) : nil, value: code)
            }
            if isWall {
                Image("wall_block")
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 0.94, height: size * 0.94)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.12, style: .continuous))
                    .shadow(color: Theme.gold.opacity(0.75), radius: 5)
                    .allowsHitTesting(false)
            }
            if isProtected && !isWall {
                Circle()
                    .stroke(Theme.protect, lineWidth: max(2, size * 0.055))
                    .frame(width: size * 0.86, height: size * 0.86)
                    .allowsHitTesting(false)
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: size * 0.19, weight: .bold))
                    .foregroundStyle(Theme.protect)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(size * 0.05)
                    .allowsHitTesting(false)
            }
            if settings.showCoordinates {
                coordinates
            }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .onTapGesture {
            guest.tap(square)
        }
    }

    private var displayRow: Int {
        guest.game.orientation == .white ? 7 - square.rank : square.rank
    }

    private var displayColumn: Int {
        guest.game.orientation == .white ? square.file : 7 - square.file
    }

    @ViewBuilder
    private var coordinates: some View {
        ZStack {
            if displayRow == 7 {
                Text(Self.files[square.file])
                    .font(.system(size: max(8, size * 0.17), weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.82))
                    .shadow(color: .black.opacity(0.8), radius: 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(size * 0.05)
            }
            if displayColumn == 0 {
                Text("\(square.rank + 1)")
                    .font(.system(size: max(8, size * 0.17), weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.82))
                    .shadow(color: .black.opacity(0.8), radius: 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(size * 0.05)
            }
        }
        .allowsHitTesting(false)
    }

    private var pieceCode: String? {
        guard square >= 0, square < snapshot.board.count else { return nil }
        return snapshot.board[square]
    }

    private var isSelected: Bool {
        guest.game.selectedSquare == square
    }

    private var legalMove: Move? {
        guard guest.game.selectedSquare != nil else { return nil }
        return guest.game.legalTargets.first(where: { $0.to == square })
    }

    private var isCaptureTarget: Bool {
        if pieceCode != nil { return true }
        return legalMove?.isEnPassant ?? false
    }

    private var isLastMove: Bool {
        guard let last = snapshot.lastMove else { return false }
        return last.from == square || last.to == square
    }

    private var isChecked: Bool {
        snapshot.checkedKingSquare == square
    }

    private var isWall: Bool {
        snapshot.effects?.walls.contains(square) ?? false
    }

    private var pendingPower: SnapshotPending? {
        guard let pending = snapshot.pending, pending.actor == .black else { return nil }
        return pending
    }

    private var isPendingTarget: Bool {
        guard let pending = pendingPower else { return false }
        return pending.validSquares.contains(square) && !isWall
    }

    private var isPendingChosen: Bool {
        guard let pending = pendingPower else { return false }
        return pending.firstTarget == square
    }

    private var isProtected: Bool {
        guard let code = pieceCode, let effects = snapshot.effects else { return false }
        if code.hasPrefix("w") { return effects.protectedWhite.contains(square) }
        if code.hasPrefix("b") { return effects.protectedBlack.contains(square) }
        return false
    }
}

// MARK: - Snapshot player strip

private struct NearbyPlayerStrip: View {
    let snapshot: MatchSnapshot
    let color: ChessColor
    var compact = false
    @EnvironmentObject var settings: AppSettings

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
            if materialLead > 0 {
                Text("+\(materialLead)")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.gold)
                    .padding(.horizontal, 4)
                    .frame(minHeight: 18)
                    .background(Capsule().fill(Theme.gold.opacity(0.16)))
            }
            clockView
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

    private var isOver: Bool { snapshot.status.isOver }

    private var isActive: Bool {
        if let pending = snapshot.pending { return pending.actor == color }
        return snapshot.sideToMove == color
    }

    private var name: String {
        color == .white ? "White · Host" : "Black · You"
    }

    private var hasShield: Bool {
        guard let effects = snapshot.effects else { return false }
        return color == .white ? effects.shieldWhite : effects.shieldBlack
    }

    private var capturedCodes: [String] {
        color == .white ? snapshot.captured.white : snapshot.captured.black
    }

    private var materialLead: Int {
        let theirs = color == .white ? snapshot.captured.black : snapshot.captured.white
        return capturedCodes.reduce(0) { $0 + Self.pieceValue($1) } - theirs.reduce(0) { $0 + Self.pieceValue($1) }
    }

    private static func pieceValue(_ code: String) -> Int {
        guard let last = code.last else { return 0 }
        switch last {
        case "P": return 1
        case "N", "B": return 3
        case "R": return 5
        case "Q": return 9
        default: return 0
        }
    }

    private var capturedRow: some View {
        Group {
            if capturedCodes.isEmpty {
                Text("No captures yet")
                    .font(.system(size: compact ? 7 : 8))
                    .foregroundStyle(Theme.muted.opacity(0.85))
            } else {
                HStack(spacing: -3) {
                    ForEach(Array(capturedCodes.prefix(12).enumerated()), id: \.offset) { _, code in
                        Image(settings.pieceTheme.assetPrefix + code)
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
        let ms = color == .white ? snapshot.clock.whiteMs : snapshot.clock.blackMs
        let seconds = max(0, ms) / 1000
        let text = String(format: "%d:%02d", seconds / 60, seconds % 60)
        let running = snapshot.clock.running == color && !isOver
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

// MARK: - Snapshot Power hand (guest)

private struct NearbyPowerHandView: View {
    @ObservedObject var guest: NearbyGuestController
    let snapshot: MatchSnapshot
    var compact = false
    var totalHeight: CGFloat = 0
    @EnvironmentObject var settings: AppSettings
    @State private var inspectedCard: PowerCard?

    private var pending: SnapshotPending? { snapshot.pending }
    private var myHand: [PowerCardState] { snapshot.hands?.black ?? [] }
    private var myTurn: Bool {
        guest.isConnected && snapshot.sideToMove == .black && snapshot.pending == nil && !snapshot.status.isOver
    }
    private var handCardHeight: CGFloat { compact ? 42 : 50 }

    var body: some View {
        VStack(spacing: 2) {
            if let pending {
                promptBar(pending)
            } else {
                HStack(spacing: 4) {
                    Text(myTurn ? "Your Power Cards" : "Your Power Cards · wait for White")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(myTurn ? Theme.gold : Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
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
                ForEach(myHand) { state in
                    if let card = PowerCardCatalog.card(state.cardID) {
                        cardSlot(card: card, used: state.used,
                                 isPendingCard: pending?.cardID == card.id && pending?.actor == .black,
                                 enabled: myTurn && !state.used)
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

    @ViewBuilder
    private func promptBar(_ pending: SnapshotPending) -> some View {
        let mine = pending.actor == .black
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 8))
                    .foregroundStyle(Theme.target)
                Text(mine ? "Power Card" : "White's Power Card")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Theme.gold)
                    .lineLimit(1)
                Text(pending.prompt.isEmpty
                     ? (mine ? "Choose a target on the board." : "White is choosing a target…")
                     : pending.prompt)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            if mine {
                HStack(spacing: 4) {
                    if !pending.options.isEmpty {
                        ForEach(Array(pending.options.enumerated()), id: \.offset) { index, option in
                            let label = index < pending.optionLabels.count ? pending.optionLabels[index] : option
                            Button {
                                guest.inputChoice(option)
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
                            guest.finishCard()
                        } label: {
                            Label("Finish", systemImage: "checkmark")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .frame(minHeight: 24)
                                .background(Capsule().fill(LinearGradient(colors: [Theme.success, Theme.goldDeep],
                                                                          startPoint: .top, endPoint: .bottom)))
                        }
                        .buttonStyle(PressScaleButtonStyle(scale: 0.93))
                    }
                    Button {
                        guest.cancelCard()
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
    }

    private func cardSlot(card: PowerCard, used: Bool, isPendingCard: Bool, enabled: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            Button {
                guest.beginCard(card.id)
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

// MARK: - Snapshot game over overlay (guest view)

private struct NearbyGameOverOverlay: View {
    let status: SnapshotStatus
    let connected: Bool
    let confettiEnabled: Bool
    let motionEnabled: Bool
    let onLeave: () -> Void
    @State private var celebrate = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
            if confettiEnabled, status.winner != nil {
                GameOverConfetti(active: true)
            }
            GeometryReader { geometry in
                let width = min(320, max(220, geometry.size.width - 32))
                ScaledFit(width: width, maxHeight: max(160, geometry.size.height - 32)) {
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
                        Text(status.headline)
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
                        Text(connected
                             ? "The host iPhone can start a rematch. The new board opens here by itself."
                             : "Waiting for the host iPhone to connect again…")
                            .font(.system(size: 8.5))
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Button {
                            onLeave()
                        } label: {
                            Label("Leave Match", systemImage: "house.fill")
                        }
                        .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
                        .padding(.top, 1)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(LinearGradient(colors: [Theme.panelLight.opacity(0.96), Theme.panel], startPoint: .top, endPoint: .bottom))
                    )
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.gold.opacity(0.55), lineWidth: 1.2))
                    .shadow(color: .black.opacity(0.5), radius: 12, y: 5)
                }
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .center)
            }
        }
        .onAppear {
            withAnimation(motionEnabled ? .spring(response: 0.5, dampingFraction: 0.58) : nil) {
                celebrate = true
            }
        }
    }

    private var iconName: String {
        if status.winner == nil { return "equal.circle.fill" }
        if status.winner == "black" { return "trophy.fill" }
        return "flag.fill"
    }
}
