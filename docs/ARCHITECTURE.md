# Architecture

Pocket Chess is a single iOS app target plus a unit test target. There are no external packages. The code is split into a pure rules core, an optional Power Chess layer, a networking layer and SwiftUI views.

## Layers

```
SwiftUI Views  ──►  GameSession (@MainActor)  ──►  MatchServer (Network.framework)
                         │                              │
                         ├── ChessGame / ChessAI        └── HTTP + WebSocket  ──►  Safari guest
                         ├── PowerChessGame
                         └── LocalNetworkPermission (Bonjour preflight)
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
- `Config/Info.plist` (repo root): declares `NSLocalNetworkUsageDescription`, `NSBonjourServices` (`_pocketchess._tcp`, `_http._tcp`) and `NSAppTransportSecurity` → `NSAllowsLocalNetworking`. The app target merges these keys with its generated Info.plist.

### App and UI (`PocketChess/App`, `PocketChess/Views`, `PocketChess/Theme`)

- `GameSession` is the single `@MainActor` observable controller. It owns navigation, the active `ChessGame` or `PowerChessGame`, board selection state, AI scheduling, hosting state, the selected join address, the Local Network status, clocks, draw offers and snapshot publishing. Online moves from the guest are validated by calling the same engine methods the host uses, so the host stays authoritative.
- `MatchServer` and `LocalNetworkPermission` callbacks are forwarded to the main actor. After every change the session calls `publishSnapshot()`.
- Clocks: 10 minutes per side, ticked every 0.25 s while the guest is connected and the game is not over; a flag fall claims a timeout win for the other side.
- `SoundManager` plays WAV files from `WebAssets/audio` via `AVAudioPlayer` using the ambient audio category (respects the ring/silent switch). `Haptics` wraps UIKit feedback generators and follows the haptics setting.
- Views: `MainMenuView`, `AISetupView`, `PowerSetupView`, `CardCollectionView` + detail sheet, `DeckBuilderView`, `HostLobbyView`, `GameView` (with `BoardView`, `PlayerStrip`, `PowerHandView`, `GameToolbar`, `GameOverOverlay`), `SettingsView`, all sharing the walnut/gold design system in `Theme.swift`. `Theme.swift` holds the compact reusable controls (`GoldButtonStyle`, `PressScaleButtonStyle`, `ChipButton`, `PillButton`, `MenuButton`, `Panel`, `ScreenHeader`, `SectionTitle`) and `CenteredScreen`, which centers each screen's content in one column and only scrolls when the content is taller than the screen.
- Responsive layout: `LayoutMetrics.swift` defines `GameLayoutMetrics`, a pure struct that takes the available width and height, the game mode and whether a Power card prompt is open. It returns a compact flag, the board side, the top bar, strip, toolbar, info and hand heights, and the fixed overhead. `GameView` reads the size with a `GeometryReader`, centers one fixed-width column under the top bar, gives the board an explicit square frame, centers the equal-width action toolbar and the Power hand, and keeps every section inside the screen from iPhone SE to Pro Max. Setup, card, deck, settings and lobby screens use `CenteredScreen` with compact tiles and grids so nothing clips on narrow phones.
- Effects: `GameEffects.swift` defines `BoardEffectKind` and `BoardEffect`, and maps every standard move and Power Card to an effect kind. `GameSession` publishes the current `effect` together with an increasing id after each action and clears it when its lifetime ends; the same session publishes `hintMove`/`hintLabel` for the Hint button and `manualFlip` for the Flip button. `EffectsOverlay.swift` renders the effect above the pieces with a `TimelineView` + `Canvas` (rings, deterministic sparks, teleport streaks, shield hexagons, hint arrow, victory rays and confetti, defeat/draw flashes) plus a `ShakeEffect` geometry effect on the board. The `visualEffects` setting turns the overlay and shake off.
- Hint: `GameSession.requestHint()` runs `ChessAI.bestMove` off the main actor with a short time limit, checks that the position has not changed, converts the move to SAN and emits a `.hint` effect. The hint clears on the next move, undo or new game.

### Web client (`WebAssets/opponent.html`)

A single self-contained HTML file with inline CSS and vanilla JavaScript. It opens a WebSocket to `/ws`, sends `join` with the room code, and renders every new snapshot from Black's point of view: board, pieces, highlights, promotion picker, legal moves, Power hand and pending prompts, walls, protection rings, captured pieces, clocks, move log, result overlay, draw offers, resign, sound effects, board effects (shake, flash, hit glints and a floating notation banner driven by new snapshot events), the six board themes, and automatic reconnect. Shared images and audio are served from `/assets/...`.

The page is a centered, non-scrollable flex layout with compact controls. The board width is capped by the viewport height; `body.power` and `body.has-prompt` classes shrink it further while the Power hand or a card prompt is visible, so the action buttons and dialogs stay on screen.

## Configuration (`Config/Info.plist`)

The app target keeps `GENERATE_INFOPLIST_FILE = YES` and sets `INFOPLIST_FILE = Config/Info.plist`. Xcode writes its generated keys into that file, while the Local Network reason, Bonjour service types and local networking exception come from the file itself. The build setting form `INFOPLIST_KEY_NSBonjourServices` is not used because Xcode drops array values.

## Offline behaviour

Nothing in the app or the browser page contacts the internet. The join link points at the host iPhone's local Wi-Fi or hotspot address. The only data exchanged is the snapshot JSON and client intents over the local network socket.
