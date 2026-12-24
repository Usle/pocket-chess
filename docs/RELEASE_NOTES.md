# Pocket Chess 1.2.0

Pocket Chess 1.2.0 is a full interface upgrade. Every button was redesigned, every screen was polished, and the game screen now measures the screen and sizes the board, toolbars and cards to fit any iPhone. It is still a complete offline iPhone chess app written in SwiftUI with no third-party dependencies.

## What is new in 1.2.0

- **New button system**: all buttons share the same design language. Primary buttons have a bright gold gradient, a light edge and a press shadow. Secondary buttons use a raised walnut surface. Every button, menu row, tile and card scales gently on press, and menu rows, headers and quick picks give a small haptic tap.
- **Action toolbar**: Undo, Hint, Flip, Draw and Resign are now equal-width icon buttons in one row under the board. No button is hidden off-screen and the row never scrolls. The row compacts when two draw options are shown.
- **Game screen fits every iPhone**: a new `GameLayoutMetrics` helper measures the free space (from iPhone SE to Pro Max) and sets the board size, player strip height, toolbar height and Power hand height. Short screens get a compact mode with slimmer strips, a smaller toolbar and smaller Power cards. Tall screens use the full width for the board.
- **Status and hints**: the offline notice moved into the info line, the hint line has its own bulb icon, and error toasts slide up above the toolbar or Power hand instead of covering it.
- **Top bar**: the Menu button is a capsule with a chevron, the game title scales down instead of clipping, and the turn or room code sits in a bordered capsule.
- **Player strips**: compact sizing on small screens, cleaner name row and clock capsules that stay readable.
- **Power hand**: card names and art scale with the screen; prompt buttons share the new press style.
- **Menu**: the hero fits the screen height and text no longer clips; menu rows have gold icon badges, two-line subtitles and a pressed state.
- **Setup, Cards and Deck screens**: wider centered content, tighter card tiles with a soft panel behind each card, a checkmark on the selected side, and card images that use your piece theme. The deck builder and card grid add columns on wider phones.
- **Settings**: theme tiles adapt to the screen width with larger touch areas, labeled toggles keep their rows, the display name field has a proper text box, port quick picks are capsule chips, and the About rows wrap cleanly.
- **Host lobby**: the QR code scales to fit small screens, the join link has a copy button, each extra IPv4/IPv6 address is its own copyable row, and long titles and URLs shrink instead of overflowing.
- **Game over**: the result card scrolls when text is large or the screen is short, so Play Again and Main Menu are always reachable.
- **Safari guest page**: larger touch targets, safe-area padding, a new button style with hover and focus rings, footer buttons that fill the width, modals that scroll on short screens, a compact header for narrow phones, and a short-height layout that hides the move log.
- **Same great content**: six board themes, two piece themes, board effects (VFX), Hint, Flip, 24 Power Cards, five AI levels and offline Safari multiplayer.

## What is in the release

| Asset | Purpose |
| --- | --- |
| `PocketChess-1.2.0-unsigned.ipa` | Unsigned iPhone app built from the device SDK |
| `IPA-SHA256.txt` | SHA-256 checksum of the unsigned IPA |
| `PocketChess-1.2.0-signed.ipa` | Optional signed app; present only when signing secrets exist |
| `SIGNED-IPA-SHA256.txt` | Optional checksum of the signed IPA |
| `test-summary.txt` | Unit test results from the GitHub Actions run |

## Install

This release contains an **unsigned IPA**. iOS does not install it as downloaded. To run it on a real iPhone:

1. Download `PocketChess-1.2.0-unsigned.ipa` and `IPA-SHA256.txt` from this release and compare the checksum.
2. Sign it with your own Apple ID using a sideloading tool such as AltStore, SideStore or Sideloadly. A free Apple ID gives a 7-day provisioning profile that you refresh.
3. Or clone the repository, open `PocketChess.xcodeproj` in Xcode 16 or newer, choose your Team in *Signing & Capabilities* and run on your device.

If signing secrets are added to the repository later, the workflow builds a signed IPA (`PocketChess-1.2.0-signed.ipa`) as well. It uses the secrets `SIGNING_CERTIFICATE_P12`, `SIGNING_CERTIFICATE_PASSWORD`, `SIGNING_PROVISIONING_PROFILE` and `SIGNING_TEAM_ID`. Without secrets the release holds the unsigned IPA only.

## Verification

The GitHub Actions workflow runs on every push:

- verifies the asset tree (24 cards, 24 piece images, 6 boards, 16 audio files),
- runs the unit tests on an iPhone simulator: chess rules with perft, all five AI levels, all 24 Power Cards, deck rules, WebSocket/HTTP codecs, static file routing, snapshots, effects, session flows and layout math for six phone sizes,
- runs static analysis,
- builds the device app and packages the unsigned IPA,
- uploads the IPA and test summary as artifacts and publishes this release.

## Known limitations

- The release IPA is unsigned and needs sideloading or a rebuild with your own Apple team.
- Apple does not let apps enable Personal Hotspot or read its password. Pocket Chess shows instructions and can make a Wi-Fi QR code from credentials you enter.
- iOS may suspend the host app in the background. Keep Pocket Chess in the foreground while hosting. The host screen stays awake during a match.
- iOS 18 and later Personal Hotspots may not route IPv4 between connected clients. The lobby lists every IPv4 and IPv6 join link; use the IPv6 link if the IPv4 link does not open.
- Online games use 10 minutes per side with no increment, the host plays White and the Safari guest plays Black. There is no internet play, account system or matchmaking by design.
- The interface is designed for iPhone in portrait.

## Documentation

- `README.md`: overview, build steps, install steps
- `docs/POWER_CARDS.md`: all 24 cards with original text and implemented rules
- `docs/NETWORKING.md`: offline server routes and WebSocket protocol
- `docs/ARCHITECTURE.md`: code layout and how the parts fit together
