# Pocket Chess

A complete, offline-first chess app for iPhone, written in SwiftUI with no third-party dependencies. It includes standard chess, a five-level built-in AI, pass-and-play, **Power Chess** with 24 original ability cards, **Direct Match** for two iPhones with no network at all (Wi-Fi Aware), and offline local-network multiplayer where a friend joins from Safari by scanning a QR code.

- Standard chess with full rules: castling, en passant, promotion, check, checkmate, stalemate, threefold repetition, fifty-move rule, insufficient material, resign, draw, timeout, undo in local play and against the AI, plus a Hint button that draws the engine's suggestion for the side to play.
- Five genuinely different AI levels: Beginner, Casual, Intermediate, Advanced and Expert (iterative deepening negamax with alpha-beta pruning, quiescence search and MVV-LVA ordering at the higher levels).
- **Power Chess**: 24 cards in six categories (King, Rook, Queen, Bishop, Knight, Pawn). Quick Play deals one random card per category; Custom Deck lets you save six unique cards. Every card is validated by the host, resolves step by step, can be cancelled before it finishes, and has artwork and sound.
- **Direct Match (Wi-Fi Aware, no network)**: two iPhones that both have the app play each other directly with no Wi-Fi router and no cellular signal. The host publishes a private Wi-Fi Aware service, the guest iPhone joins it after a one-time system pairing, and both phones show the same board. Works for standard chess and Power Chess; the guest plays Black. Needs iOS 26 and iPhone 12 or newer on both phones. The Safari guest page stays available for shared Wi-Fi or Personal Hotspot.
- **Offline local multiplayer**: the host iPhone runs an HTTP + WebSocket server on your Wi-Fi or Personal Hotspot. The opponent opens a QR link in Safari; nothing is installed on their device, and no internet connection is used. The lobby asks iOS for Local Network access, shows a clear warning with an Open Settings button if it is off, and lets you pick which network link (Wi-Fi, Hotspot or IPv6) the QR code uses.
- **Board effects**: layered SwiftUI effects for every move, capture, castle, promotion, check and Power Card — expanding rings, sparks, light streaks, shield hexagons, hit flashes, a pulsing check glow, confetti for wins and a damped screen shake. A floating label shows the notation or card name. The Safari guest page plays matching shake, flash and banner effects.
- Original artwork and audio: two piece themes, six board themes (four hardwood, two marble: Obsidian and Jade), a carved stone wall block, 24 card images cropped from the supplied reference sheet, an app icon, a menu illustration, 15 synthesized sound effects and a seamless ambient music loop.
- **Play aids**: a Flip button rotates the board view in every mode, the Hint button queries the engine in local and AI standard games, and each Power Card shows its name under the art in the hand.
- **Compact centered interface**: every screen uses one centered column with compact buttons, panels, headers and text, and a built-in fit safety (`ScaledFit` in `CenteredScreen`) that measures the content and scales it down when a phone is too small, so nothing is pushed offscreen and no screen needs scrolling. The main menu uses a tile grid; Settings has four tabs (Game, Look, Audio, Network); Card Collection and Deck Builder use six category tabs. One shared button system adds press feedback and haptics. `GameLayoutMetrics` keeps the board, player strips, centered action toolbar, Power hand and dialogs inside one phone screen, from iPhone SE to Pro Max. The match screens (local, AI, Safari host and Direct Match guest) use the same compact style: a slim panel top bar, gold-edged active player strip, one centered toolbar, full-width card art in the Power hand and a compact result card. Every Power Card has an inspect button (ⓘ) that opens a large close-up with its printed text and the exact rule. The Safari guest page uses a flexible board zone that shrinks into the free space left by the player strips, Power hand and card prompts on every screen size.
- Settings for board theme, piece theme, sound, music, volume, haptics, legal-move indicators, coordinates, piece animation, visual effects and screen shake, graphics quality (Lowest, Balanced, High), player name and host port. **Lowest** turns every effect and motion off (no board effects, shake, pulsing check glow, confetti, piece animation or screen transition), so the board is drawn only when something changes and the game stays smooth at 60 fps or more.

## Requirements

- Xcode 26 or newer (required to compile the Wi-Fi Aware Direct Match code; the project uses folder-synchronized groups)
- iOS 17.0 or newer on the device; Direct Match needs iOS 26 and iPhone 12 or newer
- No packages, accounts, API keys or internet access are required to build or play

## Build and test

```bash
xcodebuild test -project PocketChess.xcodeproj -scheme PocketChess \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' CODE_SIGNING_ALLOWED=NO

xcodebuild build -project PocketChess.xcodeproj -scheme PocketChess \
  -sdk iphoneos -configuration Release CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""
```

The same steps run in GitHub Actions (`.github/workflows/ios.yml`) on macOS 26 with Xcode 26: verify assets and Wi-Fi Aware keys, run unit tests on a simulator, run static analysis, build the device app and package an **unsigned IPA**, upload artifacts, and publish a GitHub Release.

## Install the unsigned IPA

