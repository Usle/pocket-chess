# Architecture

Pocket Chess is a single iOS app target plus a unit test target. There are no external packages. The code is split into a pure rules core, an optional Power Chess layer, a networking layer and SwiftUI views.

## Layers

```
SwiftUI Views  ──►  GameSession (@MainActor)  ──►  MatchServer (Network.framework)
                         │                              │
                         │                              └── HTTP + WebSocket ──► Safari guest
                         ├── ChessGame / ChessAI
                         ├── PowerChessGame
                         ├── LocalNetworkPermission (Bonjour preflight)
                         ├── NearbyHostTransport / NearbyGuestLink  ──► Wi-Fi Aware ──► second iPhone
                         │        (NearbyGuestController + NearbyGuestGame render snapshots)
                         └──
                                   │
                                   ▼
                     ChessPosition / ChessRules / RuleContext
```

### Engine (`PocketChess/Engine`)

- `ChessTypes.swift`: `ChessColor`, `PieceKind`, `Piece` (with a stable `id`), `Move`, `ChessPosition`, `CastlingRights`, `RuleContext`, `GameStatus`, `AIDifficulty`.
- `ChessRules.swift`: pseudo-legal and legal move generation, attack detection, castling, en passant, SAN, insufficient material, repetition keys, and `applyUnchecked` for applying a move without legality checks. Every function takes an optional `RuleContext` (walls and protected piece IDs) that standard chess leaves empty.
- `ChessGame.swift`: standard game state, move records, draw rules, undo stack, resign/draw/timeout and `perft`.
- `ChessAI.swift`: negamax with alpha-beta pruning, quiescence search at higher levels, MVV-LVA move ordering, iterative deepening, and five level configurations that change depth, time budget, quiescence use and deliberate weak-move chance.

### Power Chess (`PocketChess/Power`)

- `PowerCards.swift`: the 24-card catalog (original card text and the implemented rule text), the deck validator, seeded Quick Play deck generator and per-player hand state.
- `PowerChessGame.swift`: a separate game type that wraps `ChessPosition` and never changes standard chess rules. It adds:
  - hands, effects (Royal Shield, Color Control, Castle Wall) with an expiry based on completed turns,
  - captured-piece pools per player (used by Emergency Call and Sacrifice),
  - a `PendingPowerAction` state machine describing the current prompt, valid target squares and choices,
  - validated methods `makeMove`, `beginCard`, `inputSquare`, `inputChoice`, `finishCard`, `cancelCard`, `resign`, `agreeDraw`, `claimTimeout`.
  - a backup snapshot so cancelling after a partial multi-step card (for example after the first capture of Fork) restores the position, captured pools and card availability.

Every card is applied only through these methods. Multi-step cards first save a backup and mutate the position with `advanceTurn: false`; `completeCard` marks the card used, advances the side to move and runs check, checkmate, stalemate, fifty-move and threefold checks. Effects are removed when `completedTurns` reaches `expiresAtTurn` (`activation turns + 2`), which is after the opponent finishes their next turn.

### Networking (`PocketChess/Networking`)

