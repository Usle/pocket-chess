# Pocket Chess 1.3.0

Pocket Chess 1.3.0 adds **Direct Match**: two iPhones that both have the app can play each other with **no Wi-Fi router and no cellular signal**, using Apple's Wi-Fi Aware technology. The browser guest page on a shared Wi-Fi network or Personal Hotspot still works as before.

## Match screens, card inspect and hotspot fix (update)

- **Compact match UI everywhere**: the local and AI game screen and the Direct Match guest screen now use the same compact style as the menu: a slim rounded panel top bar, a gold-edged active player strip with gradient clock capsule and shorter names, one centered action toolbar, and a compact result card inside `ScaledFit`. The old oversized pieces are gone.
- **Fixed oversized and cut-off layout**: `WalnutBackground` used a resizable fill image directly in its `ZStack`. The image is square, so on tall phones it reported a width equal to the screen height (956 pt on Pro Max) and widened every centered column past the screen edge, pushing buttons off both sides and inflating the board size. The image is now pinned to the `GeometryReader` size and clipped. The game column is capped at 460 pt so the board stays compact on large phones.
- **Card inspect**: every Power Card now has an ⓘ button (in the deck builder and in your hand in a match, on the host and guest screens). It opens a card inspector with a large close-up of the card art, its name and category, the printed text and the exact rule used in the app. Tapping a card in the Card Collection opens the same inspector.
- **Personal Hotspot**: the host lobby now checks the local network every two seconds while it is open. Turning on Personal Hotspot (for example from Control Center, without leaving the app) makes the **Hotspot** chip, join link and QR code appear by itself, with a hint line that says which network the QR code uses and reminds you to tap Hotspot when the guest joined your hotspot. Switching off the hotspot removes the stale link the same way. Refresh is only needed for the Local Network permission state.
- **Hotspot limit on iOS 18 and newer**: on IPv6-only mobile plans a hotspot guest often cannot reach the host's IPv4 address, and Safari rejects the IPv6 zone ID in a link-local address. If no hotspot link opens in Safari, use **Direct Match** (Wi-Fi Aware, no network) with the app on both phones. Real hotspot routing cannot be tested in CI or on the Simulator.
- **Guest board input**: tapping an empty, enemy or invalid square now keeps the current selection, and tapping another of your own pieces switches the selection to it.
- **Guest iPhone Direct Match build fixes**: optional-safe handling of `device.name`, `pairingName` and `vendorName` in the Wi-Fi Aware host and guest links, so the device build compiles cleanly.

## Direct Match (no network)

- **New main menu entry**: **Direct Match** sits between Power Chess and Host Match. Choose **Host Standard Chess**, **Host Power Chess** or **Join a Game**.
- **Wi-Fi Aware link**: the host iPhone publishes a private service and the guest iPhone connects straight to it. No router, no hotspot, no internet and no cellular data are used. Wi-Fi Aware is built into iPhone 12 and newer with iOS 26.
- **One-time pairing**: the host lobby has a **Pair iPhone** button and the guest lobby has **Pair Host iPhone**. Both use Apple's system pairing sheet and let both people confirm. After pairing, the game connects by itself whenever both apps are open.
- **Same game on both phones**: the host is still the only authority. The guest iPhone renders the same snapshots as the Safari page, with Black at the bottom: board, legal moves, check glow, last move, captured pieces, clocks, move log, result overlay, draw offers, resign and Flip.
- **Power Chess too**: the guest iPhone shows Black's six-card hand with artwork, the pending card prompt, target squares, walls, protected pieces and Royal Shield. Prompts with choices and Finish/Cancel work on the guest phone.
- **Automatic reconnect**: if the link drops, both sides keep the game, pause the clock and reconnect automatically when the paired iPhone is back in range. The host can also tap **Retry Link**.
- **Sounds and haptics**: move, capture, check and Power Card sounds play on the guest iPhone as well.
- **Browser mode kept**: **Host Match** and Host Match in Power Chess still open the local HTTP + WebSocket room for a Safari guest on Wi-Fi or Personal Hotspot, with QR code, link chips and the Local Network preflight.