The release IPA is built from the iOS device SDK but is **not signed**. iOS will not install it as downloaded. To run it on a real iPhone:

1. Download `PocketChess-1.3.0-unsigned.ipa` from the GitHub Release.
2. Sign it with your own Apple ID using a sideloading tool such as AltStore, SideStore or Sideloadly (free Apple IDs give 7-day provisioning that you refresh), or
3. Clone this repository, open `PocketChess.xcodeproj` in Xcode 26, choose your team under *Signing & Capabilities* and run on your device.

The unsigned IPA has no signature, so it has no Wi-Fi Aware entitlement. Direct Match needs an app signed with a provisioning profile that includes the Wi-Fi Aware capability (`com.apple.developer.wifi-aware`, Publish and Subscribe); without it, Direct Match shows a clear message and Host Match still works.

If repository secrets for signing are added later, the workflow builds a signed IPA too: set `SIGNING_CERTIFICATE_P12` (base64 of a `.p12` certificate), `SIGNING_CERTIFICATE_PASSWORD`, `SIGNING_PROVISIONING_PROFILE` (base64 of a `.mobileprovision` file) and `SIGNING_TEAM_ID`. When all four secrets exist, the optional `Signed IPA` job exports `PocketChess-1.3.0-signed.ipa` and attaches it to the release. Without secrets the workflow publishes only the unsigned IPA.

## Play Direct Match on two iPhones (no network)

1. On both iPhones, open **Direct Match** from the main menu. Both phones need iOS 26, iPhone 12 or newer and this app.
2. On the host iPhone, tap **Host Standard Chess** or **Host Power Chess**. The Direct Match lobby opens and starts the Wi-Fi Aware service. No Wi-Fi router and no cellular signal are needed; keep Wi-Fi on.
3. On the guest iPhone, tap **Join a Game**.
4. Pair the two phones once: tap **Pair iPhone** on the host and **Pair Host iPhone** on the guest, choose the other iPhone in the system list, and confirm the pairing on both phones.
5. The game starts by itself when the guest connects. The host plays White on the normal game screen; the guest plays Black on the snapshot-driven guest screen. For Power Chess, the guest sees their own hand and card prompts.
6. If the link drops, keep both apps open and bring the phones close together; the guest reconnects automatically and the clock stays paused meanwhile. After a game, the host can start a rematch and the new board appears on the guest by itself.

If Direct Match says the app is not signed with the Wi-Fi Aware permission, that app copy needs the Wi-Fi Aware capability in its provisioning profile. **Host Match** on Wi-Fi or Personal Hotspot still works.

## Play Host Match on Wi-Fi or Personal Hotspot (Safari guest)

1. On the host iPhone, connect to Wi-Fi (or turn on Personal Hotspot) and choose **Host Match** or **Power Chess → Host Match (Safari guest)**.
2. When iPhone asks for **Local Network** access, tap **Allow**. If it was turned off before, the lobby shows a warning and an **Open Settings** button (Settings → Privacy & Security → Local Network → Pocket Chess).
3. Keep both devices on the same Wi-Fi, or join the guest to the host's Personal Hotspot. The lobby shows the room code, a QR code and the join link. While the lobby is open it checks the network every two seconds, so turning on Personal Hotspot (even from Control Center) makes the Hotspot chip, link and QR code appear by itself. If more than one network address exists, tap **Wi-Fi**, **Hotspot** or the IPv6 chip so the QR code points at the network the guest uses.
4. On the guest iPhone, scan the QR code with the Camera app and open the link in Safari (or type the link into Safari). The board appears as soon as the page connects. The host plays White and the guest plays Black.
5. Keep the host app in the foreground. The screen stays awake, the board pauses if the guest leaves Safari, and the guest can return to the link to resume the same game.

If the guest sees "cannot open the page": check that the guest joined the same Wi-Fi or hotspot, confirm Local Network is on for Pocket Chess, and try another link chip in the lobby (for example Hotspot instead of Wi-Fi, or the IPv6 link on iOS 18 hotspots). The lobby hint under the chips says which network the QR code uses and reminds you to tap Hotspot when Personal Hotspot is on. On iOS 18 hotspots the host may only get an IPv6 link; some mobile carriers block the IPv4 route to 172.20.10.1, and Safari may reject link-local IPv6 addresses, so if no link opens, use Direct Match (no network) with the app on both phones.

