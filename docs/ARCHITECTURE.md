# Architecture

Pocket Chess is a single iOS app target plus a unit test target. There are no external packages. The code is split into a pure rules core, an optional Power Chess layer, a networking layer and SwiftUI views.

## Layers

```
SwiftUI Views  ──►  GameSession (@MainActor)  ──►  MatchServer (Network.framework)
                         │                              │
                         ├── ChessGame / ChessAI        └── HTTP + WebSocket  ──►  Safari guest
                         └── PowerChessGame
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
- `MatchServer.swift`: an `NWListener`-based raw TCP server. It serves the bundled `WebAssets` folder over HTTP (`/`, `/join/CODE`, `/assets/...`) and upgrades `/ws` to a WebSocket. Only one guest is kept at a time; a reconnecting guest replaces the previous socket. Listener port collisions are retried on the next ports automatically. All callbacks are delivered on the main queue.
- `NetworkInfo.swift`: `getifaddrs`-based IPv4/IPv6 address discovery with Wi-Fi/hotspot ordering, join URL builder, Wi-Fi QR payload builder and CoreImage QR generation.

### App and UI (`PocketChess/App`, `PocketChess/Views`, `PocketChess/Theme`)

- `GameSession` is the single `@MainActor` observable controller. It owns navigation, the active `ChessGame` or `PowerChessGame`, board selection state, AI scheduling, hosting state, clocks, draw offers and snapshot publishing. Online moves from the guest are validated by calling the same engine methods the host uses, so the host stays authoritative.
- `MatchServer` callbacks are forwarded to the main actor with `Task { @MainActor in ... }`. After every change the session calls `publishSnapshot()`.
- Clocks: 10 minutes per side, ticked every 0.25 s while the guest is connected and the game is not over; a flag fall claims a timeout win for the other side.
- `SoundManager` plays WAV files from `WebAssets/audio` via `AVAudioPlayer` using the ambient audio category (respects the ring/silent switch). `Haptics` wraps UIKit feedback generators and follows the haptics setting.
- Views: `MainMenuView`, `AISetupView`, `PowerSetupView`, `CardCollectionView` + detail sheet, `DeckBuilderView`, `HostLobbyView`, `GameView` (with `BoardView`, `PlayerStrip`, `PowerHandView`, `GameToolbar`, `GameOverOverlay`), `SettingsView`, all sharing the walnut/gold design system in `Theme.swift`. `Theme.swift` holds the reusable controls: `GoldButtonStyle` for call-to-action buttons, `PressScaleButtonStyle` for cards and tiles, `ChipButton`, `PillButton`, `MenuButton`, `Panel`, `ScreenHeader` and `SectionTitle`.
- Responsive layout: `LayoutMetrics.swift` defines `GameLayoutMetrics`, a pure struct that takes the available width and height, the game mode and whether a Power card prompt is open. It returns a compact flag, the board side, the strip, toolbar, info and hand heights, and the fixed overhead. `GameView` reads the size with a `GeometryReader`, gives the board an explicit square frame, pins the action toolbar and Power hand to a fixed height and lets spacers absorb spare space on tall screens. Setup, card, deck, settings and lobby screens cap their content width and use adaptive grids and wrapping text so nothing clips on narrow phones.
- Effects: `GameEffects.swift` defines `BoardEffectKind` and `BoardEffect`, and maps every standard move and Power Card to an effect kind. `GameSession` publishes the current `effect` together with an increasing id after each action and clears it when its lifetime ends; the same session publishes `hintMove`/`hintLabel` for the Hint button and `manualFlip` for the Flip button. `EffectsOverlay.swift` renders the effect above the pieces with a `TimelineView` + `Canvas` (rings, deterministic sparks, teleport streaks, shield hexagons, hint arrow, victory rays and confetti, defeat/draw flashes) plus a `ShakeEffect` geometry effect on the board. The `visualEffects` setting turns the overlay and shake off.
- Hint: `GameSession.requestHint()` runs `ChessAI.bestMove` off the main actor with a short time limit, checks that the position has not changed, converts the move to SAN and emits a `.hint` effect. The hint clears on the next move, undo or new game.

### Web client (`WebAssets/opponent.html`)

A single self-contained HTML file with inline CSS and vanilla JavaScript. It opens a WebSocket to `/ws`, sends `join` with the room code, and renders every new snapshot from Black's point of view: board, pieces, highlights, promotion picker, legal moves, Power hand and pending prompts, walls, protection rings, captured pieces, clocks, move log, result overlay, draw offers, resign, sound effects, board effects (shake, flash, hit glints and a floating notation banner driven by new snapshot events), the six board themes, and automatic reconnect. Shared images and audio are served from `/assets/...`.

## Offline behaviour

Nothing in the app or the browser page contacts the internet. The join link points at the host iPhone's local address. The only data exchanged is the snapshot JSON and client intents over the local network socket.
