import CoreGraphics

/// Pure layout math for the game screen. It sizes the board so the top bar,
/// both player strips, the info line, the action toolbar and the Power hand
/// always fit inside the screen, from iPhone SE to iPhone Pro Max.
struct GameLayoutMetrics: Equatable {
    /// True on short or narrow screens: smaller strips, toolbar and cards.
    let compact: Bool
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

    static let topBarHeight: CGFloat = 36
    static let regularTopBarHeight: CGFloat = 40
    static let minimumBoard: CGFloat = 140

    init(width: CGFloat, height: CGFloat, isPower: Bool, pendingCard: Bool = false) {
        let w = max(width, 240)
        let h = max(height, 320)
        let isCompact = h < 700 || w < 360
        compact = isCompact

        let topBar: CGFloat = isCompact ? Self.topBarHeight : Self.regularTopBarHeight
        let strip: CGFloat = isCompact ? 36 : 42
        let info: CGFloat = 20
        let toolbar: CGFloat = isCompact ? 42 : 48
        let hand: CGFloat
        if isPower {
            hand = isCompact ? (pendingCard ? 162 : 108) : (pendingCard ? 180 : 128)
        } else {
            hand = 0
        }
        // VStack spacing (4 points between children) plus top and bottom padding.
        let gaps: CGFloat = isPower ? 40 : 36

        stripHeight = strip
        toolbarHeight = toolbar
        infoHeight = info
        handHeight = hand
        sidePadding = 10

        let reserved = topBar + strip * 2 + info + toolbar + hand + gaps
        fixedOverhead = reserved
        let availableHeight = h - reserved
        let availableWidth = w - sidePadding * 2
        boardSide = max(Self.minimumBoard, min(availableWidth, availableHeight))
    }
}