See [docs/NETWORKING.md](docs/NETWORKING.md) for the protocol and [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for how the pieces fit together.

## Power Chess

Read [docs/POWER_CARDS.md](docs/POWER_CARDS.md) for all 24 cards with their original text and the exact rules implemented in the app. In short:

- **Quick Play** deals each player six cards: one from each piece category.
- **Custom Deck** lets you choose exactly six different cards; the opponent gets Quick Play cards.
- Each card works once per game. On your turn you can play a card or make a normal chess move. Prompts below the board show what to tap; you can tap **Cancel** before a card finishes.
- Walls, protection and shields last until the opponent completes their next turn. Kings can never be captured; checkmate, stalemate and king safety always apply.

## Project layout

| Path | Contents |
| --- | --- |
| `PocketChess/Engine/` | Pure Swift chess rules, position, game state and AI |
| `PocketChess/Power/` | Card catalog, deck builder and the complete Power Chess engine |
| `PocketChess/Networking/` | Snapshot protocol, WebSocket/HTTP codec, local host server, Wi-Fi Aware Direct Match transport (`NearbyLink`, `NearbyHostTransport`, `NearbyGuestLink`), local network permission check, network address and QR helpers |
| `PocketChess/App/` | App entry point, session controller, settings, audio and haptics |
| `PocketChess/Views/`, `PocketChess/Theme/` | SwiftUI screens, board, effects overlay (particles, rings, confetti, shake) and compact design system |
| `PocketChess/Resources/Assets.xcassets/` | App icon, cards, pieces, boards, hero image |
| `Config/Info.plist` | Local Network reason, Bonjour service types, Wi-Fi Aware services and local networking exception |
| `Config/PocketChess.entitlements` | Wi-Fi Aware entitlement (Publish and Subscribe) for Direct Match |
| `WebAssets/` | Browser opponent (`opponent.html`), shared cards/pieces/boards/audio served by the host |
| `PocketChessTests/` | Engine (perft), AI, Power Cards, networking, live server, snapshot, Direct Match guest-game tests and session tests |
| `tools/` | Deterministic asset generators, card cropper, bundle builder |
| `docs/` | Architecture, networking, card reference, release notes |

## Tests

`PocketChessTests` covers:

- **Rules**: perft counts for the start position (depth 4), Kiwipete, an endgame position, a promotion position and a tricky position, plus explicit tests for castling, en passant, promotion, pins, check evasion, draws, SAN and FEN round trips.
- **AI**: all five levels return legal moves, higher levels find mates and win tactical positions, seeded play is reproducible.
- **Power Cards**: every one of the 24 cards is exercised end to end, including multi-step targeting, capture-then-finish, cancel rollback, effect expiry, deck validation, Quick Play balance, Codable round trips and game-over handling.
- **Networking**: WebSocket framing and masking, HTTP request parsing, static asset routing and traversal protection, snapshot contents and JSON envelopes, network address labels and link-local IPv6 URLs.
- **Live server**: starts the real `MatchServer` on loopback, loads the join page over HTTP, joins as a WebSocket guest, receives hello and a snapshot, sends a move back, and checks that a wrong room code is rejected.
- **App configuration**: the built Info.plist declares `NSLocalNetworkUsageDescription`, the `_pocketchess._tcp` Bonjour service, `NSAllowsLocalNetworking` and `WiFiAwareServices` (`Publishable` and `Subscribable`). A new Direct Match suite checks the Wi-Fi Aware service name, the entitlements file, the simulator fallback, and the guest move/selection/promotion/card/draw/resign logic.
- **Session**: local standard flow with undo, Hint and Flip, local Power flow with card use and replies, visual effect mapping for moves, captures, checkmate and Power Cards, the visual effects setting, room code format.
- **Layout**: `GameLayoutMetrics` keeps the board, strips, centered toolbar and Power hand inside the screen for six phone sizes, in standard, Power and pending-card states, and enables the compact layout only on small screens.

## Known limitations

- The release IPA is unsigned and needs sideloading or a rebuild with your own Apple team. The unsigned IPA has no Wi-Fi Aware entitlement, so Direct Match needs a rebuild or re-sign with the Wi-Fi Aware capability; Host Match works without it.
- Direct Match (Wi-Fi Aware) needs iPhone 12 or newer with iOS 26 on both phones, and the app must be in the foreground on the host. It cannot be tested on the Simulator; pairing and the live link need two real iPhones.
- iOS requires the host app to have Local Network permission. Pocket Chess asks for it when a room opens and shows an Open Settings button when it is off.
- Apple does not let apps enable Personal Hotspot or read its password. Pocket Chess shows instructions and can generate a Wi-Fi QR code from credentials you type in.
- iOS may suspend the host app in the background; keep Pocket Chess in the foreground while hosting. The screen stays awake during hosting.
- iOS 18 and later hotspots may not route IPv4 between clients. The lobby lists IPv4 and IPv6 join links as separate chips; try the IPv6 or IPv6 link chip if IPv4 does not open.
- Online matches use 10 minutes per side with no increment, host plays White and the browser guest plays Black. There is no internet play, matchmaking or account system by design.
- The interface is designed for iPhone in portrait.

## Credits and license

All chess code, Power Chess rules, UI, illustrations, piece images, board textures, card crops, sounds and music in this repository were created for Pocket Chess. The 24 card images were cropped from the reference sheet supplied with the project (`REFERENCE.jpeg`). Built only with Apple frameworks (SwiftUI, Foundation, Network, WiFiAware, DeviceDiscoveryUI, CryptoKit, AVFoundation, CoreImage, UIKit).
