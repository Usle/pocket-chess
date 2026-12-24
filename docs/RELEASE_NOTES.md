# Pocket Chess 1.0.0

The first release of Pocket Chess for iPhone.

## Highlights

- **Standard Chess** with complete FIDE rules: castling, en passant, promotion, check, checkmate, stalemate, threefold repetition, the fifty-move rule, insufficient material, draws, resignation, undo in local play, and clocks.
- **Five-level built-in AI** from Beginner to Expert. Each level uses a different search depth and time budget.
- **Offline local multiplayer**: the host iPhone runs an HTTP and WebSocket server. The opponent joins from Safari by scanning a QR code. No app, account, or internet connection is needed on the opponent's device.
- **Power Chess**: 24 hand-drawn ability cards, extracted as individual assets from the supplied reference sheet. Every card has working rules, targeting, a visual effect, and a sound effect.
- **Custom artwork and audio**: original vector-rendered pieces in two themes, four wooden board themes, a walnut interface, synthesized original sound effects, and an original ambient music loop.

## Install

This release contains an **unsigned IPA** built from the iOS device SDK. An unsigned IPA is not ready to install as-is. Sign it with your own Apple ID using AltStore, SideStore, Sideloadly, or another sideloading tool, or rebuild the Xcode project with your development team.

The workflow also builds a signed IPA when Apple signing secrets are configured.

## Known limitations

- Apple does not let an app enable Personal Hotspot or read its password. Pocket Chess shows instructions and can make a Wi-Fi QR code from credentials you enter.
- iOS may suspend the host app in the background. Keep Pocket Chess in the foreground while hosting. The host screen stays awake during a match.
- iOS 18 and later Personal Hotspots may not route IPv4 between connected clients. Pocket Chess detects IPv4 and IPv6 addresses and shows every reachable join URL; use an IPv6 URL if the IPv4 URL does not open.
