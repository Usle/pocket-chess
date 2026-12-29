# Offline multiplayer and protocol

## Roles

- **Host (iPhone app)**: authoritative game server. Runs the rules, Power Card validation, clocks, draw offers and result detection. Holds the game state in memory for the whole session.
- **Guest (browser or second iPhone)**: a thin client. It sends intents and renders snapshots. It never computes legal moves or card rules.

The host always plays White; the guest always plays Black. A standard game uses 10 minutes per side; the guest clock runs only while connected and the game is active.

## Direct Match (Wi-Fi Aware, no network)

When both phones have the app, they play directly without a Wi-Fi router, hotspot or cellular signal:

- **Host transport** (`NearbyHostTransport.swift`): `NetworkListener` for `.wifiAware(.connecting(to: .pocketChessPublishable, from: .allPairedDevices))` using a typed `Coder` (`ClientMessage` in, `ServerEnvelope` out, `NetworkJSONCoder`) over `TCP()`, with `performanceMode = .bulk` and `.serviceClass(.bestEffort)`. It accepts one guest `NetworkConnection` at a time. The service is `_pocketchess._tcp` (`NearbyService.serviceName`), which must match the key under `WiFiAwareServices` in `Config/Info.plist`.
- **Guest link** (`NearbyGuestLink.swift`): `NetworkBrowser` for `.wifiAware(.connecting(to: .allPairedDevices, from: .pocketChessSubscribable))` finds the paired host and opens a `NetworkConnection` with the same coder.
- **Pairing**: `WAPairedDevice.allDevices` is observed on both phones; a newly paired iPhone triggers a fresh browse or publish. The system pairing sheet comes from Apple's DeviceDiscoveryUI (`DevicePicker` / `DevicePairingView` wrappers in `NearbyViews.swift`).
- **Messages**: the same `ServerEnvelope` and `ClientMessage` JSON as the browser transport, without the room code: host sends `hello`, `snapshot` and `error`; guest sends `join`, `move`, `beginCard`, `inputSquare`, `inputChoice`, `finishCard`, `cancelCard`, `offerDraw`, `acceptDraw`, `declineDraw`, `resign` and `ping`.
- **State**: the host stays authoritative and publishes snapshots from the same `SnapshotBuilder`. `NearbyGuestGame` and `NearbyGuestController` hold the guest copy: board, legal moves, promotion choices, card hand and pending prompts, draw offers and resign.
- **Reconnect**: if the link drops, the host marks the guest offline, pauses the clock and keeps the game; the guest browses again and reconnects to the paired host when it is in range. The host can also tap **Retry Link**.
- **Requirements**: iOS 26 and iPhone 12 or newer on both phones. The entitlement `com.apple.developer.wifi-aware` (Publish and Subscribe) lives in `Config/PocketChess.entitlements`; without it (for example in an unsigned IPA) the lobby shows a clear message and the browser Host Match still works. The Wi-Fi Aware code is compiled only for real devices (`#if canImport(WiFiAware) && !targetEnvironment(simulator)`); the Simulator reports Direct Match as unsupported.
- **Errors**: `NearbyErrorInfo` maps `WAError` and `NWError.wifiAware` values to short messages and whether **Retry Link** makes sense (for example no paired device, radio unavailable, not signed with the Wi-Fi Aware permission).

## Local Network permission

iOS requires Local Network access for Bonjour and can silently drop incoming connections when the host app has not been granted access. Listening alone does not show the alert, so the app runs a Bonjour preflight when a room opens:

- `Config/Info.plist` declares `NSLocalNetworkUsageDescription`, `NSBonjourServices` (`_pocketchess._tcp`, `_http._tcp`) and `NSAppTransportSecurity` → `NSAllowsLocalNetworking`.
- `LocalNetworkPermission` advertises a temporary `_pocketchess._tcp` service with `NWListener` and browses for it with `NWBrowser`. This makes iOS show the Local Network alert the first time and reports `allowed`, `denied` (DNS error `-65570`) or `unavailable`.
- If access is denied, the lobby shows a warning and an **Open Settings** button. The check runs again when the app returns to the foreground.

Safari traffic itself does not need Local Network permission on the guest device.

## Transport

`MatchServer` listens on TCP on all interfaces. The default port is 8080 (configurable in Settings). If a port is busy — including when the listener enters the `waiting` state with `EADDRINUSE` — the next ports are tried automatically and the lobby shows the port actually bound.