- `MatchModels.swift`: `MatchSnapshot` and related wire types, `ClientMessage`, `ServerEnvelope`, `WireCodec`, and `SnapshotBuilder`, which converts either game type into a complete snapshot. The browser guest needs no chess rules because the host sends the board, legal moves, pending card prompt, effects, clocks and status.
- `WireCodec.swift`: RFC 6455 WebSocket frame encode/decode, the handshake accept-key helper, HTTP request-head parsing, static asset routing (`StaticWebServer`) with traversal protection, and the `WebAssets` bundle locator.
- `MatchServer.swift`: an `NWListener`-based raw TCP server. It serves the bundled `WebAssets` folder over HTTP (`/`, `/join/CODE`, `/assets/...`) and upgrades `/ws` to a WebSocket. Only one guest is kept at a time; a reconnecting guest replaces the previous socket. A busy port — whether the listener fails or waits with `EADDRINUSE` — retries the next ports automatically. All callbacks are delivered on the main queue.
- `LocalNetworkPermission.swift`: triggers the iOS Local Network alert by advertising and browsing a temporary `_pocketchess._tcp` Bonjour service, then reports `allowed`, `denied` (DNS error `-65570`) or `unavailable`. The host lobby runs it when a room opens and when the app returns to the foreground; a denied state shows a warning with an Open Settings button.
- `NetworkInfo.swift`: `getifaddrs`-based address discovery that keeps only Wi-Fi and Personal Hotspot interfaces (no cellular, VPN or AWDL), labels each address (`Wi-Fi`, `Hotspot`, IPv6 variants), formats link-local IPv6 URLs with an `en0` zone, builds join URLs, and generates Wi-Fi QR payloads and CoreImage QR codes.
- `NearbyLink.swift`: Direct Match types. `NearbyLinkState`, `NearbyService.serviceName` (`_pocketchess._tcp`), the `@MainActor` protocols `NearbyHosting` and `NearbyJoining`, `NearbyLinkFactory` (returns `nil` and `isSupported == false` on the Simulator or before iOS 26), `ClientMessage.nearby(...)`, `NearbyErrorInfo` (maps `WAError` / `NWError.wifiAware` to short messages), and the `WAPublishableService` / `WASubscribableService` extensions. All Wi-Fi Aware code is behind `#if canImport(WiFiAware) && !targetEnvironment(simulator)` and `@available(iOS 26.0, *)`.
- `NearbyHostTransport.swift`: host side of Direct Match. `NetworkListener` for `.wifiAware(.connecting(to: .pocketChessPublishable, from: .allPairedDevices))`, typed `Coder(receiving: ClientMessage.self, sending: ServerEnvelope.self, using: NetworkJSONCoder()) { TCP() }`, `.wifiAware { $0.performanceMode = .bulk }`, `.serviceClass(.bestEffort)`. Keeps one guest `NetworkConnection`, observes `WAPairedDevice.allDevices`, and reports state, guest join/leave, messages and paired device names on the main actor.
- `NearbyGuestLink.swift`: guest side of Direct Match. `NetworkBrowser` for `.wifiAware(.connecting(to: .allPairedDevices, from: .pocketChessSubscribable))`, connects to the paired host's `NetworkConnection` with the same coder, decodes `ServerEnvelope` values and sends `ClientMessage` values.
- `Config/Info.plist` (repo root): declares `NSLocalNetworkUsageDescription`, `NSBonjourServices` (`_pocketchess._tcp`, `_http._tcp`), `NSAppTransportSecurity` → `NSAllowsLocalNetworking` and `WiFiAwareServices` (`_pocketchess._tcp` → `Publishable`, `Subscribable`). `Config/PocketChess.entitlements` declares `com.apple.developer.wifi-aware` with `Publish` and `Subscribe`. The app target merges the plist keys with its generated Info.plist, sets `CODE_SIGN_ENTITLEMENTS`, and weak-links `WiFiAware` and `DeviceDiscoveryUI` so the app still launches on older iOS and on the Simulator.

### App and UI (`PocketChess/App`, `PocketChess/Views`, `PocketChess/Theme`)

