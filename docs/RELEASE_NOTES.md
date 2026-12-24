# Pocket Chess 1.2.1

Pocket Chess 1.2.1 fixes cross-device multiplayer and makes the whole interface much more compact and centered. Every screen and button is smaller, sits in the center of the screen and stays fully visible on a phone screen. It is still a complete offline iPhone chess app written in SwiftUI with no third-party dependencies.

## Multiplayer fixes in 1.2.1

- **Local Network permission now works**: the app declares `_pocketchess._tcp` and `_http._tcp` in a real `Config/Info.plist` (Xcode had silently dropped the old array setting) and runs a small Bonjour check when a room opens. iOS now shows its Local Network alert. If access is off, the lobby shows a warning and an **Open Settings** button.
- **Busy ports are handled**: a listener that gets stuck in the `waiting` state because the port is in use now retries the next port instead of hanging on "Starting…".
- **Correct join addresses**: the lobby lists only Wi-Fi and Personal Hotspot addresses, not cellular, VPN or AirDrop addresses that the guest cannot reach. Link-local IPv6 addresses are included for iOS 18 hotspots.
- **Pick the right network**: when more than one address exists, the lobby shows compact chips (Wi-Fi, Hotspot, IPv6, IPv6 link). Tap a chip to switch the QR code and join link to that network.
- **Clear status**: the lobby shows whether Local Network is allowed, checks again when the app returns to the foreground, and has Refresh, Wi-Fi QR and Cancel buttons in one compact centered row.
- **Live server test**: the test suite now starts the real server on loopback, loads the join page over HTTP, joins as a WebSocket guest, receives hello and a snapshot, sends a move back, and checks that a wrong room code is rejected. Another test checks that the built Info.plist declares the Local Network keys.

## Compact centered interface in 1.2.1

- **One centered layout**: every screen uses a centered column that fills the screen height when content is short and only scrolls when content is taller than the screen.
- **Smaller button system**: gold and walnut buttons, quick-pick chips, pill buttons, menu rows, panels and headers are all smaller, with tighter corner radii, less padding and smaller shadows.
- **Main menu**: a short hero banner and seven one-line menu rows, all visible on one screen.
- **AI and Power setup**: tighter difficulty rows, compact side picker, short Power Chess panels and centered actions.
- **Card Collection and Deck Builder**: smaller 8/9-point tiles, compact section titles and centered Save/Clear buttons.
- **Settings**: denser panels, smaller theme tiles, compact toggles, port chips and About rows.
- **Host lobby**: room code, 156-point QR code, link chips, status line and three action buttons fit one phone screen, with the Wi-Fi QR tool folded away until tapped.
- **Game screen**: the board, both player strips, the info line, the action toolbar and the Power hand form one centered column sized by `GameLayoutMetrics`. The top bar and toolbar are shorter, the toolbar buttons are centered and equal width, and the Power hand is one centered row of smaller 3D cards. Overlays and dialogs are smaller too.
- **Safari guest page**: the page is centered, non-scrollable and much denser. The board shrinks automatically when the Power hand or a card prompt is open so the hand, prompt buttons, footer buttons and modals stay fully visible on every phone screen.
- **Same great content**: six board themes, two piece themes, board effects (VFX), Hint, Flip, 24 Power Cards, five AI levels and offline Safari multiplayer.

## What is in the release

| Asset | Purpose |
| --- | --- |
| `PocketChess-1.2.1-unsigned.ipa` | Unsigned iPhone app built from the device SDK |
| `IPA-SHA256.txt` | SHA-256 checksum of the unsigned IPA |
| `PocketChess-1.2.1-signed.ipa` | Optional signed app; present only when signing secrets exist |
| `SIGNED-IPA-SHA256.txt` | Optional checksum of the signed IPA |
| `test-summary.txt` | Unit test results from the GitHub Actions run |

## Install

This release contains an **unsigned IPA**. iOS does not install it as downloaded. To run it on a real iPhone:

1. Download `PocketChess-1.2.1-unsigned.ipa` and `IPA-SHA256.txt` from this release and compare the checksum.
2. Sign it with your own Apple ID using a sideloading tool such as AltStore, SideStore or Sideloadly. A free Apple ID gives a 7-day provisioning profile that you refresh.
3. Or clone the repository, open `PocketChess.xcodeproj` in Xcode 16 or newer, choose your Team in *Signing & Capabilities* and run on your device.

If signing secrets are added to the repository later, the workflow builds a signed IPA (`PocketChess-1.2.1-signed.ipa`) as well. It uses the secrets `SIGNING_CERTIFICATE_P12`, `SIGNING_CERTIFICATE_PASSWORD`, `SIGNING_PROVISIONING_PROFILE` and `SIGNING_TEAM_ID`. Without secrets the release holds the unsigned IPA only.

## Verification

The GitHub Actions workflow runs on every push:

- verifies the asset tree (24 cards, 24 piece images, 6 boards, 16 audio files),
- runs the unit tests on an iPhone simulator: chess rules with perft, all five AI levels, all 24 Power Cards, deck rules, WebSocket/HTTP codecs, static file routing, snapshots, effects, session flows, layout math for six phone sizes, the live local server test and an Info.plist configuration test,
- runs static analysis,
- builds the device app and packages the unsigned IPA,
- uploads the IPA and test summary as artifacts and publishes this release.

## Known limitations

- The release IPA is unsigned and needs sideloading or a rebuild with your own Apple team.
- iOS requires Local Network permission for Pocket Chess on the host iPhone. The lobby asks for it and shows an Open Settings button when it is off.
- Apple does not let apps enable Personal Hotspot or read its password. Pocket Chess shows instructions and can make a Wi-Fi QR code from credentials you enter.
- iOS may suspend the host app in the background. Keep Pocket Chess in the foreground while hosting. The host screen stays awake during a match.
- iOS 18 and later Personal Hotspots may not route IPv4 between connected clients. The lobby lists every IPv4 and IPv6 join link as a chip; try the IPv6 or IPv6 link chip if the IPv4 link does not open.
- Online games use 10 minutes per side with no increment, the host plays White and the Safari guest plays Black. There is no internet play, account system or matchmaking by design.
- The interface is designed for iPhone in portrait.

## Documentation

- `README.md`: overview, build steps, install steps
- `docs/POWER_CARDS.md`: all 24 cards with original text and implemented rules
- `docs/NETWORKING.md`: offline server routes, WebSocket protocol and connection troubleshooting
- `docs/ARCHITECTURE.md`: code layout and how the parts fit together
