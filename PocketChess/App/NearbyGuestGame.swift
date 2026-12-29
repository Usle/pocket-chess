import Foundation

/// Client-side game state for the iPhone guest in Direct Match. The host is
/// authoritative; this type only reads the latest snapshot, keeps local
/// selection/promotion state and turns taps into intent messages. It has no
/// UI or network code, so the rules can be unit tested on the simulator.
struct NearbyGuestGame {
    /// The guest always plays Black in Direct Match.
    static let myColor: ChessColor = .black

    private(set) var snapshot: MatchSnapshot?
    private(set) var selectedSquare: Square?
    private(set) var legalTargets: [Move] = []
    private(set) var promotionChoices: [Move] = []
    private(set) var flip = false

    var orientation: ChessColor { flip ? .white : .black }
    var showPromotion: Bool { !promotionChoices.isEmpty }
    var isMyTurn: Bool {
        guard let snapshot else { return false }
        return snapshot.sideToMove == Self.myColor && snapshot.pending == nil && !snapshot.status.isOver
    }
    var myHand: [PowerCardState] { snapshot?.hands?.black ?? [] }
    var snapshotBoard: [String?] { snapshot?.board ?? [] }
    var legalMoveCount: Int { snapshot?.legalMoves.count ?? 0 }

    /// Takes a new snapshot from the host and keeps or drops local selection.
    mutating func apply(_ snapshot: MatchSnapshot) {
        let oldGameNumber = self.snapshot?.gameNumber
        self.snapshot = snapshot
        if let oldGameNumber, oldGameNumber != snapshot.gameNumber {
            selectedSquare = nil
            legalTargets = []
            promotionChoices = []
        }
        if let selected = selectedSquare {
            if snapshot.sideToMove != Self.myColor || snapshot.pending != nil || snapshot.status.isOver {
                selectedSquare = nil
                legalTargets = []
            } else {
                let targets = snapshot.legalMoves.filter { $0.from == selected }
                if targets.isEmpty {
                    selectedSquare = nil
                    legalTargets = []
                } else {
                    legalTargets = targets
                }
            }
        }
        if snapshot.status.isOver || snapshot.sideToMove != Self.myColor || snapshot.pending != nil {
            promotionChoices = []
        }
    }

    mutating func toggleFlip() {
        flip.toggle()
    }

    /// Handles a tap on a board square. Returns a message to send when the tap
    /// completes an action (move, card target square).
    mutating func tap(_ square: Square) -> ClientMessage? {
        guard let snapshot, !snapshot.status.isOver else { return nil }

        if let pending = snapshot.pending, pending.actor == Self.myColor {
            guard pending.validSquares.contains(square) else { return nil }
            return ClientMessage.nearby("inputSquare", square: square)
        }

        guard snapshot.sideToMove == Self.myColor, snapshot.pending == nil else { return nil }
        if showPromotion { return nil }

        if let selected = selectedSquare {
            let candidates = legalTargets.filter { $0.to == square }
            if candidates.count > 1, candidates.contains(where: { $0.promotion != nil }) {
                promotionChoices = candidates
                return nil
            }
            if let move = candidates.first {
                selectedSquare = nil
                legalTargets = []
                promotionChoices = []
                return ClientMessage.nearby("move", from: move.from, to: move.to,
                                            promotion: move.promotion?.rawValue)
            }
            if selected == square {
                selectedSquare = nil
                legalTargets = []
                return nil
            }
            // Tapping another of my pieces switches the selection. Tapping an
            // empty or enemy square that cannot be reached keeps the current
            // selection, so a missed tap does not lose the chosen piece.
            let ownTargets = snapshot.legalMoves.filter { $0.from == square }
            if !ownTargets.isEmpty {
                selectedSquare = square
                legalTargets = ownTargets
                promotionChoices = []
            }
            return nil
        }

        let targets = snapshot.legalMoves.filter { $0.from == square }
        if targets.isEmpty {
            selectedSquare = nil
            legalTargets = []
            return nil
        }
        selectedSquare = square
        legalTargets = targets
        promotionChoices = []
        return nil
    }

    mutating func choosePromotion(_ kind: PieceKind) -> ClientMessage? {
        guard let move = promotionChoices.first(where: { $0.promotion == kind }) else {
            return nil
        }
        selectedSquare = nil
        legalTargets = []
        promotionChoices = []
        return ClientMessage.nearby("move", from: move.from, to: move.to, promotion: kind.rawValue)
    }

    mutating func cancelPromotion() {
        promotionChoices = []
    }

    /// Returns a `beginCard` message for a Power Card in the guest's hand.
    mutating func beginCard(_ cardID: String) -> ClientMessage? {
        guard let snapshot, isMyTurn, let state = snapshot.hands?.black.first(where: { $0.cardID == cardID }),
              !state.used else { return nil }
        selectedSquare = nil
        legalTargets = []
        promotionChoices = []
        return ClientMessage.nearby("beginCard", cardID: cardID)
    }

    mutating func inputChoice(_ choice: String) -> ClientMessage? {
        guard let snapshot, let pending = snapshot.pending, pending.actor == Self.myColor,
              pending.options.contains(choice) else { return nil }
        return ClientMessage.nearby("inputChoice", choice: choice)
    }

    mutating func finishCard() -> ClientMessage? {
        guard let snapshot, let pending = snapshot.pending, pending.actor == Self.myColor,
              pending.allowsFinish else { return nil }
        return ClientMessage.nearby("finishCard")
    }

    mutating func cancelCard() -> ClientMessage? {
        guard let snapshot, let pending = snapshot.pending, pending.actor == Self.myColor else { return nil }
        return ClientMessage.nearby("cancelCard")
    }

    mutating func offerDraw() -> ClientMessage? {
        guard let snapshot, !snapshot.status.isOver, snapshot.drawOfferBy == nil else { return nil }
        return ClientMessage.nearby("offerDraw")
    }

    mutating func acceptDraw() -> ClientMessage? {
        guard let snapshot, !snapshot.status.isOver, snapshot.drawOfferBy == .white else { return nil }
        return ClientMessage.nearby("acceptDraw")
    }

    mutating func declineDraw() -> ClientMessage? {
        guard let snapshot, !snapshot.status.isOver, snapshot.drawOfferBy == .white else { return nil }
        return ClientMessage.nearby("declineDraw")
    }

    mutating func resign() -> ClientMessage? {
        guard let snapshot, !snapshot.status.isOver else { return nil }
        selectedSquare = nil
        legalTargets = []
        promotionChoices = []
        return ClientMessage.nearby("resign")
    }
}