- `GameSession` is the single `@MainActor` observable controller. It owns navigation, the active `ChessGame` or `PowerChessGame`, board selection state, AI scheduling, hosting state, the selected join address, the Local Network status, clocks, draw offers and snapshot publishing. Online moves from the guest are validated by calling the same engine methods the host uses, so the host stays authoritative. `refreshNetworkInfo()` is idempotent: it reads `NetworkInfo.addresses()`, keeps the selected address while it still exists, publishes only changed values, rebuilds the QR image only when the primary join URL changes and exposes `hotspotDetected` for the lobby hint. `HostLobbyView` polls it every two seconds in a `.task` loop while the lobby is on screen.
- `MatchServer` and `LocalNetworkPermission` callbacks are forwarded to the main actor. After every change the session calls `publishSnapshot()`.
- Clocks: 10 minutes per side, ticked every 0.25 s while the guest is connected and the game is not over; a flag fall claims a timeout win for the other side.
- `SoundManager` plays WAV files from `WebAssets/audio` via `AVAudioPlayer` using the ambient audio category (respects the ring/silent switch). `Haptics` wraps UIKit feedback generators and follows the haptics setting.
- Views: `MainMenuView` (tile grid with icon tiles, the Direct Match / Host Match group and Settings), `AISetupView`, `PowerSetupView`, `CardBrowserViews.swift` (`CardCollectionView` and `DeckBuilderView` with six category chip tabs, a fixed deck strip, an inspect button (ⓘ) on every card and the `CardDetailSheet`), `HostLobbyView` (compact join card with QR code and room code side by side, hotspot/Wi-Fi link chips with a live hint line, copy button, Local Network status, permission/error panels, and the Wi-Fi QR form in a sheet), `GameView` (with `BoardView`, `PlayerStrip`, `PowerHandView`, `GameToolbar`, `GameOverOverlay`), `SettingsView` (four tabs: Game, Look, Audio, Network), the Direct Match views (`NearbyViews.swift`: setup, host lobby, pairing button/label and DeviceDiscoveryUI wrappers; `NearbyGuestView.swift`: guest lobby and snapshot-driven board), all sharing the walnut/gold design system in `Theme.swift`.
- Match screens: local/AI games and the guest game (`NearbyGuestBoardScreen`) share one compact match style: a rounded panel top bar, a gold-edged active player strip with gradient clock capsule, one centered toolbar, full-width Power Card art with a USED badge and an ⓘ inspect badge, and a compact result card inside `ScaledFit`. The screen column is capped at 460 pt and `GameLayoutMetrics` receives `min(width, 460)`, so the board never grows past the compact column on large phones. `CardDetailSheet` is the card inspector: a large card image (up to 272 × 250 pt) with the card name, category, printed text and the exact in-app rule, laid out with `ScaledFit` (no scrolling). It opens from the card collection, the deck builder and the Power hand in a match, in both the host and the guest screens.
- Design system and fit safety: `Theme.swift` holds the compact reusable controls (`GoldButtonStyle`, `PressScaleButtonStyle`, `ChipButton`, `PillButton`, `MenuTile`, `SegmentedTabs`, `Panel`, `ScreenHeader`, `SectionTitle`). `CenteredScreen` lays out one centered column with no scrolling: `ScaledFit` measures the column's natural size, reports it through `FitSizeKey`, and scales it down (never up) with `scaleEffect` and a matching reported frame when it would be taller than the available height. Every menu, setup, lobby, card, deck, settings and Direct Match screen uses `CenteredScreen`, so nothing can be pushed offscreen. `WalnutBackground` pins the 1024 × 1024 `bg_walnut` image to the `GeometryReader` size with `.frame(width:height:).clipped()`; before this, `.resizable().scaledToFill()` inside the `ZStack` reported a square width equal to the screen height (956 pt on Pro Max) and widened every column past the screen edges.
- Responsive layout: `LayoutMetrics.swift` defines `GameLayoutMetrics`, a pure struct that takes the available width and height, the game mode and whether a Power card prompt is open. It returns a compact flag, the board side, the top bar, strip, toolbar, info and hand heights, and the fixed overhead. `GameView` and the guest board screen (`NearbyGuestBoardScreen`) read the size with a `GeometryReader`, center one fixed-width column under the top bar, give the board an explicit square frame, center the equal-width action toolbar and the Power hand, and wrap that column in `ScaledFit` so it can only shrink if it would overflow. Setup, card, deck, settings and lobby screens use compact tiles and grids so nothing clips on narrow phones.
- Effects: `GameEffects.swift` defines `BoardEffectKind` and `BoardEffect`, and maps every standard move and Power Card to an effect kind. `GameSession` publishes the current `effect` together with an increasing id after each action and clears it when its lifetime ends; the same session publishes `hintMove`/`hintLabel` for the Hint button and `manualFlip` for the Flip button. `EffectsOverlay.swift` renders the effect above the pieces with a `TimelineView` + `Canvas` (rings, deterministic sparks, teleport streaks, shield hexagons, hint arrow, victory rays and confetti, defeat/draw flashes) plus a `ShakeEffect` geometry effect on the board. The `visualEffects` setting turns the overlay and shake off.
- Hint: `GameSession.requestHint()` runs `ChessAI.bestMove` off the main actor with a short time limit, checks that the position has not changed, converts the move to SAN and emits a `.hint` effect. The hint clears on the next move, undo or new game.

### Web client (`WebAssets/opponent.html`)

A single self-contained HTML file with inline CSS and vanilla JavaScript. It opens a WebSocket to `/ws`, sends `join` with the room code, and renders every new snapshot from Black's point of view: board, pieces, highlights, promotion picker, legal moves, Power hand and pending prompts, walls, protection rings, captured pieces, clocks, move log, result overlay, draw offers, resign, sound effects, board effects (shake, flash, hit glints and a floating notation banner driven by new snapshot events), the six board themes, and automatic reconnect. Shared images and audio are served from `/assets/...`.

The page is a non-scrollable three-part shell (`topBar`, `board-zone`, `bottomBar`) sized with CSS container queries. The board zone is a size container, and the board side is `min(100cqw, calc(100cqh - budget))` so it shrinks to the free space left by the player strips, the Power hand and an open card prompt. Compact, short and landscape media queries tighten spacing and fonts; modals respect the safe area. The action buttons and dialogs therefore stay on screen on every phone size.

## Configuration (`Config/Info.plist`)

The app target keeps `GENERATE_INFOPLIST_FILE = YES` and sets `INFOPLIST_FILE = Config/Info.plist`. Xcode writes its generated keys into that file, while the Local Network reason, Bonjour service types and local networking exception come from the file itself. The build setting form `INFOPLIST_KEY_NSBonjourServices` is not used because Xcode drops array values.

## Offline behaviour

Nothing in the app or the browser page contacts the internet. The join link points at the host iPhone's local Wi-Fi or hotspot address. The only data exchanged is the snapshot JSON and client intents over the local network socket.