### Requirements and signing

- Both iPhones need Pocket Chess 1.3.0 or newer, iOS 26 and Wi-Fi Aware hardware (iPhone 12 or newer). On older iOS or in the Simulator the Direct Match buttons are disabled and the screen explains why.
- The app declares `WiFiAwareServices` (`_pocketchess._tcp` with `Publishable` and `Subscribable`) in `Config/Info.plist` and the Wi-Fi Aware entitlement (`com.apple.developer.wifi-aware` with `Publish` and `Subscribe`) in `Config/PocketChess.entitlements`.
- **Important for sideloading**: the unsigned IPA has no signature, so it has no Wi-Fi Aware entitlement. If the app is signed without a provisioning profile that includes the Wi-Fi Aware capability, Direct Match shows a clear message ("This app copy is not signed with the Wi-Fi Aware permission") and Host Match still works. To use Direct Match, run from Xcode with a team/profile that includes the Wi-Fi Aware capability, or sign with an App ID and provisioning profile that enable it.

## GUI overhaul

- **Nothing goes offscreen**: every menu, setup, lobby, card, deck, settings and Direct Match screen now uses a centered column that measures its content and scales it down (never up) when the screen is too short, with no scrolling needed. The game screen and the guest game screen wrap their column in the same fit safety, so the board, strips, toolbar, Power hand and info area always stay inside the screen from iPhone SE to iPhone 17 Pro Max.
- **New main menu**: a compact grid of icon tiles instead of a long button list. Play against the AI, Pass & Play, Power Chess and Direct Match / Host Match sit in the center, with Card Collection, Deck Builder and Settings as smaller tiles.
- **Tabbed Settings**: four tabs (Game, Look, Audio, Network) replace the long scrolling list, so every setting is one tap away and all controls fit at once.
- **Card Collection and Deck Builder**: both use six category chips (King, Queen, Rook, Bishop, Knight, Pawn) in a 3 × 2 grid with four cards per category, plus a fixed deck strip in the Deck Builder. Cards open in a sheet with the full rules.
- **Compact Host Match lobby**: the join QR code and the room code now sit side by side in one panel, with the network link chips, a copy button, the steps and the Local Network status below. The Wi-Fi QR form opens in a sheet, and the permission and error panels are shorter.
- **Direct Match screens**: the setup screen, host lobby, pairing sheet and guest lobby use the same fitted layout; the guest game screen uses the same compact board, strips, toolbar and Power hand as the host.
- **Browser guest page**: rebuilt shell with a flexible board zone (container-query sizing), compact short-screen and landscape rules, and safe-area modals. The board now shrinks into the exact free space between the player strips, Power hand and card prompt, so controls never fall below the screen edge.
- **Checked with screenshots**: a preview workflow builds the app, runs the unit tests, renders 19 screens on both an iPhone SE (3rd generation) and an iPhone 17 Pro Max simulator, and the screenshots were reviewed for overflow and clipping.

## Quality and tooling

- **Xcode 26 build**: CI and the optional signed-IPA workflow now run on macOS 26 with Xcode 26, which is required to compile the Wi-Fi Aware code. The Wi-Fi Aware sources are compiled only for real devices (`#if canImport(WiFiAware) && !targetEnvironment(simulator)`), so the simulator app and the unit tests never touch the radio.
- **New tests**: `NearbyTests.swift` covers the Wi-Fi Aware service name, the entitlements file, the simulator fallback, the guest move/selection/promotion logic, draw and resign messages, and Power Card shield/target/prompt flows. The Info.plist test now also checks `WiFiAwareServices`.
- **Build verification**: the workflow checks that the built device app reports version 1.3.0, contains `WiFiAwareServices` in its Info.plist, and links the `WiFiAware` framework.
- **Version**: 1.3.0 (build 5). The base deployment target stays iOS 17.0; Wi-Fi Aware code is guarded by `@available(iOS 26.0, *)`.

