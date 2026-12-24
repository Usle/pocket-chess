# Pocket Chess 1.0.0

The first release of Pocket Chess for iPhone: a complete offline chess app written in SwiftUI with no third-party dependencies.

## Highlights

- **Standard Chess** with complete rules: castling, en passant, promotion, check, checkmate, stalemate, threefold repetition, the fifty-move rule, insufficient material, draws, resignation, timeout and undo in local play.
- **Five-level built-in AI** from Beginner to Expert. Each level uses its own search depth, time budget and quiescence settings.
- **Offline local multiplayer**: the host iPhone runs an HTTP and WebSocket server on port 8080 (configurable). The opponent joins from Safari by scanning a QR code or typing a link. No app, account or internet connection is needed on the opponent's device. If the guest leaves Safari, the clock pauses and the same link reconnects.
- **Power Chess**: 24 cards in six categories, cropped from the supplied reference sheet. Quick Play deals one balanced random card per category to each player; Custom Deck stores exactly six different cards. Every card is validated by the host, resolves step by step, can be cancelled before it finishes, and has artwork and sound.
- **Original artwork and audio**: two piece themes, four wooden board themes, a walnut and gold interface, 15 synthesized sound effects and an ambient music loop.
- **Settings**: board theme, piece theme, sound, music, volume, haptics, legal-move markers, coordinates, piece animation, display name and host port.

## What is in the release

| Asset | Purpose |
| --- | --- |
| `PocketChess-1.0.0-unsigned.ipa` | Unsigned iPhone app built from the device SDK |
| `IPA-SHA256.txt` | SHA-256 checksum of the unsigned IPA |
| `PocketChess-1.0.0-signed.ipa` | Optional signed app; present only when signing secrets exist |
| `SIGNED-IPA-SHA256.txt` | Optional checksum of the signed IPA |
| `test-summary.txt` | Unit test results from the GitHub Actions run |

## Install

This release contains an **unsigned IPA**. iOS does not install it as downloaded. To run it on a real iPhone:

1. Download `PocketChess-1.0.0-unsigned.ipa` and `IPA-SHA256.txt` from this release and compare the checksum.
2. Sign it with your own Apple ID using a sideloading tool such as AltStore, SideStore or Sideloadly. A free Apple ID gives a 7-day provisioning profile that you refresh.
3. Or clone the repository, open `PocketChess.xcodeproj` in Xcode 16 or newer, choose your Team in *Signing & Capabilities* and run on your device.

If signing secrets are added to the repository later, the workflow builds a signed IPA (`PocketChess-1.0.0-signed.ipa`) as well. It uses the secrets `SIGNING_CERTIFICATE_P12`, `SIGNING_CERTIFICATE_PASSWORD`, `SIGNING_PROVISIONING_PROFILE` and `SIGNING_TEAM_ID`. Without secrets the release holds the unsigned IPA only.

## Verification

The GitHub Actions workflow runs on every push:

- verifies the asset tree (24 cards, 24 piece images, 4 boards, 16 audio files),
- runs the unit tests on an iPhone simulator: chess rules with perft, all five AI levels, all 24 Power Cards, deck rules, WebSocket/HTTP codecs, static file routing, snapshots, and session flows,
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
