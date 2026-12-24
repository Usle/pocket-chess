# Offline multiplayer and protocol

## Roles

- **Host (iPhone app)**: authoritative game server. Runs the rules, Power Card validation, clocks, draw offers and result detection. Holds the game state in memory for the whole session.
- **Guest (browser)**: a thin client. It sends intents and renders snapshots. It never computes legal moves or card rules.

The host always plays White; the guest always plays Black. A standard game uses 10 minutes per side; the guest clock runs only while connected and the game is active.

## Transport

`MatchServer` listens on TCP port 8080 by default (configurable in Settings; if busy, the next ports are tried and the lobby shows the port actually bound) on all local interfaces.

| Route | Response |
| --- | --- |
| `GET /` or `GET /join/<CODE>` | `WebAssets/opponent.html` |
| `GET /assets/<folder>/<file>` | Allowed folders: `audio`, `board`, `cards`, `pieces`, `ui`. File names are restricted to letters, digits, `.`, `_`, `-`. Any decoded `..` or backslash is rejected. |
| `GET /healthz` | `200 ok` |
| `GET /favicon.ico` | `204` |
| `GET /ws` with `Upgrade: websocket` | RFC 6455 upgrade (SHA-1 accept key), then text frames |
| Anything else | `404` / `405` |

All HTTP responses use `Connection: close`. WebSocket frames from the browser are masked; server frames are not. Fragmented text frames are reassembled; messages above 64 KiB are rejected. Ping frames are answered with pong frames.

## WebSocket messages

Host to guest:

```json
{"type":"hello","room":"ABCD","color":"black","protocolVersion":1}
{"type":"snapshot","snapshot":{ ... }}
{"type":"error","message":"Room code not found."}
```

Guest to host:

```json
{"type":"join","room":"ABCD"}
{"type":"move","from":12,"to":28,"promotion":"queen"}
{"type":"beginCard","cardID":"rook_cannon"}
{"type":"inputSquare","square":28}
{"type":"inputChoice","choice":"queen"}
{"type":"finishCard"}
{"type":"cancelCard"}
{"type":"offerDraw"}
{"type":"acceptDraw"}
{"type":"declineDraw"}
{"type":"resign"}
{"type":"ping"}
```

`promotion` is only needed when the host's snapshot lists several legal moves with the same `from`/`to` and different promotion pieces. `inputSquare`, `inputChoice`, `finishCard` and `cancelCard` are only accepted while a Power Card owned by Black is waiting for input; `beginCard` is only accepted on Black's turn with no card pending. Illegal intents produce an `error` message and leave the game unchanged.

## Snapshot

The host sends a full snapshot after every change. Important fields:

| Field | Meaning |
| --- | --- |
| `protocolVersion`, `room`, `mode`, `revision`, `gameNumber` | Identity. `revision` increases on every published snapshot; `gameNumber` increases on rematches. |
| `fen` | Current FEN (informational). |
| `board` | 64 entries, index 0 = a1, each `null` or a code such as `wK`, `bP`. |
| `sideToMove` | `white` or `black`. |
| `status` | `kind` (`ongoing`, `checkmate`, `stalemate`, `insufficientMaterial`, `threefoldRepetition`, `fiftyMoveRule`, `drawAgreed`, `resigned`, `timeout`), `winner`, `reason`, `headline` (from Black's point of view), `detail`, `title`, `isOver`. |
| `legalMoves` | Legal moves for `sideToMove`; empty while a Power Card awaits input or the game is over. Each move has `from`, `to`, `promotion` (or `null`), `isEnPassant`, `isCastle`, `isDoublePawn`. |
| `checkedKingSquare` | Square of the king in check, or `null`. |
| `lastMove` | `{from, to}` or `null`. |
| `captured` | `white`: pieces captured by White (black pieces), `black`: pieces captured by Black (white pieces), highest value first. |
| `events` | Last 80 events (moves and card plays) with number, colour, notation, title, `isCard`, `cardID`, `squares`, `isCheck`, `isCheckmate`. |
| `hands` | Power Chess only: `{white: [{cardID, used}], black: [...]}`. |
| `pending` | Power Chess only, when a card needs input: `cardID`, `actor`, `step`, `prompt`, `validSquares`, `options`, `optionLabels`, `allowsFinish`, `origin`, `firstTarget`. |
| `effects` | Power Chess only: `walls` (squares), `protectedWhite`, `protectedBlack` (squares of protected pieces), `shieldWhite`, `shieldBlack`. |
| `clock` | `enabled`, `whiteMs`, `blackMs`, `running` (`white`, `black`, or `null` while paused). |
| `drawOfferBy` | `white`, `black` or `null`. |
| `opponentConnected` | Host-side flag (the guest can ignore it). |
| `whiteName`, `blackName`, `theme` (`board`, `piece`), `soundEnabled` | Presentation hints. |

## Connection lifecycle

1. Browser loads `/join/<CODE>`, opens `ws://<host>/ws` and sends `join`.
2. The server checks the room code, sends `hello`, notifies the host (`onGuestJoined`), and the host starts publishing snapshots. The host lobby switches to the game screen.
3. If the browser disconnects, the host marks the guest offline, pauses the clock and keeps the game state. A new `join` with the same room code replaces the old socket and resumes play.
4. Rematch: the host resets the board in the same room (`gameNumber` increases). The guest sees the new snapshot immediately.
5. Closing the room stops the listener and invalidates the room code.

## Known network limitations

- Apple does not expose a public API to turn on Personal Hotspot or to read its name/password. The lobby explains how to enable it and can generate a Wi-Fi QR code from credentials the user types.
- Some iOS 18+ Personal Hotspots do not route IPv4 between clients. The lobby lists every IPv4 and IPv6 address; an IPv6 join link uses the same host and port.
- If the host app is backgrounded, iOS may suspend it and the browser loses its connection. Keep the host app in the foreground; the idle timer is disabled while hosting.
- There is no relay, discovery or internet transport. Both devices must share the same Wi-Fi or hotspot network.
- A browser on the same iPhone as the host is not supported; the guest should be a second device.