## What is in the release

| Asset | Purpose |
| --- | --- |
| `PocketChess-1.3.0-unsigned.ipa` | Unsigned iPhone app built from the device SDK |
| `IPA-SHA256.txt` | SHA-256 checksum of the unsigned IPA |
| `PocketChess-1.3.0-signed.ipa` | Optional signed app; present only when signing secrets exist |
| `SIGNED-IPA-SHA256.txt` | Optional checksum of the signed IPA |
| `test-summary.txt` | Unit test results from the GitHub Actions run |

## Install

This release contains an **unsigned IPA**. iOS does not install it as downloaded. To run it on a real iPhone:

1. Download `PocketChess-1.3.0-unsigned.ipa` and `IPA-SHA256.txt` from this release and compare the checksum.
2. Sign it with your own Apple ID using a sideloading tool such as AltStore, SideStore or Sideloadly. A free Apple ID gives a 7-day provisioning profile that you refresh. Note that Host Match needs Local Network permission and Direct Match needs the Wi-Fi Aware capability in the signing profile.
3. Or clone the repository, open `PocketChess.xcodeproj` in Xcode 26 or newer, choose your Team in *Signing & Capabilities* and run on your device. Add the Wi-Fi Aware capability to your App ID to use Direct Match.

If signing secrets are added to the repository later, the workflow builds a signed IPA (`PocketChess-1.3.0-signed.ipa`) as well. It uses the secrets `SIGNING_CERTIFICATE_P12`, `SIGNING_CERTIFICATE_PASSWORD`, `SIGNING_PROVISIONING_PROFILE` and `SIGNING_TEAM_ID`. Without secrets the release holds the unsigned IPA only.

## Verification

The GitHub Actions workflow runs on every push to `main`:

- checks the source tree, Info.plist keys, entitlements and asset counts (24 cards, 24 piece images, 6 boards, 16 audio files),
- runs the unit tests on an iPhone simulator: chess rules with perft, all five AI levels, all 24 Power Cards, deck rules, WebSocket/HTTP codecs, static file routing, snapshots, effects, session flows, layout math for six phone sizes, the live local server test, Direct Match guest-game and service tests, and Info.plist/entitlements checks,
- runs static analysis on the simulator build,
- builds the device app with Xcode 26, checks the version, `WiFiAwareServices` and the linked `WiFiAware` framework, and packages the unsigned IPA,
- uploads the IPA and test summary as artifacts and publishes this release.

## Known limitations

- Direct Match was built and checked by automated builds and unit tests only. Wi-Fi Aware pairing and the live link need two real iPhones with iOS 26 and could not be tested in CI or on the Simulator.
- The unsigned IPA is not signed and has no Wi-Fi Aware entitlement until you sign it with your own team and a profile that enables the capability.
- Direct Match needs iPhone 12 or newer with iOS 26 on both phones. The host must keep the app in the foreground; the guest reconnects when it returns.
- The guest iPhone shows the same board data and effects data as the Safari page, but the animated SwiftUI particle effects stay on the host iPhone.
- iOS requires Local Network permission for Host Match on the host iPhone. The lobby asks for it and shows an Open Settings button when it is off.
- Apple does not let apps enable Personal Hotspot or read its password. Pocket Chess shows instructions and can make a Wi-Fi QR code from credentials you enter.
- iOS may suspend the host app in the background. Keep Pocket Chess in the foreground while hosting. The host screen stays awake during a match.
- Online games use 10 minutes per side with no increment, the host plays White and the guest plays Black. There is no internet play, account system or matchmaking by design.
- The interface is designed for iPhone in portrait.

## Documentation

- `README.md`: overview, build steps, install steps
- `docs/POWER_CARDS.md`: all 24 cards with original text and implemented rules
- `docs/NETWORKING.md`: Direct Match (Wi-Fi Aware), the offline server routes, WebSocket protocol and troubleshooting
- `docs/ARCHITECTURE.md`: code layout and how the parts fit together
