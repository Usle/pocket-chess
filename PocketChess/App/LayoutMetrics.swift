import CoreGraphics

/// Pure layout math for the game screen. It sizes the board so the top bar,
/// both player strips, the info line, the action toolbar and the Power hand
/// always fit inside the screen and stay centered, from iPhone SE to Pro Max.
struct GameLayoutMetrics: Equatable {
    /// True on short or narrow screens: smaller bars, toolbar and cards.
    let compact: Bool
    /// Height of the top bar.
    let topBarHeight: CGFloat
    /// Side length of the square board in points.
    let boardSide: CGFloat
    /// Height of one player strip.
    let stripHeight: CGFloat
    /// Height of the action toolbar below the board.
    let toolbarHeight: CGFloat
    /// Height of the info line.
    let infoHeight: CGFloat
    /// Height of the Power hand panel, or zero outside Power Chess.
    let handHeight: CGFloat
    /// Outer horizontal padding around the board.
    let sidePadding: CGFloat
    /// Total height taken by every fixed section plus the VStack gaps and paddings.
    let fixedOverhead: CGFloat

    static let minimumBoard: CGFloat = 120
    static let gap: CGFloat = 3

    init(width: CGFloat, height: CGFloat, isPower: Bool, pendingCard: Bool = false) {
        let w = max(width, 240)
        let h = max(height, 320)
        let isCompact = h < 700 || w < 360
        compact = isCompact

        topBarHeight = isCompact ? 28 : 32
        stripHeight = isCompact ? 28 : 32
        infoHeight = isCompact ? 14 : 16
        toolbarHeight = isCompact ? 34 : 38
        if isPower {
            handHeight = isCompact ? (pendingCard ? 116 : 74) : (pendingCard ? 136 : 86)
        } else {
            handHeight = 0
        }
        sidePadding = isCompact ? 6 : 8

        // The centered column holds two strips, the board, the info line, the
        // toolbar and (in Power Chess) the hand.
        let columnChildren = 5 + (isPower ? 1 : 0)
        let columnGaps = CGFloat(columnChildren - 1) * Self.gap
        // Top bar, three VStack gaps (2 points each), and top/bottom padding.
        let outer: CGFloat = 6 + 4
        let reserved = topBarHeight + stripHeight * 2 + infoHeight + toolbarHeight + handHeight + columnGaps + outer
        fixedOverhead = reserved
        let availableHeight = h - reserved
        let availableWidth = w - sidePadding * 2
        boardSide = max(Self.minimumBoard, min(availableWidth, availableHeight))
    }
}