| Route | Response |
| --- | --- |
| `GET /` or `GET /join/<CODE>` | `WebAssets/opponent.html` |
| `GET /assets/<folder>/<file>` | Allowed folders: `audio`, `board`, `cards`, `pieces`, `ui`. File names are restricted to letters, digits, `.`, `_`, `-`. Any decoded `..` or backslash is rejected. |
| `GET /healthz` | `200 ok` |
| `GET /favicon.ico` | `204` |
| `GET /ws` with `Upgrade: websocket` | RFC 6455 upgrade (SHA-1 accept key), then text frames |
| Anything else | `404` / `405` |

All HTTP responses use `Connection: close`. WebSocket frames from the browser are masked; server frames are not. Fragmented text frames are reassembled; messages above 64 KiB are rejected. Ping frames are answered with pong frames.

## Address selection

`NetworkInfo.addresses()` lists only Wi-Fi (`en*`) and Personal Hotspot (`bridge*`, `ap*`) interfaces. Cellular (`pdp_ip*`), VPN (`utun*`, `ipsec*`) and AirDrop/AWDL interfaces are excluded because the Safari guest cannot reach them. Link-local IPv6 addresses are included with an `en0` zone in the URL (`http://[fe80::…%25en0]:port/join/CODE`) for iOS 18 hotspots.

Addresses are ranked Wi-Fi IPv4, Hotspot IPv4, global IPv6, then link-local IPv6. When there is more than one, the lobby shows a chip with an icon for each one (`Wi-Fi`, `Hotspot`, `Wi-Fi IPv6`, `Hotspot IPv6`, `Hotspot IPv6 link`). Tapping a chip switches the QR code and join link to that address.

While the host lobby is open it calls `GameSession.refreshNetworkInfo()` every two seconds. That method only publishes when the address list, the chosen link or the QR image really changes, so the lobby stays still during play and a Personal Hotspot that is switched on (or off) while the lobby is open shows up within about two seconds, without a manual Refresh. The lobby also shows a hint line under the chips: when a hotspot interface exists it says that Personal Hotspot is on and reminds the host to tap **Hotspot** if the guest joined the hotspot.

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

## Troubleshooting

- **iOS asks for Local Network**: tap Allow. Without it, the guest's Safari cannot reach the host.
- **Guest cannot open the page**: confirm both devices are on the same Wi-Fi, or connect the guest to the host's Personal Hotspot. Turn on Personal Hotspot before or while the lobby is open: the lobby refreshes the addresses by itself every two seconds, and the hint line tells you whether the QR code uses Wi-Fi or Hotspot. Then try another address chip (Wi-Fi versus Hotspot, or an IPv6 link).
- **Hotspot on iOS 18 and newer**: hotspots on IPv6-only mobile plans give the guest an IPv4 `192.0.0.2` (CLAT) address and may not route to the host's `172.20.10.1`. The host may only list an IPv6 link (`Hotspot IPv6` or `Hotspot IPv6 link`). Browsers reject IPv6 zone IDs such as `%25en0`, so a link-local Safari link can fail even when the address is correct. If no hotspot link opens in Safari, use Direct Match (Wi-Fi Aware, no network) with the app on both phones.
- **Hotspot turned on after the lobby opened**: no manual step is needed. The lobby polls the network every two seconds; the Hotspot chip, link and QR code replace the old Wi-Fi details as soon as the hotspot interface gets an address.
- **Guest left Safari**: return to the same link; the board and clocks resume.
- **Host app in the background**: iOS may pause it. Keep Pocket Chess open on the host iPhone.

## Known network limitations

- Apple does not expose a public API to turn on Personal Hotspot or to read its name/password. The lobby explains how to enable it and can generate a Wi-Fi QR code from credentials the user types.
- Some Wi-Fi networks isolate clients from each other. Use Personal Hotspot in that case, or Direct Match.
- A Personal Hotspot started on an iPhone with an IPv6-only mobile plan can be unreachable from the guest over IPv4 or over a Safari link-local IPv6 URL. This is a limit of the hotspot routing and Safari, not of the room server; Direct Match avoids it because no network is involved.
- There is no relay, internet transport or matchmaking. Browser Host Match needs both devices on the same Wi-Fi or hotspot network; Direct Match needs iPhone 12 or newer with iOS 26 on both phones and no network at all.
- A browser on the same iPhone as the host is not supported; the guest should be a second device.
