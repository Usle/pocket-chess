import SwiftUI

/// The playing board. Shows pieces, selection, legal moves, check, the last
/// move, Power Chess walls and protected pieces, and Power Card targets.
struct BoardView: View {
    @EnvironmentObject var session: GameSession
    @EnvironmentObject var settings: AppSettings
    @State private var shakeProgress: CGFloat = 0
    @State private var shakeAmount: CGFloat = 0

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
                                SquareCell(square: squareAt(row: row, column: column), size: cell)
                            }
                        }
                    }
                }
                .frame(width: size, height: size)
                if settings.effectsEnabled, let effect = session.effect {
                    BoardEffectOverlay(effect: effect, size: size, orientation: session.boardOrientation,
                                       updatesPerSecond: settings.graphicsQuality.effectUpdatesPerSecond)
                        .id(effect.id)
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Theme.gold.opacity(0.55), lineWidth: 1.3)
            )
            .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
            .modifier(ShakeEffect(amount: shakeAmount, animatableData: shakeProgress))
            .onChange(of: session.effect?.id) { _, _ in
                guard let effect = session.effect, settings.effectsEnabled, effect.kind.shake > 0 else { return }
                shakeAmount = effect.kind.shake
                shakeProgress = 0
                withAnimation(.linear(duration: 0.38)) { shakeProgress = 1 }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 12, coordinateSpace: .local)
                    .onEnded { value in
                        let from = square(at: value.startLocation, cell: cell, size: size)
                        let to = square(at: value.location, cell: cell, size: size)
                        session.handleDrag(from: from, to: to)
                    }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func squareAt(row: Int, column: Int) -> Square {
        if session.boardOrientation == .white {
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

private struct SquareCell: View {
    let square: Square
    let size: CGFloat

    @EnvironmentObject var session: GameSession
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
                CheckGlow(size: size, animated: settings.motionEnabled)
            }
            if isPendingChosen {
                Rectangle().fill(Theme.gold.opacity(0.22))
            }
            if isHintSquare {
                RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
                    .stroke(Theme.hint, style: StrokeStyle(lineWidth: max(2.5, size * 0.07), dash: [size * 0.16, size * 0.10]))
                    .padding(size * 0.06)
                    .allowsHitTesting(false)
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
            if let piece = pieceAt {
                PieceImageView(code: piece.code)
                    .frame(width: size * 0.88, height: size * 0.88)
                    .shadow(color: .black.opacity(0.40), radius: size * 0.035, y: size * 0.025)
                    .allowsHitTesting(false)
                    .animation(settings.pieceAnimationEnabled ? .easeInOut(duration: 0.16) : nil, value: piece)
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
            session.tapSquare(square)
        }
    }

    // MARK: - Coordinates

    private var displayRow: Int {
        session.boardOrientation == .white ? 7 - square.rank : square.rank
    }

    private var displayColumn: Int {
        session.boardOrientation == .white ? square.file : 7 - square.file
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

    // MARK: - State lookups

    private var pieceAt: Piece? {
        if let game = session.standardGame {
            return game.board[square]
        }
        if let game = session.powerGame {
            return game.board[square]
        }
        return nil
    }

    private var isSelected: Bool {
        session.selectedSquare == square
    }

    private var isHintSquare: Bool {
        guard let hint = session.hintMove else { return false }
        return hint.from == square || hint.to == square
    }

    private var legalMove: Move? {
        guard session.selectedSquare != nil else { return nil }
        return session.legalTargets.first(where: { $0.to == square })
    }

    private var isCaptureTarget: Bool {
        if pieceAt != nil { return true }
        return legalMove?.isEnPassant ?? false
    }

    private var isLastMove: Bool {
        session.lastMoveSquares.contains(square)
    }

    private var isChecked: Bool {
        if let game = session.standardGame {
            return game.checkedKingSquare == square
        }
        if let game = session.powerGame {
            return game.checkedKingSquare == square
        }
        return false
    }

    private var pendingPower: PendingPowerAction? {
        session.powerGame?.pending
    }

    private var isPendingTarget: Bool {
        guard let pending = pendingPower else { return false }
        return pending.validSquares.contains(square) && !isWall
    }

    private var isPendingChosen: Bool {
        guard let pending = pendingPower else { return false }
        return pending.chosenSquares.contains(square) || pending.firstTarget == square
    }

    private var isWall: Bool {
        session.powerGame?.walls.contains(square) ?? false
    }

    private var isProtected: Bool {
        guard let piece = pieceAt, let game = session.powerGame else { return false }
        return game.effectiveProtectedPieceIDs(for: piece.color).contains(piece.id)
    }
}

/// Red glow behind a king that is in check. It pulses only when motion is on,
/// so the lowest graphics level does not run a repeated animation.
private struct CheckGlow: View {
    let size: CGFloat
    var animated = true
    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [Color.red.opacity(0.95), Color.red.opacity(0.0)], center: .center, startRadius: 1, endRadius: size * 0.66))
            .scaleEffect(animated ? (pulse ? 1.10 : 0.92) : 1.0)
            .opacity(animated ? (pulse ? 1.0 : 0.72) : 0.9)
            .onAppear {
                guard animated else { return }
                withAnimation(.easeInOut(duration: 0.65).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
            .allowsHitTesting(false)
    }
}
